/// Los identificadores de accesibilidad que buscan los tests de interfaz. Los comparten la app y
/// `UITests` (`project.yml`): cambiar uno aquí cambia los dos lados, y un nombre que ya no existe no
/// compila.
enum AccessibilityID {
    // Los datos no se pueden leer
    static let dataRetry = "data-retry"

    // Hoy
    static let todayStatus = "today-status"
    /// La cabecera de un paso (se toca para desplegarlo); su valor dice en qué punto está.
    static func todayStep(_ id: String) -> String { "today-step-\(id)" }
    /// «¿Por qué?» y «Ver en la guía» de un paso desplegado.
    static func todayWhy(_ id: String) -> String { "today-why-\(id)" }
    static func todayGuide(_ id: String) -> String { "today-guide-\(id)" }
    static let todayMarkDone = "today-mark-done"
    static let todayLook = "today-look"
    static let todayCopy = "today-copy"
    static let todayCopied = "today-copied"
    static let todayFinish = "today-finish"
    static let todayStartBake = "today-start-bake"

    // Hojas de Hoy
    /// Una respuesta a un control: «ready», «notYet» u «overdone» (`ControlAnswer.rawValue`).
    static func controlAnswer(_ answer: String) -> String { "control-answer-\(answer)" }
    static let changesOK = "changes-ok"
    static let finishNote = "finish-note"
    static let finishSave = "finish-save"
    static let saveErrorOK = "save-error-ok"
}
