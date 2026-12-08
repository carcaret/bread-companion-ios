import Application
import Domain
import Observation
import Presentation

/// La sección «Home Assistant» de Ajustes: dónde está, qué termómetro y qué aviso usa, el token (que
/// va al Llavero) y lo que marca ahora el termómetro, o por qué no se sabe.
@MainActor
@Observable
public final class HomeAssistantModel {
    // Los campos de la configuración
    public var url = ""
    public var thermometer = HomeAssistantConnection.defaultThermometer
    public var alert = HomeAssistantConnection.defaultAlert
    public var token = ""

    /// Lo que marca el termómetro, por qué no se sabe o que no está configurado.
    public private(set) var status = HomeAssistantText.notConfigured
    /// Si el estado es un problema (en naranja).
    public private(set) var hasProblem = false
    /// Lo mismo en corto, para la fila de Ajustes: «26,4 °C», «Sin configurar», «Sin conexión» o «Revisar».
    public private(set) var summary = HomeAssistantText.notConfigured
    /// Hay una configuración guardada: entonces los campos van plegados.
    public private(set) var isConfigured = false
    /// Hay una operación pedida en marcha: el botón espera.
    public private(set) var isWorking = false

    private let thermostat: OvenThermostat

    public init(thermostat: OvenThermostat) {
        self.thermostat = thermostat
    }

    /// Al abrir la app: los campos con lo guardado y lo que marca el termómetro.
    public func load() async {
        let (connection, savedToken) = await thermostat.configuration
        if let connection {
            url = connection.url
            thermometer = connection.thermometer
            alert = connection.alert
        }
        token = savedToken ?? ""
        isConfigured = connection != nil
        show(await thermostat.temperature())
    }

    /// Dirección y token escritos, sin contar los espacios: lo mínimo para guardar.
    public var canSave: Bool {
        !url.trimmingWhitespace().isEmpty && !token.trimmingWhitespace().isEmpty
    }

    /// «Guardar y probar»: guarda la configuración y el token, y lee el termómetro. El termómetro y
    /// el aviso vacíos toman los de siempre.
    public func configure() async {
        guard canSave else { return }
        let connection = HomeAssistantConnection(url: url.trimmingWhitespace(),
                                                 thermometer: Self.orDefault(thermometer, HomeAssistantConnection.defaultThermometer),
                                                 alert: Self.orDefault(alert, HomeAssistantConnection.defaultAlert))
        isWorking = true
        status = HomeAssistantText.checking
        summary = HomeAssistantText.checking
        hasProblem = false
        do {
            show(try await thermostat.configure(connection, token: token.trimmingWhitespace()))
            isConfigured = true
        } catch {
            status = HomeAssistantText.saveFailed
            summary = HomeAssistantText.checkInside
            hasProblem = true
        }
        url = connection.url
        thermometer = connection.thermometer
        alert = connection.alert
        isWorking = false
    }

    /// Qué ha pasado y qué revisar.
    public static func reason(_ error: RemoteError) -> String {
        switch error {
        case .unreachable: HomeAssistantText.offline
        case .unauthorized: HomeAssistantText.tokenRejected
        case .notFound: HomeAssistantText.notFound
        case .invalidContent: HomeAssistantText.noReading
        case .failed, .conflict: HomeAssistantText.failed
        }
    }

    private func show(_ reading: Result<Double, RemoteError>?) {
        switch reading {
        case nil:
            status = HomeAssistantText.notConfigured
            summary = status
            hasProblem = false
        case .success(let celsius)?:
            status = TemperatureText.measured(celsius)
            summary = status
            hasProblem = false
        case .failure(let error)?:
            status = Self.reason(error)
            summary = error == .unreachable ? HomeAssistantText.offlineShort : HomeAssistantText.checkInside
            hasProblem = true
        }
    }

    private static func orDefault(_ text: String, _ fallback: String) -> String {
        let trimmed = text.trimmingWhitespace()
        return trimmed.isEmpty ? fallback : trimmed
    }
}
