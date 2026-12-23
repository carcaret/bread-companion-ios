import Domain

/// Lo que necesita la copia en GitHub: dónde se recuerda su configuración, el token, el remoto y
/// la tarea en segundo plano para subir al salir de la app.
public struct SyncServices: Sendable {
    public let settings: any SyncSettingsStore
    public let credentials: any CredentialStore
    public let remote: any RemoteBreadDataSource
    public let background: any BackgroundActivity

    public init(settings: any SyncSettingsStore, credentials: any CredentialStore, remote: any RemoteBreadDataSource,
                background: any BackgroundActivity) {
        self.settings = settings
        self.credentials = credentials
        self.remote = remote
        self.background = background
    }
}

/// Los datos del usuario: los guarda en el iPhone al momento y los copia en un fichero de GitHub
/// con la política de gym-companion-ios (`TrainingRepository`, que viene de su PWA):
///
/// - Lo local manda. Cada cambio se guarda y queda "pendiente de subir"; se sube pasado un
///   momento (`uploadDelay`, 500 ms), juntando los cambios seguidos.
/// - Al arrancar, al volver a la app o al volver la red (`synchronize`): si hay algo pendiente, se
///   sube; si no, lo remoto distinto sustituye a lo local (alguien cambió el fichero).
/// - Solo se sube encima de la versión de GitHub que se conoce (el `sha`, guardado en `sync.json`).
///   Subir encima de otra es un conflicto, salvo que la subiera este iPhone sin que volviera la
///   respuesta (cada versión se apunta antes de enviarla), y sin versión conocida se mira qué hay: si
///   GitHub tiene otros datos, también. Con un conflicto abierto (que también se guarda) no se sube
///   nada hasta que el usuario elige qué versión se queda (`keepLocal` o `download`). (Revisión de la
///   PR #7: gym pedía el `sha` actual y subía encima, y tras reiniciar o configurar pisaba lo de
///   GitHub.)
///
/// Las subidas van de una en una (dos a la vez darían un falso conflicto) y un cambio hecho
/// mientras se sube sigue pendiente. Solo lo usa `AppModel`, que es la puerta de las pantallas.
public actor BreadRepository {
    /// Un cambio sin datos de verdad: lo guardado no se pudo leer (o aún no se ha leído) y no se pisa.
    public struct NotLoaded: Error {}

    private let store: any BreadDataStore
    private let settingsStore: any SyncSettingsStore
    private let credentials: any CredentialStore
    private let remote: any RemoteBreadDataSource
    private let background: any BackgroundActivity
    private let clock: any Clock
    private let uploadDelay: Duration
    private let sleep: @Sendable (Duration) async throws -> Void

    public private(set) var data = BreadData.initial
    public private(set) var status = SyncStatus(state: .disabled)
    /// Lo que se guarda en `sync.json`: dónde, si hay algo pendiente, la versión conocida y el conflicto.
    private var settings = SyncSettings()
    private var token: String?
    /// Cuenta los cambios, para saber si lo subido es lo último.
    private var revision = 0
    /// `data` son datos de verdad: arrancó leyéndolos o se bajaron de GitHub. Si lo guardado no se
    /// pudo leer, no se sincroniza ni se guarda nada encima (en gym se llegó a subir lo vacío).
    private var isLoaded = false

    private var scheduledUpload: Task<Void, Never>?
    private var runningUpload: Task<UploadResult, Never>?

    /// Para un solo oyente (`SyncModel`).
    public nonisolated let events: AsyncStream<SyncEvent>
    private let continuation: AsyncStream<SyncEvent>.Continuation

    public init(store: any BreadDataStore, sync: SyncServices, clock: any Clock, uploadDelay: Duration = .milliseconds(500),
                sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.store = store
        settingsStore = sync.settings
        credentials = sync.credentials
        remote = sync.remote
        background = sync.background
        self.clock = clock
        self.uploadDelay = uploadDelay
        self.sleep = sleep
        (events, continuation) = AsyncStream.makeStream()
    }

    // MARK: - Arranque

    /// Los datos guardados; la primera vez, los de GitHub si está configurado (y se guardan), o los
    /// iniciales. Lanza si lo guardado (o la configuración de la copia) no se puede leer: no hay que
    /// machacarlo.
    public func start() async throws -> BreadData {
        settings = try await settingsStore.load()
        token = try? await credentials.token()
        setStatus(state: settings.hasPendingUpload || settings.hasConflict ? .pending : settings.version == nil ? .unverified : .ok)
        if let saved = try await store.load() {
            data = saved
        } else if let remote = await remoteInitialData() {
            try await store.save(remote)
            data = remote
            setStatus(state: .ok, failure: .some(nil))
        } else {
            data = .initial
        }
        isLoaded = true
        return data
    }

    private func remoteInitialData() async -> BreadData? {
        guard let target, let snapshot = try? await remote.fetch(target.location, token: target.token) else { return nil }
        await remember(snapshot.version)
        return snapshot.data
    }

    /// Al arrancar, al volver a la app o al volver la red: sube lo pendiente o, si no hay nada
    /// pendiente, aplica lo remoto si es distinto. Con un conflicto abierto no hace nada.
    public func synchronize() async -> SyncOutcome {
        guard isLoaded, target != nil, !settings.hasConflict else { return .nothing }
        if settings.hasPendingUpload {
            return await upload() == .uploaded ? .uploaded : .failed
        }
        return await pullIfClean().map { .remoteApplied($0) } ?? .nothing
    }

    /// Lo remoto sustituye a lo local solo si no hay nada pendiente, antes y después de preguntar
    /// (el usuario puede cambiar algo mientras tanto).
    private func pullIfClean() async -> BreadData? {
        guard let target, !settings.hasPendingUpload else { return nil }
        let before = revision
        guard let snapshot = try? await remote.fetch(target.location, token: target.token) else { return nil }
        guard !settings.hasPendingUpload, !settings.hasConflict, revision == before else { return nil }
        guard snapshot.data != data else {
            await remember(snapshot.version)
            setStatus(state: .ok, failure: .some(nil))
            return nil
        }
        await apply(snapshot)
        return data
    }

    // MARK: - Cambios

    /// Guarda un cambio y deja programada su subida.
    public func update(_ newData: BreadData) async throws {
        guard isLoaded else { throw NotLoaded() }
        data = newData
        revision += 1
        if !settings.hasPendingUpload {
            settings.hasPendingUpload = true
            try await settingsStore.save(settings)
        }
        try await store.save(newData)
        guard target != nil else { return }
        setStatus(state: .pending)
        scheduleUpload()
    }

    private func scheduleUpload() {
        scheduledUpload?.cancel()
        scheduledUpload = Task { [uploadDelay, sleep] in
            do { try await sleep(uploadDelay) } catch { return }
            await self.runScheduledUpload()
        }
    }

    private func runScheduledUpload() async {
        guard !Task.isCancelled else { return }
        scheduledUpload = nil
        if await upload() == .uploaded { continuation.yield(.autoSaved) }
    }

    private func cancelScheduledUpload() {
        scheduledUpload?.cancel()
        scheduledUpload = nil
    }

    /// Al pasar a segundo plano: la subida programada sale ya, con tiempo pedido al sistema.
    public func flush() async {
        guard scheduledUpload != nil else { return }
        cancelScheduledUpload()
        await background.run { [self] in _ = await upload() }
    }

    // MARK: - Subir

    /// Conflicto → «Usar los de este iPhone»: se pregunta la versión actual y se sube encima. Si
    /// vuelve a chocar con la versión recién leída, no es de versión (una rama protegida): sigue el
    /// conflicto y lo del iPhone se queda.
    public func keepLocal() async -> UploadResult {
        guard let target else { return .notConfigured }
        do {
            await remember(try await remote.fetch(target.location, token: target.token).version)
        } catch .notFound {
            // Ya no hay fichero: se crea.
            await remember(nil)
        } catch {
            setStatus(state: status.state, failure: SyncFailure(error))
            return .failed(SyncFailure(error))
        }
        settings.hasConflict = false
        settings.hasPendingUpload = true
        await saveSettings()
        return await upload(overwriting: true)
    }

    /// De una en una: cada subida espera a la anterior. `overwriting`: subir encima de lo que haya
    /// aunque no se conozca su versión (solo «Usar los de este iPhone», que lo acaba de mirar).
    private func upload(overwriting: Bool = false) async -> UploadResult {
        let previous = runningUpload
        let task = Task {
            _ = await previous?.value
            return await self.performUpload(overwriting: overwriting)
        }
        runningUpload = task
        let result = await task.value
        if runningUpload == task { runningUpload = nil }
        return result
    }

    private func performUpload(overwriting: Bool) async -> UploadResult {
        guard let target else { return .notConfigured }
        guard !settings.hasConflict else { return .conflict }
        guard isLoaded else { return .failed(.failed) }
        guard settings.hasPendingUpload else { return .uploaded }
        setStatus(state: .uploading, failure: .some(nil))
        if settings.version == nil, !overwriting {
            // Sin versión conocida no se sube encima de nada sin mirar qué hay: si GitHub ya tiene lo
            // mismo, no hay nada que subir; si tiene otra cosa que no subió este iPhone, el usuario elige.
            let compared = data
            let comparedRevision = revision
            do {
                let snapshot = try await remote.fetch(target.location, token: target.token)
                let isOwn = settings.isOwn(snapshot.version)
                await remember(snapshot.version)
                guard isOwn || snapshot.data == compared else {
                    await openConflict()
                    return .conflict
                }
                if snapshot.data == compared, revision == comparedRevision {
                    settings.hasPendingUpload = false
                    await saveSettings()
                    setStatus(state: .ok)
                    return .uploaded
                }
                // Lo del iPhone cambió mientras se miraba, o después de la subida que creó el fichero
                // sin que volviera la respuesta: se sube encima de la versión que se acaba de conocer.
            } catch .notFound {
                // El fichero aún no existe: se crea.
            } catch {
                return failed(error)
            }
        }
        let snapshot = data
        let snapshotRevision = revision
        do {
            settings.confirm(try await push(snapshot, to: target))
        } catch .conflict {
            await openConflict()
            return .conflict
        } catch {
            return failed(error)
        }
        if revision == snapshotRevision { settings.hasPendingUpload = false }
        await saveSettings()
        setStatus(state: settings.hasPendingUpload ? .pending : .ok)
        return .uploaded
    }

    /// Sube y, si GitHub lo rechaza por conflicto, mira si el fichero lo ha cambiado alguien de verdad
    /// (GitHub también da 409 si el repo cambia mientras se sube). Si ya tiene estos datos, no hay nada
    /// que subir; si lo que tiene es de este iPhone (la versión conocida, o una subida anterior que
    /// llegó sin que volviera la respuesta), se sube encima. Solo si tiene otra cosa, o si vuelve a
    /// chocar (una rama protegida), es un conflicto.
    private func push(_ snapshot: BreadData, to target: (location: SyncLocation, token: String)) async throws(RemoteError) -> RemoteVersion {
        // Los de antes de subir: bajar de GitHub mientras tanto no hace propia la versión bajada.
        let known = settings
        do {
            return try await send(snapshot, to: target, replacing: known.version)
        } catch .conflict {
            let current: RemoteSnapshot
            do {
                current = try await remote.fetch(target.location, token: target.token)
            } catch .notFound {
                throw .conflict
            }
            if current.data == snapshot { return current.version }
            guard known.isOwn(current.version) else { throw .conflict }
            return try await send(snapshot, to: target, replacing: current.version)
        }
    }

    /// Un envío, con su versión apuntada antes de que salga: así se reconoce aunque la respuesta se
    /// pierda o iOS cierre la app.
    private func send(_ snapshot: BreadData, to target: (location: SyncLocation, token: String),
                      replacing version: RemoteVersion?) async throws(RemoteError) -> RemoteVersion {
        try await remote.push(snapshot, to: target.location, token: target.token, replacing: version, on: clock.now().localDate,
                              announcing: { await self.noteSent($0) })
    }

    private func noteSent(_ version: RemoteVersion) async {
        settings.noteSent(version)
        await saveSettings()
    }

    private func failed(_ error: RemoteError) -> UploadResult {
        let failure = SyncFailure(error)
        setStatus(state: .pending, failure: failure)
        return .failed(failure)
    }

    // MARK: - Bajar

    /// «Sustituir por los datos de GitHub» y conflicto → «Usar los de GitHub»: lo remoto sustituye a
    /// lo local, aunque hubiera algo pendiente.
    public func download() async -> DownloadResult {
        guard let target else { return .notConfigured }
        let snapshot: RemoteSnapshot
        do {
            snapshot = try await remote.fetch(target.location, token: target.token)
        } catch {
            return .failed(SyncFailure(error))
        }
        await apply(snapshot)
        return .applied(data)
    }

    private func apply(_ snapshot: RemoteSnapshot) async {
        cancelScheduledUpload()
        data = snapshot.data
        isLoaded = true
        revision += 1
        try? await store.save(snapshot.data)
        settings.hasPendingUpload = false
        settings.hasConflict = false
        settings.confirm(snapshot.version)
        await saveSettings()
        setStatus(state: .ok, failure: .some(nil))
    }

    // MARK: - Configuración

    /// Lo guardado, para rellenar los ajustes.
    public var configuration: (location: SyncLocation?, token: String?) {
        (settings.location, token)
    }

    /// Guarda dónde está el fichero y el token. Con la app vacía (recién instalada) baja los datos de
    /// GitHub: subir machacaría los datos de verdad con nada. Con datos en el iPhone, los sube solo si
    /// GitHub no tiene el fichero o tiene lo mismo; si tiene otra cosa, el conflicto (el usuario
    /// elige). «Al día» solo si la bajada o la subida salen bien.
    public func configure(_ location: SyncLocation, token newToken: String) async throws -> ConfigureResult {
        try await credentials.setToken(newToken)
        token = newToken
        cancelScheduledUpload()
        settings.location = location
        settings.confirm(nil)
        settings.hasConflict = false
        try await settingsStore.save(settings)
        setStatus(state: .unverified, failure: .some(nil))
        if data.isEmpty {
            switch await download() {
            case .applied(let remoteData):
                return .downloaded(remoteData)
            case .failed(.notFound):
                // Aún no hay fichero: se crea con lo del iPhone, que no pisa nada.
                break
            case .failed(let failure):
                setStatus(state: .unverified, failure: failure)
                return .downloadFailed(failure)
            case .notConfigured:
                return .downloadFailed(.failed)
            }
        }
        settings.hasPendingUpload = true
        try await settingsStore.save(settings)
        return switch await upload() {
        case .uploaded: .uploaded
        case .conflict: .conflict
        case .failed(let failure): .uploadFailed(failure)
        case .notConfigured: .uploadFailed(.failed)
        }
    }

    // MARK: - Ayudas

    private var target: (location: SyncLocation, token: String)? {
        guard let location = settings.location, let token, !token.isEmpty else { return nil }
        return (location, token)
    }

    /// La versión de GitHub que se conoce, guardada para el próximo arranque.
    private func remember(_ version: RemoteVersion?) async {
        guard settings.version != version else { return }
        settings.confirm(version)
        await saveSettings()
    }

    private func openConflict() async {
        settings.hasConflict = true
        await saveSettings()
        setStatus(state: .pending)
    }

    private func saveSettings() async {
        try? await settingsStore.save(settings)
    }

    /// `failure`: `nil` lo deja como estaba; `.some(nil)` lo quita. El conflicto es el guardado.
    private func setStatus(state: SyncState, failure: SyncFailure?? = nil) {
        let configured = target != nil
        let new = SyncStatus(state: configured ? state : .disabled, conflict: configured && settings.hasConflict,
                             failure: configured ? failure ?? status.failure : nil)
        guard new != status else { return }
        status = new
        continuation.yield(.status(new))
    }
}
