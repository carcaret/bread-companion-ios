import Domain

/// Puerto: Home Assistant, para el horno con la luz. Leer su termómetro y poner o quitar su aviso de
/// temperatura, que es quien avisa al iPhone (la app no puede: sin notificaciones push y casi sin
/// segundo plano con la cuenta gratuita de Apple). Los errores, los mismos que con GitHub: sin
/// respuesta, token rechazado, entidad que no existe, un error suyo o algo que no se entiende.
public protocol HomeAssistant: Sendable {
    /// Lo que marca ahora el termómetro. `.invalidContent` si no da un número (sin pilas, sin conexión
    /// con él).
    func temperature(_ connection: HomeAssistantConnection, token: String) async throws(RemoteError) -> Double

    /// Lo que marcó el termómetro entre `from` y `to`: la primera, lo que marcaba en `from`.
    func readings(_ connection: HomeAssistantConnection, token: String, from: Instant, to: Instant)
        async throws(RemoteError) -> [TemperatureReading]

    /// Pone el aviso a esa temperatura y lo activa, todo de una vez. Si ya se ha llegado a ella, avisa
    /// en ese momento.
    func setAlert(_ connection: HomeAssistantConnection, token: String, celsius: Double) async throws(RemoteError)

    /// Desactiva el aviso.
    func clearAlert(_ connection: HomeAssistantConnection, token: String) async throws(RemoteError)
}
