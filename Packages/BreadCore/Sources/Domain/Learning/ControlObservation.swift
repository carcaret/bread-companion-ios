/// Lo que dice una respuesta a un control sobre lo que dura de verdad la espera controlada. La
/// usan la horneada en curso (`BakeEngine`) y el aprendizaje al terminar (`SpeedLearning`).
enum ControlObservation {
    /// «Todavía no»: la espera va por el 70 %.
    static let notYetProgress = 0.7
    /// «Se ha pasado»: estaba lista al 85 % de lo que se esperaba.
    static let overdoneShare = 0.85

    /// Minutos que habría durado la espera según la respuesta, con `elapsed` minutos desde su
    /// inicio y `expected` los que se esperaban al responder:
    /// - «Sí»: lo transcurrido, como mucho lo esperado. Un control que llega tarde porque un hueco
    ///   lo retrasa no dice que la masa fuera más lenta, solo que a esa hora ya estaba.
    /// - «Se ha pasado»: el 85 % de eso mismo.
    /// - «Todavía no»: lo transcurrido / 0,7.
    static func minutes(_ answer: ControlAnswer, elapsed: Int, expected: Double) -> Double {
        let elapsed = Double(elapsed)
        switch answer {
        case .ready: return Swift.min(elapsed, expected)
        case .overdone: return Swift.min(elapsed, expected) * overdoneShare
        case .notYet: return elapsed / notYetProgress
        }
    }

    /// Lo que se esperaba de la espera al responder: lo previsto (`idealMinutes`) o, si antes hubo
    /// un «Todavía no» en ese mismo control, lo que estimó el último si es más.
    static func expectedMinutes(predicted: Int, earlier: [ControlRecord], stepID: StepID) -> Double {
        guard let last = earlier.last(where: { $0.stepID == stepID && $0.answer == .notYet }) else { return Double(predicted) }
        return Swift.max(Double(predicted), minutes(.notYet, elapsed: last.elapsedMinutes, expected: Double(predicted)))
    }
}
