/// Lo que devuelve el planificador: el plan elegido o, si ninguno encaja, el más cercano con lo
/// que falla.
public enum PlanResult: Sendable {
    case plan(Plan)
    /// `closest` es `nil` si no se pudo construir ningún plan.
    case noFit(closest: Plan?, conflicts: [Conflict])
}

/// Por qué un plan no encaja.
public enum Conflict: Sendable, Equatable {
    /// Un paso con manos (o un control, o el horno) cae en un hueco.
    case handsInGap(stepID: StepID)
    /// Una espera de fermentación fuera de la nevera se alarga más del margen
    /// (`Planner.stretchAllowance`) mientras no se puede atender: la masa madre o la masa se pasaría.
    case overfermentsInGap(stepID: StepID)
    /// El pan está listo tantos minutos después de la hora pedida.
    case lateBy(minutes: Int)
    /// Para llegar a la hora habría que empezar antes de `earliestStart`.
    case startsBeforeEarliest
    /// Una fermentación pasa de 48 h con cualquier opción.
    case fermentationTooLong
    /// El tarro no tiene la masa madre que piden los refrescos con ninguna opción.
    case notEnoughStarter
    /// Todos los intentos fallan por entrada inválida: un factor, inóculo o hidratación no finitos o ≤ 0.
    case invalidInput
}

/// Prueba muchas opciones con `PlanBuilder` y elige un solo plan (diseño, §7.5):
/// 1. fuera los planes con manos en un hueco o con una masa madre (o una masa) que se pasa en un
///    hueco: una espera que se alarga más de `stretchAllowance` mientras no se puede atender;
/// 2. fuera los que acaban después de la hora pedida o empiezan antes de `earliestStart`;
/// 3. el de menor `score` (mejor pan);
/// 4. en empate, el de menos pasos con manos.
public enum Planner {
    /// Rejilla de horas de inicio.
    static let startStepMinutes = 15
    /// Arranques anteriores al más tardío que se prueban de 15 en 15 min, por si un hueco cambia
    /// el resultado.
    static let earlierStarts = 12
    /// Después, hacia atrás de 60 en 60 min hasta `earliestStart`, como mucho estos más: un pan
    /// que tiene que hacerse la víspera (listo antes de despertarse) sale de ahí.
    static let hourlyStepMinutes = 60
    static let hourlyStarts = 24
    /// Pasos de la cantidad de fermento: masa madre y levadura.
    static let starterRatioStep = 0.05
    static let yeastRatioStep = 0.002
    /// Inóculos del último refresco de masa madre.
    static let lastRefreshInoculums = [1, 0.5, 0.2, 0.1]
    /// Paso de los minutos de la fermentación final en la nevera.
    static let fridgeProofStepMinutes = 60
    /// Dos puntuaciones a menos de esto empatan.
    static let tolerance = 1e-9

    // MARK: - Penalizaciones

    /// Por cada 0,05 de fermento fuera del rango preferido.
    static let fermentPenalty = 10.0
    static let fermentPenaltyUnit = 0.05
    /// Por °C de masa fuera de `doughCelsius` (al amasar y de media en el bloque y la fermentación
    /// final) y por °C de media de un refresco fuera de `refreshCelsius`.
    static let doughPenalty = 5.0
    static let refreshPenalty = 5.0
    /// Cada espera en el horno con la luz (el bloque, los refrescos del mismo día, la fermentación
    /// final): para no usarlo sin necesidad.
    static let ovenLightPenalty = 2.0
    /// Una espera que se alarga más de esta fracción sobre lo ideal penaliza 60 × el exceso: «muchos»
    /// puntos (spec §7.5).
    static let stretchAllowance = 0.25
    static let stretchPenalty = 60.0
    /// Fermentación final fuera de la nevera con la casa de día a `fridgeProofAbove` o más.
    static let warmProofPenalty = 3.0
    /// Por cada hora que el pan está listo antes de la hora pedida. Pesa mucho a propósito: el pan se
    /// quiere a esa hora, así que se empieza más tarde o se usa la nevera antes que acabar horas antes por
    /// unos puntos. Solo se adelanta mucho si no hay otra forma (listo antes de poder hornear por la mañana).
    static let earlyPenaltyPerHour = 20.0
    /// La fermentación final en la nevera cuando el usuario la ha pedido en el horno con la luz: más que
    /// cualquier otra cosa, también que la hora de listo. Solo sale si en el horno no cabe.
    static let unrequestedFridgePenalty = 10_000.0

    /// Elige el plan de una horneada nueva.
    public static func plan(_ request: PlanRequest) -> PlanResult {
        plan(request, resume: nil, pinned: nil)
    }

    /// Lo que una horneada en curso prohíbe al rehacer el plan.
    struct Limits {
        /// Las esperas que no van al horno con la luz tras un «Se ha pasado» (`BakeEngine.ovenLightLimits`),
        /// salvo las que encienda el usuario (`PlanRequest.ovenLightForced`).
        var noOvenLight: Set<OvenLightUse> = []
        /// El siguiente refresco no hecho lleva como poco este inóculo: una masa madre que no ha
        /// arrancado no se diluye, se refresca a proporción baja (spec §7.3).
        var minimumNextRefreshInoculum: Double?
    }

    /// Elige el plan; lo usa también la horneada en curso para rehacer lo que queda. Con `resume`,
    /// el inicio es el del plan original y, con `pinned`, las opciones cuyo primer paso ya está
    /// hecho no cambian. `allowYeastBoost` deja probar la levadura de apoyo y `limits` quita las
    /// opciones que la horneada ya no admite.
    static func plan(
        _ request: PlanRequest, resume: ResumePoint?, pinned: PlanOptions?, allowYeastBoost: Bool = false, limits: Limits = Limits()
    ) -> PlanResult {
        var search = Search(request: request, resume: resume, pinned: pinned, allowYeastBoost: allowYeastBoost, limits: limits)
        return search.run()
    }

    /// Lo malo que es el pan de un plan, en puntos de penalización (0 es lo mejor).
    static func score(_ plan: Plan, request: PlanRequest) -> Double {
        let rules = request.recipe.rules
        var score = optionsPenalty(plan.options, request: request)
        score += doughPenalty * distance(plan.doughCelsius, from: rules.doughCelsius)
        for step in plan.steps {
            if case .refresh = step.action, let range = rules.refreshCelsius, let mean = step.meanCelsius {
                score += refreshPenalty * distance(mean, from: range)
            }
            score += fermentationPenalty(step, request: request)
            // La espera alargada, también la masa madre pasada de pico: `minutes` e `idealMinutes`
            // de un refresco cuentan los dos desde la mezcla.
            if let ideal = step.idealMinutes, ideal > 0 {
                let excess = Double(step.minutes - ideal) / Double(ideal)
                if excess > stretchAllowance { score += stretchPenalty * (excess - stretchAllowance) }
            }
        }
        if case .readyBy(let target) = request.anchor, plan.ready.secondsSinceEpoch < target.secondsSinceEpoch {
            score += earlyPenaltyPerHour * Double(target - plan.ready) / 60
        }
        return score
    }

    /// La masa fuera de su temperatura mientras fermenta (el bloque y la fermentación final), por °C de
    /// media: así el horno con la luz sale a cuenta cuando la casa está fría. La nevera no se mide (en
    /// frío casi no fermenta, y es a propósito): cuenta como la casa de día, para que no gane a la
    /// encimera por no tener grados. 0 en los demás pasos.
    static func fermentationPenalty(_ step: PlannedStep, request: PlanRequest) -> Double {
        switch step.action {
        case .bulk, .proof, .moldProof: break
        default: return 0
        }
        guard step.kind == .wait, let mean = step.place == .fridge ? request.home.day : step.meanCelsius else { return 0 }
        return doughPenalty * distance(mean, from: request.recipe.rules.doughCelsius)
    }

    /// La parte de la puntuación que solo depende de las opciones: fermento fuera del rango
    /// preferido, cada espera en el horno con la luz, fermentación final fuera con calor y nevera
    /// habiendo pedido el horno. Ningún plan con esas opciones puntúa menos.
    static func optionsPenalty(_ options: PlanOptions, request: PlanRequest) -> Double {
        let rules = request.recipe.rules
        var score = 0.0
        if let ferment = request.recipe.ferments.first(where: { $0.kind == request.ferment }) {
            score += fermentPenalty * distance(options.fermentRatio, from: ferment.preferred) / fermentPenaltyUnit
        }
        for place in [options.bulkPlace, options.refreshPlace, options.proofPlace] where place == .ovenLight {
            score += ovenLightPenalty
        }
        if options.proofPlace != .fridge, let above = rules.fridgeProofAbove, request.home.day >= above,
           request.recipe.steps.contains(where: { $0 == .proof || $0 == .moldProof }) {
            score += warmProofPenalty
        }
        if options.proofPlace == .fridge, request.prefersOvenLightProof { score += unrequestedFridgePenalty }
        return score
    }

    /// De `range.lowerBound` a `range.upperBound` en pasos de `step`, con los dos extremos. Cada
    /// valor sale de su índice (`lowerBound + i × step`) redondeado a 3 decimales, para que no se
    /// arrastre el error de coma flotante (0,15 y no 0,15000000000000002), sin salirse del rango; el
    /// extremo de arriba entra tal cual, esté o no en la rejilla.
    static func grid(_ range: ClosedRange<Double>, by step: Double) -> [Double] {
        let lower = range.lowerBound
        let upper = range.upperBound
        let count = Int(((upper - lower) / step + 1e-6).rounded(.down))
        var values = (0...Swift.max(0, count)).map { index in
            Swift.min(Swift.max(((lower + Double(index) * step) * 1000).rounded() / 1000, lower), upper)
        }
        if let last = values.last, upper - last <= 1e-9 {
            values[values.count - 1] = upper
        } else {
            values.append(upper)
        }
        return values
    }

    /// Lo que `value` se sale de `range` (0 si está dentro).
    static func distance(_ value: Double, from range: ClosedRange<Double>) -> Double {
        Swift.max(0, range.lowerBound - value, value - range.upperBound)
    }
}
