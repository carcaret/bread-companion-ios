/// Dónde está Home Assistant y qué entidades suyas usa la app: el termómetro que se mete en el horno
/// con la luz y el interruptor de su aviso de temperatura (la integración `aviso_temperatura`, que
/// avisa al iPhone al llegar a una temperatura y al bajar un grado de ella).
public struct HomeAssistantConnection: Hashable, Sendable {
    /// «http://192.168.1.10:8123».
    public var url: String
    /// El sensor de temperatura.
    public var thermometer: String
    /// El interruptor del aviso de temperatura de ese termómetro.
    public var alert: String

    /// Lo que proponen los ajustes: el termómetro de la cocina y su aviso.
    public static let defaultThermometer = "sensor.cocina_temperatura"
    public static let defaultAlert = "switch.cocina_temperatura_aviso"

    public init(url: String, thermometer: String = defaultThermometer, alert: String = defaultAlert) {
        self.url = url
        self.thermometer = thermometer
        self.alert = alert
    }
}
