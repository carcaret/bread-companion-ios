import Application
import Domain

/// El arnés con los dobles de todos los puertos, que sobreviven a "reinicios" (cada llamada a
/// `repository()` es un arranque nuevo de la app sobre los mismos datos). Los datos, `SyncFixtures`.
public struct SyncHarness: Sendable {
    public let local: InMemoryBreadDataStore.Storage
    public let settings: InMemorySyncSettingsStore.Storage
    public let credentials: InMemoryCredentialStore.Storage
    public let remote: InMemoryRemote.Storage
    public let background = RecordingBackgroundActivity()

    /// `local: nil` = primer arranque. `configured` = repo y token guardados. `pending` = había
    /// cambios sin subir. `synced` = el iPhone ya se había sincronizado y recuerda la versión de
    /// GitHub (la de `remoteVersion`, si hay fichero); sin ella, no sube encima de nada sin mirar.
    public init(local: BreadData? = SyncFixtures.base, remote: BreadData? = SyncFixtures.base, remoteVersion: String = "sha_remote",
                configured: Bool = true, pending: Bool = false, synced: Bool = true) {
        self.local = .init(local)
        let known = configured && synced && remote != nil ? RemoteVersion(remoteVersion) : nil
        settings = .init(SyncSettings(location: configured ? SyncFixtures.location : nil, hasPendingUpload: pending, version: known))
        credentials = .init(configured ? SyncFixtures.token : nil)
        self.remote = .init(remote, version: remoteVersion)
    }

    /// Un arranque de la app. Por defecto, la subida diferida sale en cuanto se programa.
    public func repository(uploadDelay: Duration = .zero,
                           sleep: @escaping @Sendable (Duration) async throws -> Void = { _ in }) -> BreadRepository {
        BreadRepository(
            store: InMemoryBreadDataStore(storage: local),
            sync: SyncServices(settings: InMemorySyncSettingsStore(storage: settings),
                               credentials: InMemoryCredentialStore(storage: credentials),
                               remote: InMemoryRemote(storage: remote),
                               background: background),
            clock: FixedClock(now: SyncFixtures.now),
            uploadDelay: uploadDelay,
            sleep: sleep
        )
    }

    /// Un arranque cuya subida diferida no sale nunca sola (solo con `flush()`).
    public func repositoryWithoutTimer() -> BreadRepository {
        repository(uploadDelay: .seconds(3600), sleep: { try await Task.sleep(for: $0) })
    }

    public var savedLocally: BreadData? {
        get async { await local.data }
    }

    public var hasPendingUpload: Bool {
        get async { await settings.settings.hasPendingUpload }
    }
}

extension BreadRepository {
    /// Espera a que termine la siguiente subida diferida.
    public func nextAutoSave() async {
        for await event in events {
            if case .autoSaved = event { return }
        }
    }
}
