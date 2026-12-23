import AppleAdapters
import Application
import Domain

/// La copia en GitHub de la demo: nada sale del iPhone ni toca el Llavero (como los avisos y la
/// actividad en directo, que la demo no tiene). El token y la configuración, en memoria; GitHub, sin
/// red. Con `-github-conflicto`, configurada, con cambios sin subir y un GitHub en memoria con
/// otros datos: al arrancar, la subida ve que GitHub tiene otra cosa y abre el conflicto. Lo usa solo `DemoEnvironment`.
enum DemoSync {
    static func services(conflict remoteData: BreadData?) -> SyncServices {
        let configured = remoteData != nil
        return SyncServices(
            settings: DemoSyncSettings(SyncSettings(location: configured ? SyncLocation() : nil, hasPendingUpload: configured)),
            credentials: DemoCredentials(token: configured ? "token-de-la-demo" : nil),
            remote: DemoRemote(data: remoteData),
            background: UIKitBackgroundActivity())
    }
}

/// La configuración, en memoria.
private actor DemoSyncSettings: SyncSettingsStore {
    private var settings: SyncSettings

    init(_ settings: SyncSettings) {
        self.settings = settings
    }

    func load() async throws -> SyncSettings { settings }
    func save(_ settings: SyncSettings) async throws { self.settings = settings }
}

/// El token, en memoria.
private actor DemoCredentials: CredentialStore {
    private var saved: String?

    init(token: String?) {
        saved = token
    }

    func token() async throws -> String? { saved }
    func setToken(_ token: String?) async throws { saved = token }
}

/// GitHub en memoria: sin datos, sin red; con datos, como el de verdad (subir encima de otra versión
/// es un conflicto).
private actor DemoRemote: RemoteBreadDataSource {
    private var data: BreadData?
    private var version = RemoteVersion("demo-1")
    private var pushes = 1

    init(data: BreadData?) {
        self.data = data
    }

    func fetch(_ location: SyncLocation, token: String) async throws(RemoteError) -> RemoteSnapshot {
        guard let data else { throw .unreachable }
        return RemoteSnapshot(data: data, version: version)
    }

    func push(_ new: BreadData, to location: SyncLocation, token: String, replacing current: RemoteVersion?,
              on day: LocalDate, announcing announce: @Sendable (RemoteVersion) async -> Void) async throws(RemoteError) -> RemoteVersion {
        guard data != nil else { throw .unreachable }
        pushes += 1
        let next = RemoteVersion("demo-\(pushes)")
        await announce(next)
        guard current == version else { throw .conflict }
        data = new
        version = next
        return version
    }
}
