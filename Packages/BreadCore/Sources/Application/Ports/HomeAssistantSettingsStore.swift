/// Lo que se recuerda de Home Assistant entre arranques (el token no: va al Llavero).
public struct HomeAssistantSettings: Hashable, Sendable {
    /// `nil` = sin configurar.
    public var connection: HomeAssistantConnection?
    /// La temperatura a la que la app puso el aviso, mientras lo tenga puesto ella: así solo quita el
    /// que puso ella, y si el usuario lo quita con la masa dentro, no lo vuelve a poner.
    public var armedCelsius: Double?

    public init(connection: HomeAssistantConnection? = nil, armedCelsius: Double? = nil) {
        self.connection = connection
        self.armedCelsius = armedCelsius
    }
}

/// Puerto: dónde se guarda la configuración de Home Assistant (`home-assistant.json`, al lado de los datos).
public protocol HomeAssistantSettingsStore: Sendable {
    /// La guardada, o la vacía si nunca se guardó. Lanza si hay algo que no se puede leer.
    func load() async throws -> HomeAssistantSettings
    func save(_ settings: HomeAssistantSettings) async throws
}
