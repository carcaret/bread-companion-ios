import Domain

/// Los textos de la actividad en directo (pantalla de bloqueo y Dynamic Island). Los calcula la app
/// y la extensión de widget solo los pinta.
public enum LiveActivityText {
    /// «Listo vie 15:40».
    public static func ready(_ ready: Instant) -> String {
        "Listo \(TimeText.weekdayShort(ready.localDate)) \(TimeText.hourMinute(ready))"
    }

    /// «Pliegue 1 · 22:15».
    public static func next(_ title: String, at start: Instant) -> String {
        "\(title) · \(TimeText.hourMinute(start))"
    }

    /// Cuando ya no quedan pasos con manos ni controles.
    public static let nothingLeft = "Solo falta el horno"

    /// En lugar de la cuenta atrás, cuando ya es la hora del paso.
    public static let now = "Ahora"
}
