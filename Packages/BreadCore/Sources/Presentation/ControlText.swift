import Domain

/// Los textos de un control («¿Está lista?») y de sus respuestas.
public enum ControlText {
    /// La pregunta de un control; `step` es el paso que se controla.
    public static func title(controlling step: PlannedStep) -> String {
        switch step.action {
        case .refresh: "¿Está lista la masa madre?"
        case .preferment: "¿Está listo el fermento?"
        case .bulk: "¿Ha terminado la primera fermentación?"
        case .proof: "¿Está lista para el horno?"
        case .moldProof: "¿Ha llegado casi al borde?"
        case .bake: "¿Está hecho?"
        default: "¿Está listo?"
        }
    }

    public static func answerLabel(_ answer: ControlAnswer) -> String {
        switch answer {
        case .ready: "Sí"
        case .notYet: "Todavía no"
        case .overdone: "Se ha pasado"
        }
    }

    /// Lo que ayuda a elegir la respuesta, si hace falta.
    public static func answerHint(_ answer: ControlAnswer) -> String? {
        answer == .overdone ? "hundida o arrugada" : nil
    }
}
