/// Lo que aprende la app de la velocidad de la masa madre y de la levadura al terminar una
/// horneada, con lo que el usuario dijo en los controles.
public enum SpeedLearning {
    /// Cuánto de la diferencia entre lo observado y lo previsto se corrige cada vez: el exponente.
    static let learningRate = 0.3
    static let minimumFactor = 0.5
    static let maximumFactor = 2.0
    /// Los gramos que quedan de masa madre al terminar la horneada (la reserva).
    static let reserveGrams = 10.0

    /// `factor × (observada / prevista)^0,3`, entre 0,5 y 2. Una razón que no es positiva y finita
    /// no enseña nada: el factor queda como está (dentro de los límites).
    public static func update(factor: Double, observedOverPredicted: Double) -> Double {
        guard observedOverPredicted.isFinite, observedOverPredicted > 0 else {
            return Swift.min(maximumFactor, Swift.max(minimumFactor, factor))
        }
        let next = factor * power(observedOverPredicted, learningRate)
        return Swift.min(maximumFactor, Swift.max(minimumFactor, next))
    }

    /// Corrige los factores con los controles de la horneada, en el orden en que se apuntaron.
    ///
    /// - Cada control con fermentación da una estimación del factor: el del paso controlado
    ///   (`PlannedStep.factor`) × observada / prevista. La observada es lo transcurrido en «Sí»,
    ///   entre 0,7 en «Todavía no» y por 0,85 en «Se ha pasado». Con varias respuestas seguidas
    ///   sobre el mismo paso (varios «Todavía no»), cuenta solo la última.
    /// - Los procesos de masa madre corrigen el factor de la masa madre del plan (`jar` de la
    ///   petición de la horneada); los de levadura y el fermento de víspera, `yeastFactor`. Un
    ///   control de horno no enseña nada.
    /// - Si el plan usó masa madre y se hizo algún refresco, la masa madre queda con 10 g de reserva
    ///   y con el día local del último refresco como `lastRefreshed`.
    public static func learn(from bake: Bake) -> (starters: [StarterState], yeastFactor: Double) {
        let request = bake.request
        var starters = request.starters
        var yeastFactor = request.yeastFactor
        let jarIndex = request.jar.flatMap { jar in starters.firstIndex { $0.id == jar.id } }

        for control in lastControls(bake.controls) {
            guard let process = control.process, control.predictedMinutes > 0, control.elapsedMinutes > 0,
                  let step = controlledStep(of: control, in: bake.plan)
            else { continue }
            let observed = observedMinutes(control)
            let usesStarter = isStarter(process)
            if usesStarter, let jarIndex, starters[jarIndex].kind == starterKind(process) {
                let current = starters[jarIndex].factor
                let estimate = (step.factor ?? current) * observed / Double(control.predictedMinutes)
                starters[jarIndex].factor = update(factor: current, observedOverPredicted: estimate / current)
            } else if !usesStarter {
                let estimate = (step.factor ?? yeastFactor) * observed / Double(control.predictedMinutes)
                yeastFactor = update(factor: yeastFactor, observedOverPredicted: estimate / yeastFactor)
            }
        }

        if let jarIndex, let lastRefresh = bake.done.filter({ $0.key.hasPrefix("refresh-") }).values.max() {
            starters[jarIndex].grams = reserveGrams
            starters[jarIndex].lastRefreshed = lastRefresh.localDate
        }
        return (starters, yeastFactor)
    }

    // MARK: - Interno

    /// El último registro de cada paso controlado, en el orden en que se apuntaron esos últimos.
    private static func lastControls(_ controls: [ControlRecord]) -> [ControlRecord] {
        var result: [ControlRecord] = []
        for control in controls {
            result.removeAll { $0.stepID == control.stepID }
            result.append(control)
        }
        return result
    }

    private static func controlledStep(of control: ControlRecord, in plan: Plan) -> PlannedStep? {
        guard let step = plan.steps.first(where: { $0.id == control.stepID }),
              case .control(let controlledID) = step.action
        else { return nil }
        return plan.steps.first { $0.id == controlledID }
    }

    /// Lo que habría durado de verdad el paso según la respuesta.
    private static func observedMinutes(_ control: ControlRecord) -> Double {
        let elapsed = Double(control.elapsedMinutes)
        switch control.answer {
        case .ready: return elapsed
        case .notYet: return elapsed / BakeEngine.notYetProgress
        case .overdone: return elapsed * BakeEngine.overdoneShare
        }
    }

    /// El fermento de masa madre de un proceso (`nil` si es de levadura).
    private static func starterKind(_ process: FermentationProcess) -> FermentKind? {
        let kind: FermentKind?
        switch process {
        case .refresh(let k), .bulk(let k), .finalProof(let k), .moldProof(let k): kind = k
        case .yeastPreferment: kind = nil
        }
        return kind == .wheatStarter || kind == .ryeStarter ? kind : nil
    }

    private static func isStarter(_ process: FermentationProcess) -> Bool { starterKind(process) != nil }

    /// `base^exponent` sin Foundation, para `base > 0`: 2^(exponent × log2 base).
    private static func power(_ base: Double, _ exponent: Double) -> Double {
        exp2Value(exponent * log2Value(base))
    }

    /// 2^y: la parte entera por el exponente y la fraccionaria por la serie de e^(f ln 2).
    private static func exp2Value(_ y: Double) -> Double {
        let whole = y.rounded(.down)
        let fraction = (y - whole) * 0.6931471805599453
        var term = 1.0
        var sum = 1.0
        for n in 1...25 {
            term *= fraction / Double(n)
            sum += term
        }
        return Double(sign: .plus, exponent: Int(whole), significand: sum)
    }
}
