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
    /// «Sí» más lejos que esto de lo previsto (en fracción) rehace el plan.
    static let readyTolerance = 0.15
    /// «Todavía no»: va por el 70 % y le falta un 30 % de lo que dura de verdad.
    static let notYetProgress = 0.7
    static let notYetRemaining = 0.3
    /// «Se ha pasado»: estaba lista al 85 % de lo transcurrido.
    static let overdoneShare = 0.85
    /// «Se ha pasado»: el siguiente paso con agua apunta a esto menos.
    static let overdoneWaterOffset = -2.0
    /// Lo mínimo que cuenta como cambio al enseñarlo.
    static let changeMinutes = 10
    static let changeGrams = 1.0
    static let changeCelsius = 1.0

    /// Apunta el paso. Marcado más de 10 min tarde, rehace lo que queda desde ahora.
    public static func markDone(_ bake: Bake, stepID: String, at: Instant, request: PlanRequest) -> (Bake, [PlanChange]) {
        guard bake.done[stepID] == nil, let step = bake.plan.steps.first(where: { $0.id == stepID }) else { return (bake, []) }
        var marked = bake
        marked.done[stepID] = at
        guard at.adding(minutes: -step.attendedMinutes) - step.start > lateMinutes else { return (marked, []) }
        let resume = resumePoint(marked, through: lastDoneIndex(marked), at: at, remainingFraction: 1,
                                 factorOverride: marked.factorOverride)
        return replan(marked, resume: resume, request: request, boost: [bake.plan.options.yeastBoost])
    }

    /// Apunta la respuesta al control `stepID` y ajusta lo que queda:
    /// - «Sí»: el control queda hecho; si lo transcurrido se aparta más de un 15 % de lo previsto, se
    ///   rehace el plan con la velocidad observada.
    /// - «Todavía no»: la espera sigue abierta; se estima que va por el 70 %, se rehace el plan con
    ///   esa velocidad y el 30 % que falta, y el control vuelve al final. Si no llega a la hora, se
    ///   prueba con levadura de apoyo y, si tampoco, se acepta la hora nueva.
    /// - «Se ha pasado»: el control queda hecho; estaba lista al 85 % de lo transcurrido, y el
    ///   siguiente paso con agua apunta a una masa 2 °C más fría.
    ///
    /// Un control de horno (sin fermentación) solo se apunta.
    public static func answer(
        _ bake: Bake, stepID: String, _ answer: ControlAnswer, at: Instant, request: PlanRequest
    ) -> (Bake, [PlanChange]) {
        guard bake.done[stepID] == nil,
              let controlIndex = bake.plan.steps.firstIndex(where: { $0.id == stepID }),
              case .control(let controlledID) = bake.plan.steps[controlIndex].action,
              let controlled = bake.plan.steps.first(where: { $0.id == controlledID })
        else { return (bake, []) }

        let elapsed = at - actual(controlled, markedAt: bake.done[controlledID]).start
        let predicted = controlled.idealMinutes ?? controlled.minutes
        var answered = bake
        answered.controls.append(ControlRecord(stepID: stepID, answer: answer, at: at, process: controlled.process,
                                               predictedMinutes: predicted, elapsedMinutes: elapsed))
        if answer != .notYet { answered.done[stepID] = at }
        guard let process = controlled.process, predicted > 0, elapsed > 0 else { return (answered, []) }

        // La velocidad con la que se previó el paso controlado, corregida con lo observado.
        let factor = controlled.factor ?? currentFactor(process, bake: bake, request: request)
        func learning(_ observed: Double) -> [FermentationProcess: Double] {
            var overrides = bake.factorOverride
            overrides[process] = factor * observed / Double(predicted)
            return overrides
        }
        let boost = bake.plan.options.yeastBoost
        switch answer {
        case .ready:
            guard abs(Double(elapsed - predicted)) / Double(predicted) > readyTolerance else { return (answered, []) }
            let resume = resumePoint(answered, through: lastDoneIndex(answered), at: at, remainingFraction: 0,
                                     factorOverride: learning(Double(elapsed)))
            return replan(answered, resume: resume, request: request, boost: [boost])
        case .notYet:
            let resume = resumePoint(answered, through: Swift.max(lastDoneIndex(answered), controlIndex - 1), at: at,
                                     remainingFraction: notYetRemaining, factorOverride: learning(Double(elapsed) / notYetProgress))
            return replan(answered, resume: resume, request: request, boost: [false, true])
        case .overdone:
            var resume = resumePoint(answered, through: lastDoneIndex(answered), at: at, remainingFraction: 0,
                                     factorOverride: learning(Double(elapsed) * overdoneShare))
            resume.nextWaterTargetOffset = overdoneWaterOffset
            return replan(answered, resume: resume, request: request, boost: [boost])
        }
    }

    // MARK: - Rehacer

    /// Prueba el planificador con cada valor de `allowYeastBoost` hasta que uno encaja; si ninguno,
    /// se queda con el más cercano del último. Sin ningún plan posible, el plan no cambia.
    private static func replan(_ bake: Bake, resume: ResumePoint, request: PlanRequest, boost: [Bool]) -> (Bake, [PlanChange]) {
        var chosen: Plan?
        attempts: for allow in boost {
            switch Planner.plan(request, resume: resume, pinned: bake.plan.options, allowYeastBoost: allow) {
            case .plan(let plan):
                chosen = plan
                break attempts
            case .noFit(let closest, _):
                chosen = closest
            }
        }
        guard let plan = chosen else { return (bake, []) }
        var replanned = bake
        replanned.plan = plan
        replanned.factorOverride = resume.factorOverride
        return (replanned, changes(from: bake.plan, to: plan, done: Set(resume.done.map(\.id))))
    }

    /// Los pasos hechos del plan (hasta `last`, con su hora real si se marcaron lejos de la prevista)
    /// y lo que queda desde `at`.
    private static func resumePoint(
        _ bake: Bake, through last: Int, at: Instant, remainingFraction: Double, factorOverride: [FermentationProcess: Double]
    ) -> ResumePoint {
        let done = bake.plan.steps.prefix(last + 1).map { actual($0, markedAt: bake.done[$0.id]) }
        return ResumePoint(done: done, at: at, remainingFraction: remainingFraction, factorOverride: factorOverride)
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
    /// masa madre (con masa madre) o el de la levadura.
    private static func currentFactor(_ process: FermentationProcess, bake: Bake, request: PlanRequest) -> Double {
        if let override = bake.factorOverride[process] { return override }
        if let jar = request.starters.first(where: { $0.kind == request.ferment }),
           request.ferment == .wheatStarter || request.ferment == .ryeStarter {
            return jar.factor
        }
        return request.yeastFactor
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
