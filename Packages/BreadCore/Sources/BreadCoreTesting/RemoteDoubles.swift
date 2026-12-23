import Application
import Domain

/// Doble del remoto: un solo fichero con su versión, como el `bread-data.json` de GitHub (subir
/// encima de una versión que no es la actual es un conflicto). Se le pueden programar fallos y
/// retener las peticiones para probar lo que pasa mientras están en vuelo.
public struct InMemoryRemote: RemoteBreadDataSource {
    public struct Push: Equatable, Sendable {
        public let data: BreadData
        public let replacing: RemoteVersion?
        /// El día de la subida.
        public let day: LocalDate
    }

    public actor Storage {
        public private(set) var data: BreadData?
        public private(set) var version: RemoteVersion
        public private(set) var fetches = 0
        /// Las subidas que salieron bien.
        public private(set) var pushes: [Push] = []
        /// Todas las subidas intentadas, también las que fallaron.
        public private(set) var pushAttempts = 0
        private var fetchFailure: RemoteError?
        private var pushFailure: RemoteError?
        private var nextPushFailure: RemoteError?
        private var losesNextPushResponse = false
        private var counter = 0
        private let fetchGate = Gate()
        private let pushGate = Gate()

        public init(_ data: BreadData? = nil, version: String = "sha_remote") {
            self.data = data
            self.version = RemoteVersion(version)
        }

        /// Los fallos que darán las siguientes peticiones (`nil` = funcionan).
        public func fail(fetch: RemoteError? = nil, push: RemoteError? = nil) {
            fetchFailure = fetch
            pushFailure = push
        }

        /// Solo falla la siguiente subida.
        public func failNextPush(_ error: RemoteError) {
            nextPushFailure = error
        }

        /// La siguiente subida llega, pero su respuesta se pierde (`.unreachable`).
        public func loseNextPushResponse() {
            losesNextPushResponse = true
        }

        /// Alguien cambia el fichero por su cuenta.
        public func replace(with data: BreadData, version: String) {
            self.data = data
            self.version = RemoteVersion(version)
        }

        public func holdFetches() async { await fetchGate.hold() }
        public func waitForHeldFetch() async { await fetchGate.waitForArrival() }
        public func releaseFetches() async { await fetchGate.release() }
        public func holdPushes() async { await pushGate.hold() }
        public func waitForHeldPush() async { await pushGate.waitForArrival() }
        public func releasePushes() async { await pushGate.release() }

        /// La versión que tendrá la siguiente subida.
        var nextVersion: RemoteVersion { RemoteVersion("sha_\(counter + 1)") }

        func fetch() async throws(RemoteError) -> RemoteSnapshot {
            await fetchGate.pass()
            fetches += 1
            if let fetchFailure { throw fetchFailure }
            guard let data else { throw .notFound }
            return RemoteSnapshot(data: data, version: version)
        }

        func push(_ new: BreadData, replacing: RemoteVersion?, day: LocalDate) async throws(RemoteError) -> RemoteVersion {
            await pushGate.pass()
            pushAttempts += 1
            if let pushFailure { throw pushFailure }
            if let error = nextPushFailure {
                nextPushFailure = nil
                throw error
            }
            guard replacing == (data == nil ? nil : version) else { throw .conflict }
            data = new
            version = nextVersion
            counter += 1
            pushes.append(Push(data: new, replacing: replacing, day: day))
            if losesNextPushResponse {
                losesNextPushResponse = false
                throw .unreachable
            }
            return version
        }
    }

    public let storage: Storage

    public init(storage: Storage = Storage()) {
        self.storage = storage
    }

    public func fetch(_ location: SyncLocation, token: String) async throws(RemoteError) -> RemoteSnapshot {
        try await storage.fetch()
    }

    public func push(_ data: BreadData, to location: SyncLocation, token: String, replacing version: RemoteVersion?,
                     on day: LocalDate, announcing announce: @Sendable (RemoteVersion) async -> Void)
        async throws(RemoteError) -> RemoteVersion {
        await announce(await storage.nextVersion)
        return try await storage.push(data, replacing: version, day: day)
    }
}

extension RemoteBreadDataSource {
    /// Subir sin que importe la versión que se anuncia, para los tests que miran otra cosa.
    public func push(_ data: BreadData, to location: SyncLocation, token: String, replacing version: RemoteVersion?,
                     on day: LocalDate) async throws(RemoteError) -> RemoteVersion {
        try await push(data, to: location, token: token, replacing: version, on: day, announcing: { _ in })
    }
}

/// Las versiones que se han anunciado, en orden.
actor AnnouncedVersions {
    private(set) var all: [RemoteVersion] = []

    func append(_ version: RemoteVersion) { all.append(version) }
}

/// Barrera para retener peticiones: mientras está echada, quien pasa espera a que se abra.
actor Gate {
    private var held = false
    private var arrived = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var arrivalWaiters: [CheckedContinuation<Void, Never>] = []

    func hold() {
        held = true
        arrived = false
    }

    func release() {
        held = false
        let resumed = waiting
        waiting = []
        resumed.forEach { $0.resume() }
    }

    func pass() async {
        guard held else { return }
        arrived = true
        let arrivals = arrivalWaiters
        arrivalWaiters = []
        arrivals.forEach { $0.resume() }
        await withCheckedContinuation { waiting.append($0) }
    }

    /// Espera a que alguien llegue a la barrera echada.
    func waitForArrival() async {
        guard !arrived else { return }
        await withCheckedContinuation { arrivalWaiters.append($0) }
    }
}
