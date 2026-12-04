/// Lo que pasa cuando el usuario sigue el plan: marca pasos y responde controles. Si hace falta, la
/// app rehace sola lo que queda con el planificador y devuelve lo que ha cambiado; el usuario nunca
/// decide un cambio. Son las dos únicas operaciones que cambian el plan de una horneada.
///
/// Un paso se marca al acabar sus manos: empezó a la hora marcada menos sus `attendedMinutes`. Lo
/// que hay en el plan hasta el último paso marcado (o hasta el control que se responde) cuenta como
/// hecho y no cambia al rehacer el plan.
public enum BakeEngine {
    /// Marcar un paso más tarde que esto (o un control más lejos de su hora) mueve su hora.
    static let lateMinutes = 10
    /// «Sí» con la duración observada más lejos que esto de lo esperado (en fracción) rehace el plan.
    static let readyTolerance = 0.15
    /// «Todavía no»: le falta un 30 % de lo que dura de verdad (va por el 70 %,
    /// `ControlObservation.notYetProgress`).
    static let notYetRemaining = 0.3
    /// «Todavía no» en un refresco con otro detrás, si se sigue ya: el siguiente va así de lento y
    /// lleva como poco este inóculo (no se diluye una masa madre que no ha arrancado).
    static let weakStarterSlowdown = 1.3
    static let weakStarterMinimumInoculum = 0.5
    /// «Se ha pasado»: el siguiente paso con agua apunta a esto menos.
    static let overdoneWaterOffset = -2.0
    /// Lo mínimo que cuenta como cambio al enseñarlo.
    static let changeMinutes = 10
    static let changeGrams = 1.0
    static let changeCelsius = 1.0

    /// Apunta un paso con manos (`kind == .hands`). Marcado más de 10 min tarde, rehace lo que queda
    /// desde ahora. Las esperas, los controles (se responden con `answer`) y el horno no se marcan:
    /// la horneada no cambia.
    public static func markDone(_ bake: Bake, stepID: String, at: Instant) -> (Bake, [PlanChange]) {
        guard bake.done[stepID] == nil, let step = bake.plan.steps.first(where: { $0.id == stepID }), step.kind == .hands
        else { return (bake, []) }
        var marked = bake
        marked.done[stepID] = at
        guard at.adding(minutes: -step.attendedMinutes) - step.start > lateMinutes else { return (marked, []) }
        // Lo que estaba fermentando sigue: no vuelve a empezar desde `at`.
        let done = doneSteps(marked, through: lastDoneIndex(marked), moving: stepID)
        let fraction = remainingFraction(of: done, at: at, controls: marked.controls)
        let resume = ResumePoint(done: done, at: at, remainingFraction: fraction, factorOverride: marked.factorOverride)
        return replan(marked, resume: resume, boost: [bake.plan.options.yeastBoost])
    }

    /// Apunta la respuesta al control `stepID` y ajusta lo que queda:
    /// - «Sí»: el control queda hecho; si la duración observada (`ControlObservation`: lo
    ///   transcurrido, como mucho lo esperado) se aparta más de un 15 % de lo esperado, se rehace el
    ///   plan con esa velocidad. Un control retrasado por un hueco no cambia nada.
    /// - «Todavía no»: la espera sigue abierta; se estima que va por el 70 %, se rehace el plan con
    ///   esa velocidad y el 30 % que falta, y el control vuelve al final. Si no llega a la hora, se
    ///   prueba con levadura de apoyo y, si tampoco, se acepta la hora nueva. En un refresco con
    ///   otro refresco detrás se prueba también a seguir ya (el control queda hecho y el siguiente
    ///   refresco va un 30 % más lento, porque la masa madre está floja, y con inóculo 1 o 0,5: no se
    ///   diluye) y gana el mejor plan: uno que llega a uno que no; entre dos que llegan, el de menor
    ///   `Planner.score`; entre dos que no, el que menos se retrasa. En empate, esperar.
    /// - «Se ha pasado»: el control queda hecho; estaba lista al 85 % de lo transcurrido (como mucho,
    ///   de lo esperado), y el siguiente paso con agua apunta a una masa 2 °C más fría.
    ///
    /// Lo esperado es lo previsto (`idealMinutes`) o, tras un «Todavía no» en el mismo control, lo
    /// que este estimó.
    ///
    /// Un control de horno (sin fermentación) solo se apunta.
    public static func answer(
        _ bake: Bake, stepID: String, _ answer: ControlAnswer, at: Instant
    ) -> (Bake, [PlanChange]) {
        guard bake.done[stepID] == nil,
              let controlIndex = bake.plan.steps.firstIndex(where: { $0.id == stepID }),
              case .control(let controlledID) = bake.plan.steps[controlIndex].action,
              let controlled = bake.plan.steps.first(where: { $0.id == controlledID })
        else { return (bake, []) }

        let elapsed = at - actual(controlled, markedAt: bake.done[controlledID]).start
        let predicted = controlled.idealMinutes ?? controlled.minutes
        let expected = ControlObservation.expectedMinutes(predicted: predicted, earlier: bake.controls, stepID: stepID)
        let observed = ControlObservation.minutes(answer, elapsed: elapsed, expected: expected)
        var answered = bake
        answered.controls.append(ControlRecord(stepID: stepID, answer: answer, at: at, process: controlled.process,
                                               predictedMinutes: predicted, elapsedMinutes: elapsed))
        if answer != .notYet { answered.done[stepID] = at }
        if answer == .overdone { answered.overdone = true }
        guard let process = controlled.process, predicted > 0, elapsed > 0 else { return (answered, []) }

        // La velocidad con la que se previó el paso controlado, corregida con lo observado.
        let factor = controlled.factor ?? currentFactor(process, bake: bake)
        var learned = bake.factorOverride
        learned[process] = factor * observed / Double(predicted)
        let boost = bake.plan.options.yeastBoost
        switch answer {
        case .ready:
            guard abs(observed - expected) / expected > readyTolerance else { return (answered, []) }
            let resume = resumePoint(answered, through: lastDoneIndex(answered), moving: stepID, at: at, remainingFraction: 1,
                                     factorOverride: learned)
            return replan(answered, resume: resume, boost: [boost])
        case .notYet:
            // a) Esperar lo que falta.
            let waiting = resumePoint(answered, through: Swift.max(lastDoneIndex(answered), controlIndex - 1), moving: stepID,
                                      at: at, remainingFraction: notYetRemaining, factorOverride: learned)
            var best = search(answered, resume: waiting, boost: [false, true]).map { (answered, waiting, $0) }
            // b) Seguir ya con el refresco siguiente, más lento.
            if case .refresh = controlled.action,
               let next = bake.plan.steps[(controlIndex + 1)...].first(where: { step in
                   if case .refresh = step.action { bake.done[step.id] == nil } else { false }
               }) {
                var going = answered
                going.done[stepID] = at
                var overrides = bake.factorOverride
                overrides[process] = (next.factor ?? currentFactor(process, bake: bake)) * weakStarterSlowdown
                let resume = resumePoint(going, through: lastDoneIndex(going), moving: stepID, at: at, remainingFraction: 1,
                                         factorOverride: overrides)
                if let outcome = search(going, resume: resume, boost: [false, true],
                                        minimumNextRefreshInoculum: weakStarterMinimumInoculum),
                   best.map({ outcome.isBetter(than: $0.2, request: bake.request) }) ?? true {
                    best = (going, resume, outcome)
                }
            }
            guard let (chosen, resume, outcome) = best else { return (answered, []) }
            return apply(outcome.plan, to: chosen, resume: resume)
        case .overdone:
            var resume = resumePoint(answered, through: lastDoneIndex(answered), moving: stepID, at: at, remainingFraction: 1,
                                     factorOverride: learned)
            resume.nextWaterTargetOffset = overdoneWaterOffset
            return replan(answered, resume: resume, boost: [boost])
        }
    }

    // MARK: - Rehacer

    /// Un plan rehecho: si encaja y, si no, cuánto se retrasa.
    struct Outcome {
        let plan: Plan
        let fits: Bool
        /// Minutos de retraso si el planificador lo dice (`.lateBy`); `nil` si no hay dato.
        let lateMinutes: Int?

        /// Uno que encaja gana a uno que no; entre dos que encajan, el de menor puntuación; entre dos
        /// que no, el que menos se retrasa.
        func isBetter(than other: Outcome, request: PlanRequest) -> Bool {
            if fits != other.fits { return fits }
            if fits { return Planner.score(plan, request: request) < Planner.score(other.plan, request: request) - Planner.tolerance }
            // Sin `.lateBy` no hay dato de retraso: no gana a uno que lo tiene.
            guard let lateMinutes else { return false }
            guard let otherLate = other.lateMinutes else { return true }
            return lateMinutes < otherLate
        }
    }

    /// Rehace lo que queda y lo aplica; sin ningún plan posible, el plan no cambia.
    private static func replan(_ bake: Bake, resume: ResumePoint, boost: [Bool]) -> (Bake, [PlanChange]) {
        guard let outcome = search(bake, resume: resume, boost: boost) else { return (bake, []) }
        return apply(outcome.plan, to: bake, resume: resume)
    }

    /// Prueba el planificador con cada valor de `allowYeastBoost` hasta que uno encaja; si ninguno,
    /// se queda con el más cercano del último intento que lo tenga (`nil` si ninguno). Tras un «Se
    /// ha pasado» en la horneada, sin horno con luz; `minimumNextRefreshInoculum` va a `Planner.Limits`.
    private static func search(_ bake: Bake, resume: ResumePoint, boost: [Bool], minimumNextRefreshInoculum: Double? = nil) -> Outcome? {
        let limits = Planner.Limits(noOvenLight: bake.overdone, minimumNextRefreshInoculum: minimumNextRefreshInoculum)
        return ladder(boost: boost) {
            Planner.plan(bake.request, resume: resume, pinned: bake.plan.options, allowYeastBoost: $0, limits: limits)
        }
    }

    /// La escalera de `search` con cada intento dado por `attempt`.
    static func ladder(boost: [Bool], attempt: (Bool) -> PlanResult) -> Outcome? {
        var outcome: Outcome?
        for allow in boost {
            switch attempt(allow) {
            case .plan(let plan):
                return Outcome(plan: plan, fits: true, lateMinutes: nil)
            case .noFit(let closest, let conflicts):
                let late = conflicts.lazy.compactMap { conflict -> Int? in
                    if case .lateBy(let minutes) = conflict { minutes } else { nil }
                }.first
                // Un intento sin ningún plan no borra el más cercano de uno anterior.
                if let closest { outcome = Outcome(plan: closest, fits: false, lateMinutes: late) }
            }
        }
        return outcome
    }

    /// La horneada con el plan nuevo, lo aprendido y lo que ha cambiado.
    private static func apply(_ plan: Plan, to bake: Bake, resume: ResumePoint) -> (Bake, [PlanChange]) {
        var replanned = bake
        replanned.plan = plan
        replanned.factorOverride = resume.factorOverride
        return (replanned, changes(from: bake.plan, to: plan, done: Set(resume.done.map(\.id))))
    }

    /// Los pasos hechos del plan (hasta `last`, con su hora real si se marcaron lejos de la prevista)
    /// y lo que queda desde `at`.
    ///
    /// Con el control hecho no queda espera abierta y `remainingFraction` tiene que ser 1: el
    /// constructor se la aplica a la primera fermentación que empieza en `at` (un refresco nuevo),
    /// que con 0 no duraría nada.
    private static func resumePoint(
        _ bake: Bake, through last: Int, moving id: String, at: Instant, remainingFraction: Double,
        factorOverride: [FermentationProcess: Double]
    ) -> ResumePoint {
        ResumePoint(done: doneSteps(bake, through: last, moving: id), at: at, remainingFraction: remainingFraction,
                    factorOverride: factorOverride)
    }

    /// Los pasos del plan hasta `last`. El que se marca o se responde ahora (`id`) va con su hora
    /// real si se aparta más de 10 min de la prevista; los demás, tal como están en el plan: lo que
    /// se hizo en una operación anterior ya quedó en el plan entonces y no cambia después (un «Sí»
    /// tardío que no rehace el plan no mueve el control en un replan posterior).
    private static func doneSteps(_ bake: Bake, through last: Int, moving id: String) -> [PlannedStep] {
        bake.plan.steps.prefix(last + 1).map { $0.id == id ? actual($0, markedAt: bake.done[$0.id]) : $0 }
    }

    /// Lo que falta de la espera de fermentación que sigue en marcha entre los pasos hechos (el
    /// bloque mientras quedan pliegues, un refresco sin su control): 1 − lo transcurrido desde su
    /// inicio / lo esperado, como mínimo 0. Lo esperado es `idealMinutes` o, tras un «Todavía no» en
    /// su control, lo que este estimó (`ControlObservation.expectedMinutes`). Sin ninguna en marcha, 1.
    ///
    /// Sigue en marcha la última espera hecha si detrás solo hay pliegues u hornos (que no la cierran).
    static func remainingFraction(of done: [PlannedStep], at: Instant, controls: [ControlRecord]) -> Double {
        guard let index = done.lastIndex(where: { step in
            switch step.action {
            case .refresh, .preferment: true
            default: step.kind == .wait
            }
        }) else { return 1 }
        let stillRunning = done[(index + 1)...].allSatisfy { step in
            if case .fold = step.action { return true }
            return step.kind == .oven
        }
        let wait = done[index]
        guard stillRunning, wait.process != nil, let ideal = wait.idealMinutes, ideal > 0 else { return 1 }
        let expected = ControlObservation.expectedMinutes(predicted: ideal, earlier: controls, stepID: "control-\(wait.id)")
        return Swift.max(0, 1 - Double(at - wait.start) / expected)
    }

    /// El índice del último paso marcado (−1 si ninguno).
    private static func lastDoneIndex(_ bake: Bake) -> Int {
        bake.plan.steps.lastIndex { bake.done[$0.id] != nil } ?? -1
    }

    /// El paso con la hora a la que empezó de verdad: la marcada menos sus manos, si se aparta más
    /// de 10 min de la prevista.
    private static func actual(_ step: PlannedStep, markedAt: Instant?) -> PlannedStep {
        guard let markedAt else { return step }
        let start = markedAt.adding(minutes: -step.attendedMinutes)
        guard abs(start - step.start) > lateMinutes else { return step }
        var moved = step
        moved.start = start
        return moved
    }

    /// El factor que usa el plan para ese proceso: lo aprendido en esta horneada o, si no, el de la
    /// petición (`PlanRequest.baseFactor`, el mismo que usa el constructor).
    private static func currentFactor(_ process: FermentationProcess, bake: Bake) -> Double {
        bake.factorOverride[process] ?? bake.request.baseFactor
    }

    // MARK: - Cambios

    /// Lo que cambia en los pasos no hechos, en el orden del plan nuevo: la hora (10 min o más), los
    /// gramos de cada ingrediente (1 g o más; uno nuevo cambia desde 0 y uno que desaparece, a 0), el
    /// agua (1 °C o más) y los pasos nuevos.
    static func changes(from old: Plan, to new: Plan, done: Set<String>) -> [PlanChange] {
        var oldSteps: [String: PlannedStep] = [:]
        for step in old.steps { oldSteps[step.id] = step }
        var changes: [PlanChange] = []
        for step in new.steps where !done.contains(step.id) {
            guard let before = oldSteps[step.id] else {
                changes.append(PlanChange(stepID: step.id, field: .added, old: "", new: clock(step.start)))
                continue
            }
            if abs(step.start - before.start) >= changeMinutes {
                changes.append(PlanChange(stepID: step.id, field: .start, old: clock(before.start), new: clock(step.start)))
            }
            var names = step.ingredients.map(\.name)
            names += before.ingredients.map(\.name).filter { !names.contains($0) }
            for name in names {
                let was = before.ingredients.first { $0.name == name }?.grams ?? 0
                let now = step.ingredients.first { $0.name == name }?.grams ?? 0
                if abs(now - was) >= changeGrams {
                    changes.append(PlanChange(stepID: step.id, field: .grams(name), old: "\(rounded(was)) g", new: "\(rounded(now)) g"))
                }
            }
            if let was = before.waterCelsius, let now = step.waterCelsius, abs(now - was) >= changeCelsius {
                changes.append(PlanChange(stepID: step.id, field: .waterCelsius, old: "\(rounded(was)) °C", new: "\(rounded(now)) °C"))
            }
        }
        return changes
    }

    /// "HH:MM" en la hora local del instante.
    private static func clock(_ instant: Instant) -> String {
        let time = instant.localTime
        return twoDigits(time.hour) + ":" + twoDigits(time.minute)
    }

    private static func twoDigits(_ value: Int) -> String { value < 10 ? "0\(value)" : "\(value)" }

    private static func rounded(_ value: Double) -> Int { Int(value.rounded()) }
}
