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
    static let todayDue = "today-due"
    static let todayLook = "today-look"
    static let todayCopy = "today-copy"
    static let todayCopied = "today-copied"
    static let todayFinish = "today-finish"
    static let todayCancel = "today-cancel"
    static let todayStartBake = "today-start-bake"
    /// «Sin horno» de una espera (su id) y las dos respuestas de su pregunta.
    static func todayWithoutOvenLight(_ id: String) -> String { "today-without-oven-light-\(id)" }
    static let withoutOvenLightThisStep = "without-oven-light-this-step"
    static let withoutOvenLightWholeBake = "without-oven-light-whole-bake"
    /// «Al horno con luz» y «A la nevera» de una espera (su id).
    static func todayToOvenLight(_ id: String) -> String { "today-to-oven-light-\(id)" }
    static func todayToFridge(_ id: String) -> String { "today-to-fridge-\(id)" }

    // Hojas de Hoy
    /// Una respuesta a un control: «ready», «notYet» u «overdone» (`ControlAnswer.rawValue`).
    static func controlAnswer(_ answer: String) -> String { "control-answer-\(answer)" }
    static let changesOK = "changes-ok"
    static let finishNote = "finish-note"
    static let finishSave = "finish-save"
    static let saveErrorOK = "save-error-ok"

    // Nuevo plan
    static let newPlanCancel = "new-plan-cancel"
    /// Una receta de «¿Qué pan?» (`Recipe.id`).
    static func newPlanRecipe(_ id: String) -> String { "new-plan-recipe-\(id)" }
    /// Un fermento (`FermentKind.rawValue`).
    static func newPlanFerment(_ kind: String) -> String { "new-plan-ferment-\(kind)" }
    static let newPlanMissingStarter = "new-plan-missing-starter"
    /// Un recipiente de «Cómo lo horneas»: «loose», «mold» o «pot».
    static func newPlanVessel(_ key: String) -> String { "new-plan-vessel-\(key)" }
    /// «Siguiente» (del pan, `bread`, y del fermento, `ferment`) y «Hacer el plan» (`when`): uno por
    /// paso, porque los de debajo en la pila siguen ahí.
    static func newPlanNext(_ stage: String) -> String { "new-plan-next-\(stage)" }
    static let newPlanAddGap = "new-plan-add-gap"
    /// El interruptor «Puedo usar el horno con la luz».
    static let newPlanCanUseOvenLight = "new-plan-can-use-oven-light"
    /// «Quitar» de un hueco solo para este plan.
    static let newPlanRemoveGap = "new-plan-remove-gap"
    static let newPlanNoFit = "new-plan-no-fit"
    static let newPlanTimeline = "new-plan-timeline"
    /// Una fila de la lista del plan (el id de su primer paso).
    static func newPlanStep(_ stepID: String) -> String { newPlanStepPrefix + stepID }
    static let newPlanStepPrefix = "new-plan-step-"
    /// El interruptor de una fermentación en «Horno con luz» de «Tu plan» (`OvenLightUse.rawValue`).
    static func newPlanOvenLight(_ use: String) -> String { "new-plan-oven-light-\(use)" }
    /// El interruptor de la fermentación final en la nevera, en «Tu plan».
    static let newPlanFridgeProof = "new-plan-fridge-proof"
    static let newPlanBegin = "new-plan-begin"

    // Masas madre
    static let startersAdd = "starters-add"
    /// Una masa madre de la lista (su id).
    static func starterRow(_ id: String) -> String { "starter-row-\(id)" }
    /// Un tipo del editor (`FermentKind.rawValue`).
    static func starterKind(_ kind: String) -> String { "starter-kind-\(kind)" }
    static let starterGrams = "starter-grams"
    static let starterSave = "starter-save"

    // Historial
    /// Una horneada pasada (su id).
    static func historyRow(_ id: String) -> String { "history-row-\(id)" }

    // Guía
    /// Una entrada de la guía (su id).
    static func guideEntry(_ id: String) -> String { "guide-entry-\(id)" }

    // Ajustes
    /// Las filas de la pantalla principal de Ajustes, cada una a su pantalla.
    static let settingsGaps = "settings-gaps"
    static let settingsTemperatures = "settings-temperatures"
    static let settingsEquipment = "settings-equipment"
    static let settingsSync = "settings-sync"
    static let settingsHomeAssistant = "settings-home-assistant"
    static let settingsReminders = "settings-reminders"
    static let settingsAddGap = "settings-add-gap"
    /// Un hueco de la lista (su id).
    static func gapRow(_ id: String) -> String { "gap-row-\(id)" }
    static let gapName = "gap-name"
    /// Un día del editor de huecos (1 = lunes … 7 = domingo).
    static func gapWeekday(_ weekday: Int) -> String { "gap-weekday-\(weekday)" }
    static let gapSave = "gap-save"

    // Ajustes: la copia en GitHub
    static let syncStatus = "sync-status"
    /// Debajo del estado, por qué no se ha subido.
    static let syncStatusDetail = "sync-status-detail"
    /// El resultado de lo último que se ha pedido, debajo de la sección.
    static let syncMessage = "sync-message"
    static let syncRepository = "sync-repository"
    static let syncBranch = "sync-branch"
    static let syncPath = "sync-path"
    static let syncToken = "sync-token"
    static let syncSave = "sync-save"
    static let syncNow = "sync-now"
    static let syncResolve = "sync-resolve"
    static let syncDownload = "sync-download"

    // Ajustes: Home Assistant (el termómetro del horno con la luz)
    static let homeAssistantStatus = "home-assistant-status"
    static let homeAssistantURL = "home-assistant-url"
    static let homeAssistantThermometer = "home-assistant-thermometer"
    static let homeAssistantAlert = "home-assistant-alert"
    static let homeAssistantToken = "home-assistant-token"
    static let homeAssistantSave = "home-assistant-save"
}
