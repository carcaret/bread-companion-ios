/// Los textos de la sección «Home Assistant» de Ajustes: el termómetro del horno con la luz y su
/// aviso de temperatura.
public enum HomeAssistantText {
    public static let section = "Home Assistant"
    public static let footer = "Mientras haya algo en el horno con la luz, la app pone el aviso de temperatura de Home Assistant "
        + "a la temperatura del plan, para que te avise de cuándo apagar y encender la luz, y lo quita al sacarlo. "
        + "Al acabar cada espera guarda la temperatura media que marcó el termómetro. "
        + "Home Assistant tiene que estar a tiro: en casa o con la VPN. El token se guarda en el Llavero del iPhone."
    public static let url = "Dirección"
    public static let urlPrompt = "http://…:8123"
    public static let thermometer = "Termómetro"
    public static let alert = "Aviso"
    /// Lo que se ve en los campos vacíos: el termómetro y el aviso de siempre (`HomeAssistantConnection`).
    public static let thermometerPrompt = "sensor.cocina_temperatura"
    public static let alertPrompt = "switch.cocina_temperatura_aviso"
    public static let token = "Token de acceso"
    public static let tokenPrompt = "Pégalo aquí"
    public static let save = "Guardar y probar"

    /// La fila del estado: lo que marca el termómetro o por qué no se sabe.
    public static let status = "Ahora marca"
    public static let notConfigured = "Sin configurar"
    public static let checking = "Comprobando…"
    public static let saveFailed = "No se pudo guardar la configuración."
    /// En la fila de Ajustes, si no se puede leer el termómetro: sin conexión o algo que revisar dentro.
    public static let offlineShort = "Sin conexión"
    public static let checkInside = "Revisar"
    /// El plegable con los campos, una vez configurado.
    public static let connection = "Conexión"

    // Por qué no se pudo leer el termómetro: qué pasa y qué revisar, con los nombres de los campos.
    public static let offline = "Sin conexión con Home Assistant. Revisa la dirección; fuera de casa, enciende la VPN."
    public static let tokenRejected = "Home Assistant no acepta el token."
    public static let notFound = "Home Assistant no encuentra el termómetro. Revisa su nombre."
    public static let noReading = "El termómetro no da temperatura ahora. Mira si tiene pilas."
    public static let failed = "Home Assistant ha respondido con un error. Prueba más tarde."
}
