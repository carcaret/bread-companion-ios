/// Lo que aprende la app de la velocidad de la masa madre y de la levadura al terminar una
/// horneada, con lo que el usuario dijo en los controles.
public enum SpeedLearning {
    /// Cuánto de la diferencia entre lo observado y lo previsto se corrige cada vez: el exponente.
    static let learningRate = 0.3
    static let minimumFactor = 0.5
    static let maximumFactor = 2.0

    /// `factor × (observada / prevista)^0,3`, entre 0,5 y 2. Una razón que no es positiva y finita
    /// no enseña nada: el factor queda como está (dentro de los límites).
    public static func update(factor: Double, observedOverPredicted: Double) -> Double {
        guard observedOverPredicted.isFinite, observedOverPredicted > 0 else {
            return Swift.min(maximumFactor, Swift.max(minimumFactor, factor))
        }
        let next = factor * power(observedOverPredicted, learningRate)
        return Swift.min(maximumFactor, Swift.max(minimumFactor, next))
    }

    /// Corrige los factores con los controles de la horneada: una sola actualización por factor.
    ///
    /// - Cada control con fermentación da una estimación del factor: el del paso controlado
    ///   (`PlannedStep.factor`) × observada / prevista, con la observada de `ControlObservation`
    ///   (en «Sí» y «Se ha pasado», lo transcurrido como mucho lo esperado; en «Todavía no», entre
    ///   0,7). Con varias respuestas seguidas sobre el mismo paso (varios «Todavía no»), cuenta solo
    ///   la última.
    /// - Las estimaciones de cada factor se combinan con la media geométrica y el factor se corrige
    ///   una vez: `factor × (media / factor)^0,3`. Tres controles igual de lentos enseñan lo mismo
    ///   que uno.
    /// - Los procesos de masa madre corrigen el factor de la masa madre del plan (`jar` de la
    ///   petición de la horneada); los de levadura y el fermento de víspera, `yeastFactor`. Un
    ///   control de horno no enseña nada, ni el de una masa madre que no es la del plan.
    /// - Si el plan usó masa madre y se hizo algún refresco, la masa madre queda con la reserva
    ///   (`StarterRefreshes.reserveGrams`) y con el día local del último refresco como `lastRefreshed`.
    public static func learn(from bake: Bake) -> (starters: [StarterState], yeastFactor: Double) {
        let request = bake.request
        var starters = request.starters
        var yeastFactor = request.yeastFactor
        let jarIndex = request.jar.flatMap { jar in starters.firstIndex { $0.id == jar.id } }

        var starterEstimates: [Double] = []
        var yeastEstimates: [Double] = []
        let controls = bake.controls
        for (index, control) in controls.enumerated() where !controls[(index + 1)...].contains(where: { $0.stepID == control.stepID }) {
            guard let process = control.process, control.predictedMinutes > 0, control.elapsedMinutes > 0,
                  let step = controlledStep(of: control, in: bake.plan)
            else { continue }
            let expected = ControlObservation.expectedMinutes(predicted: control.predictedMinutes, earlier: Array(controls[..<index]),
                                                             stepID: control.stepID)
            let observed = ControlObservation.minutes(control.answer, elapsed: control.elapsedMinutes, expected: expected)
            let ratio = observed / Double(control.predictedMinutes)
            if let kind = starterKind(process) {
                if let jarIndex, starters[jarIndex].kind == kind {
                    starterEstimates.append((step.factor ?? starters[jarIndex].factor) * ratio)
                }
            } else {
                yeastEstimates.append((step.factor ?? yeastFactor) * ratio)
            }
        }
        if let jarIndex, let mean = geometricMean(starterEstimates) {
            let current = starters[jarIndex].factor
            starters[jarIndex].factor = update(factor: current, observedOverPredicted: mean / current)
        }
        if let mean = geometricMean(yeastEstimates) {
            yeastFactor = update(factor: yeastFactor, observedOverPredicted: mean / yeastFactor)
        }

        if let jarIndex, let lastRefresh = bake.done.filter({ $0.key.hasPrefix("refresh-") }).values.max() {
            starters[jarIndex].grams = StarterRefreshes.reserveGrams
            starters[jarIndex].lastRefreshed = lastRefresh.localDate
        }
        return (starters, yeastFactor)
    }

    // MARK: - Interno

    /// La media geométrica de las estimaciones positivas y finitas; `nil` si no hay ninguna.
    private static func geometricMean(_ values: [Double]) -> Double? {
        let valid = values.filter { $0.isFinite && $0 > 0 }
        guard !valid.isEmpty else { return nil }
        return exp2Value(valid.reduce(0) { $0 + log2Value($1) } / Double(valid.count))
    }

    private static func controlledStep(of control: ControlRecord, in plan: Plan) -> PlannedStep? {
        guard let step = plan.steps.first(where: { $0.id == control.stepID }),
              case .control(let controlledID) = step.action
        else { return nil }
        return plan.steps.first { $0.id == controlledID }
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
