import Application
import Domain

/// Home Assistant en la demo: nada sale del iPhone ni toca el Llavero (como la copia en GitHub,
/// `DemoSync`). Sin configurar; al configurarlo, un termómetro que siempre marca 26,4 °C y un aviso
/// que no avisa a nadie. Lo usa solo `CompositionRoot`.
enum DemoHomeAssistant {
    static let celsius = 26.4

    static func thermostat() -> OvenThermostat {
        OvenThermostat(settings: DemoHomeAssistantSettings(), credentials: DemoHomeAssistantCredentials(), home: DemoThermometer())
    }
}

/// La configuración, en memoria.
private actor DemoHomeAssistantSettings: HomeAssistantSettingsStore {
    private var settings = HomeAssistantSettings()

    func load() async throws -> HomeAssistantSettings { settings }
    func save(_ settings: HomeAssistantSettings) async throws { self.settings = settings }
}

/// El token, en memoria.
private actor DemoHomeAssistantCredentials: CredentialStore {
    private var saved: String?

    func token() async throws -> String? { saved }
    func setToken(_ token: String?) async throws { saved = token }
}

/// El termómetro de la demo, siempre a la misma temperatura.
private struct DemoThermometer: HomeAssistant {
    func temperature(_ connection: HomeAssistantConnection, token: String) async throws(RemoteError) -> Double {
        DemoHomeAssistant.celsius
    }

    func readings(_ connection: HomeAssistantConnection, token: String, from: Instant, to: Instant)
        async throws(RemoteError) -> [TemperatureReading] {
        [TemperatureReading(at: from, celsius: DemoHomeAssistant.celsius)]
    }

    func setAlert(_ connection: HomeAssistantConnection, token: String, celsius: Double) async throws(RemoteError) {}

    func clearAlert(_ connection: HomeAssistantConnection, token: String) async throws(RemoteError) {}
}
