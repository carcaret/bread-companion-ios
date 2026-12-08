import Application
import Domain

/// Doble de la configuración de Home Assistant; las instancias con el mismo `Storage` ven lo mismo,
/// como dos arranques.
public struct InMemoryHomeAssistantSettingsStore: HomeAssistantSettingsStore {
    public actor Storage {
        public private(set) var settings: HomeAssistantSettings

        public init(_ settings: HomeAssistantSettings = HomeAssistantSettings()) {
            self.settings = settings
        }

        func save(_ settings: HomeAssistantSettings) {
            self.settings = settings
        }
    }

    public let storage: Storage

    public init(storage: Storage = Storage()) {
        self.storage = storage
    }

    public func load() async throws -> HomeAssistantSettings { await storage.settings }
    public func save(_ settings: HomeAssistantSettings) async throws { await storage.save(settings) }
}

/// Doble de Home Assistant: un termómetro que marca `celsius`, con un historial de lecturas, y un
/// aviso que se pone y se quita. Apunta cada llamada con el token con que llegó; `failure` hace
/// fallar todas (sin conexión, token rechazado…).
public actor FakeHomeAssistant: HomeAssistant {
    public enum Call: Equatable, Sendable {
        case temperature
        case readings(from: Instant, to: Instant)
        case setAlert(Double)
        case clearAlert
    }

    public private(set) var calls: [Call] = []
    /// Los tokens con que llegaron las llamadas, en orden.
    public private(set) var tokens: [String] = []
    public var celsius = 26.4
    public var history: [TemperatureReading] = []
    public var failure: RemoteError?

    public init() {}

    public func set(celsius: Double) { self.celsius = celsius }
    public func set(history: [TemperatureReading]) { self.history = history }
    public func set(failure: RemoteError?) { self.failure = failure }

    /// Las llamadas al aviso, sin las lecturas.
    public var alertCalls: [Call] {
        calls.filter { if case .setAlert = $0 { true } else { $0 == .clearAlert } }
    }

    public func temperature(_ connection: HomeAssistantConnection, token: String) async throws(RemoteError) -> Double {
        try record(.temperature, token: token)
        return celsius
    }

    public func readings(_ connection: HomeAssistantConnection, token: String, from: Instant, to: Instant)
        async throws(RemoteError) -> [TemperatureReading] {
        try record(.readings(from: from, to: to), token: token)
        return history
    }

    public func setAlert(_ connection: HomeAssistantConnection, token: String, celsius: Double) async throws(RemoteError) {
        try record(.setAlert(celsius), token: token)
    }

    public func clearAlert(_ connection: HomeAssistantConnection, token: String) async throws(RemoteError) {
        try record(.clearAlert, token: token)
    }

    private func record(_ call: Call, token: String) throws(RemoteError) {
        if let failure { throw failure }
        calls.append(call)
        tokens.append(token)
    }
}
