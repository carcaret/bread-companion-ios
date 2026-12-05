import Application

/// Doble de la configuración de la sincronización; las instancias con el mismo `Storage` ven lo
/// mismo, como dos arranques.
public struct InMemorySyncSettingsStore: SyncSettingsStore {
    public actor Storage {
        public private(set) var settings: SyncSettings
        /// Leer falla, como un `sync.json` estropeado.
        public private(set) var failsToLoad = false

        public init(_ settings: SyncSettings = SyncSettings()) {
            self.settings = settings
        }

        public func failLoading() {
            failsToLoad = true
        }

        func load() throws -> SyncSettings {
            if failsToLoad { throw LoadFailure() }
            return settings
        }

        func save(_ settings: SyncSettings) {
            self.settings = settings
        }
    }

    public struct LoadFailure: Error {}

    public let storage: Storage

    public init(storage: Storage = Storage()) {
        self.storage = storage
    }

    public func load() async throws -> SyncSettings { try await storage.load() }
    public func save(_ settings: SyncSettings) async throws { await storage.save(settings) }
}
