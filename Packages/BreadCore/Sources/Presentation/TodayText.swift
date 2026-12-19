/// Los textos propios de la pantalla «Hoy»: botones, avisos y la pastilla de la cabecera. Los de
/// los pasos, controles y cambios están en `StepText`, `ControlText` y `ChangeText`.
public enum TodayText {
    /// La pastilla de la cabecera: «en hora» o «+25 min».
    public static func status(_ status: PlanText.Status) -> String {
        switch status {
        case .onTime: "en hora"
        case .late(let minutes): "+\(TimeText.duration(minutes: minutes))"
        }
    }

    /// «Hecho a las 07:42».
    public static func doneAt(_ time: String) -> String {
        "Hecho a las \(time)"
    }

    /// El paso con manos de ahora que aún no toca: «Toca a las 07:30».
    public static func dueAt(_ time: String) -> String {
        "Toca a las \(time)"
    }

    // MARK: - La lista

    public static let planSection = "Plan"
    public static let markDone = "Hecho"
    public static let look = "Mirar"
    public static let why = "¿Por qué?"
    public static let seeInGuide = "Ver en la guía"
    public static let copyForClaude = "Copiar plan para Claude"
    public static let copied = "Copiado"
    public static let finish = "Terminar"
    public static let cancelBake = "Cancelar este pan"

    /// Lo que dice VoiceOver de la marca de cada paso (✔ ● ◐ ○ ◆).
    public static let stateDone = "Hecho"
    public static let stateNow = "Ahora"
    public static let stateRunning = "En marcha"
    public static let statePending = "Pendiente"
    public static let stateControl = "Control"
    /// Y si está desplegado: «Ahora, plegado».
    public static func stepValue(_ state: String, expanded: Bool) -> String {
        "\(state), \(expansion(expanded))"
    }

    /// Si algo que se abre y se cierra («¿Por qué?») está abierto.
    public static func expansion(_ expanded: Bool) -> String {
        expanded ? "desplegado" : "plegado"
    }

    // MARK: - Hojas

    /// La cabecera de las señales en la hoja de un control.
    public static let signals = "Qué mirar"
    public static let ok = "Vale"
    public static let cancel = "Cancelar"
    /// «Sin horno» en una espera en el horno con luz, y su pregunta: solo esa espera o todo lo que queda.
    public static let withoutOvenLight = "Sin horno"
    public static let withoutOvenLightTitle = "¿Sin horno?"
    public static let withoutOvenLightThisStep = "Este paso"
    public static let withoutOvenLightWholeBake = "Todo el pan"
    /// Lo contrario: una espera a temperatura ambiente al horno con luz, y la fermentación final a la nevera.
    public static let toOvenLight = "Al horno con luz"
    public static let toFridge = "A la nevera"
    public static let finishTitle = "Terminar la horneada"
    public static let notePlaceholder = "Nota (opcional): cómo ha salido"
    public static let save = "Guardar"
    /// La confirmación de «Cancelar este pan».
    public static let cancelBakeTitle = "¿Cancelar este pan?"
    public static let cancelBakeMessage = "Se quita el pan en marcha sin guardarlo en el historial ni aprender de él."
    public static let cancelBakeConfirm = "Cancelar el pan"
    public static let keepBake = "Seguir con el pan"

    // MARK: - Sin horneada

    public static let noBake = "Todavía no hay pan en marcha"
    public static let noBakeMessage = "Cuando empieces uno, aquí tendrás sus pasos con la hora de cada uno."
    public static let startBake = "Empezar un pan"
    public static let newPlan = "Nuevo plan"
}
