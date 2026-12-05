import Application
import Domain
import Observation
import Presentation

/// La sección «Copia en GitHub» de Ajustes: el estado en palabras llanas, los campos de la
/// configuración, sus botones y el conflicto. También lo que hace la app sola: sincronizar al
/// arrancar, al volver a ella y al volver la red, y subir lo pendiente al salir. Lo que trae de
/// GitHub pasa por `AppModel`, la puerta de los datos. (De `SyncModel` de gym-companion-ios.)
@MainActor
@Observable
public final class SyncModel {
    public private(set) var status = SyncStatus(state: .disabled)
    /// El resultado de lo último que se ha pedido, o que lo de GitHub ha sustituido lo del iPhone;
    /// va debajo de la sección.
    public private(set) var message: String?
    /// La elección del conflicto: los datos de este iPhone, los de GitHub o cancelar.
    public var isConflictPresented = false
    /// Hay una operación pedida en marcha: los botones esperan.
    public private(set) var isWorking = false

    // Los campos de la configuración
    public var repository = SyncLocation.defaultRepository
    public var branch = SyncLocation.defaultBranch
    public var path = SyncLocation.defaultPath
    public var token = ""

    private let app: AppModel

    public init(app: AppModel) {
        self.app = app
    }

    /// Al abrir la app: el estado y los campos con lo guardado.
    public func load() async {
        let (configuration, status) = await app.syncing { repository in
            ((await repository.configuration, await repository.status), nil)
        }.value
        self.status = status
        if let location = configuration.location {
            repository = location.repository
            branch = location.branch
            path = location.path
        }
        token = configuration.token ?? ""
    }

    /// Escucha lo que pasa sin que nadie lo pida (las subidas diferidas). Dura mientras viva la
    /// vista que la lanza.
    public func observe() async {
        for await event in app.syncEvents {
            if case .status(let new) = event { status = new }
        }
    }

    public func refresh() async {
        status = await app.syncing { repository in (await repository.status, nil) }.value
    }

    /// Al pasar a segundo plano: lo pendiente sale ya, con tiempo pedido al sistema.
    public func flush() async {
        _ = await app.syncing { repository in
            await repository.flush()
            return ((), nil)
        }
    }

    // MARK: - El estado

    public var isConfigured: Bool { status.state != .disabled }
    public var hasConflict: Bool { status.conflict }

    /// «Al día», «Subiendo…», «Hay cambios sin subir»…
    public var statusText: String {
        if status.conflict { return SyncText.conflictTitle }
        return switch status.state {
        case .disabled: SyncText.notConfigured
        case .unverified: SyncText.unverified
        case .ok: SyncText.upToDate
        case .uploading: SyncText.uploading
        case .pending: SyncText.pending
        }
    }

    /// Debajo del estado, por qué no se ha subido (o no se ha podido comprobar).
    public var statusDetail: String? {
        guard !status.conflict, status.state == .pending || status.state == .unverified, let failure = status.failure else { return nil }
        return Self.reason(failure)
    }

    /// Qué ha pasado y qué revisar.
    public static func reason(_ failure: SyncFailure) -> String {
        switch failure {
        case .unreachable: SyncText.offline
        case .unauthorized: SyncText.tokenRejected
        case .notFound: SyncText.remoteNotFound
        case .invalidContent: SyncText.invalidRemoteContent
        case .failed: SyncText.remoteFailed
        }
    }

    // MARK: - Sincronizar

    /// Al arrancar, al volver a la app o al volver la red. Solo dice algo si los datos han cambiado:
    /// lo subido lo dice el estado.
    public func synchronize() async {
        if await synchronizeAndApply() { message = SyncText.remoteApplied }
        await refresh()
    }

    /// Sincroniza; devuelve si lo de GitHub sustituyó a lo del iPhone.
    private func synchronizeAndApply() async -> Bool {
        await app.syncing { repository in
            let outcome = await repository.synchronize()
            guard case .remoteApplied(let remote) = outcome else { return (outcome, nil) }
            return (outcome, remote)
        }.applied
    }

    /// «Sincronizar ahora»: como lo ha pedido el usuario, dice cómo ha quedado (o abre el conflicto).
    public func syncNow() async {
        await working {
            message = nil
            let applied = await synchronizeAndApply()
            await refresh()
            if applied {
                message = SyncText.remoteApplied
            } else if status.conflict {
                isConflictPresented = true
            } else if status.state == .ok {
                message = SyncText.synced
            }
        }
    }

    // MARK: - Conflicto y bajar

    public func resolveConflict() {
        isConflictPresented = true
    }

    public func cancelConflict() {
        isConflictPresented = false
    }

    /// Conflicto → «Usar los de este iPhone». La alerta se cierra siempre (SwiftUI ya la ha cerrado
    /// al tocar): si falla, lo dice y el conflicto sigue.
    public func keepLocal() async {
        isConflictPresented = false
        await working {
            let result = await app.syncing { repository in (await repository.keepLocal(), nil) }.value
            message = switch result {
            case .uploaded: SyncText.uploaded
            case .failed(let failure): SyncText.uploadFailed(Self.reason(failure))
            // Vuelve a chocar con la versión recién leída: GitHub no deja escribir ahí.
            case .conflict: SyncText.writeRejected
            case .notConfigured: SyncText.notConfigured
            }
            await refresh()
        }
    }

    /// Conflicto → «Usar los de GitHub», como `keepLocal`.
    public func keepRemote() async {
        isConflictPresented = false
        await download()
    }

    /// «Sustituir por los datos de GitHub», ya confirmado.
    public func download() async {
        await working {
            let result = await app.syncing { repository in
                let result = await repository.download()
                guard case .applied(let remote) = result else { return (result, nil) }
                return (result, remote)
            }.value
            message = switch result {
            case .applied: SyncText.remoteApplied
            case .failed(let failure): SyncText.downloadFailed(Self.reason(failure))
            case .notConfigured: SyncText.notConfigured
            }
            await refresh()
        }
    }

    // MARK: - Configurar

    /// Repositorio y token escritos, sin contar los espacios: lo mínimo para guardar.
    public var canSave: Bool {
        !repository.trimmingWhitespace().isEmpty && !token.trimmingWhitespace().isEmpty
    }

    /// «Guardar y conectar»: guarda la configuración y el token (al Llavero). Con la app vacía, baja
    /// los datos de GitHub; con datos, los sube. La rama y el fichero vacíos toman los de siempre.
    public func configure() async {
        guard canSave else { return }
        let location = SyncLocation(repository: repository.trimmingWhitespace(),
                                    branch: Self.orDefault(branch, SyncLocation.defaultBranch),
                                    path: Self.orDefault(path, SyncLocation.defaultPath))
        let newToken = token.trimmingWhitespace()
        await working {
            message = nil
            let result = await app.syncing { repository -> (ConfigureResult?, BreadData?) in
                guard let result = try? await repository.configure(location, token: newToken) else { return (nil, nil) }
                guard case .downloaded(let remote) = result else { return (result, nil) }
                return (result, remote)
            }.value
            switch result {
            case .downloaded: message = SyncText.remoteApplied
            case .downloadFailed(let failure): message = SyncText.downloadFailed(Self.reason(failure))
            case .uploaded: message = SyncText.uploaded
            // GitHub tiene otros datos: se elige al momento.
            case .conflict: isConflictPresented = true
            case .uploadFailed(let failure): message = SyncText.uploadFailed(Self.reason(failure))
            case nil: message = SyncText.configureFailed
            }
            await load()
        }
    }

    private static func orDefault(_ text: String, _ fallback: String) -> String {
        let trimmed = text.trimmingWhitespace()
        return trimmed.isEmpty ? fallback : trimmed
    }

    private func working(_ work: () async -> Void) async {
        isWorking = true
        await work()
        isWorking = false
    }
}

private extension String {
    /// Sin los espacios (y saltos de línea) del principio y del final, como un token pegado.
    func trimmingWhitespace() -> String {
        String(drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
    }
}
