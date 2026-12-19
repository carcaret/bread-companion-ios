/// Lo que pasa cuando el usuario sigue el plan: marca pasos, responde controles y, si no puede usar
/// el horno con la luz, lo dice («Sin horno»). Si hace falta, la app rehace sola lo que queda con el
/// planificador y devuelve lo que ha cambiado. Son las únicas operaciones que cambian el plan de una
/// horneada.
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
    public static func markDone(_ bake: Bake, stepID: StepID, at: Instant) -> (Bake, [PlanChange]) {
        guard bake.done[stepID] == nil, let step = bake.plan.steps.first(where: { $0.id == stepID }), step.kind == .hands
        else { return (bake, []) }
        var marked = bake
        marked.done[stepID] = at
        guard at.adding(minutes: -step.attendedMinutes) - step.start > lateMinutes else { return (marked, []) }
        // Lo que estaba fermentando sigue: no vuelve a empezar desde `at`; le falta lo que diga el modelo.
        let resume = resumePoint(marked, through: lastDoneIndex(marked), moving: stepID, at: at, remainingFraction: nil,
                                 factorOverride: marked.factorOverride)
        return replan(marked, resume: resume, boost: [bake.plan.options.yeastBoost])
    }

    /// Apunta la respuesta al control `stepID` y ajusta lo que queda:
    /// - «Sí»: el control queda hecho; si la duración observada (`ControlObservation`: lo
    ///   transcurrido, como mucho lo esperado) se aparta más de un 15 % de lo esperado, se rehace el
    ///   plan con esa velocidad. Contestado más de 10 min antes de la hora del control («ya está»),
    ///   lo que va detrás empieza ahora aunque no se aparte tanto (con la velocidad de antes). Un
    ///   control retrasado por un hueco no cambia nada.
    /// - «Todavía no»: la espera sigue abierta; se estima que va por el 70 %, se rehace el plan con
    ///   esa velocidad y el 30 % que falta, y el control vuelve al final. Si no llega a la hora, se
    ///   prueba con levadura de apoyo y, si tampoco, se acepta la hora nueva. En un refresco con
    ///   otro refresco detrás se prueba también a seguir ya (el control queda hecho y el siguiente
    ///   refresco va un 30 % más lento, porque la masa madre está floja, y con inóculo 1 o 0,5: no se
    ///   diluye) y gana el mejor plan: uno que llega a uno que no; entre dos que llegan, el de menor
    ///   `Planner.score`; entre dos que no, el que menos se retrasa. En empate, esperar.
    /// - «Se ha pasado»: el control queda hecho; estaba lista al 85 % de lo transcurrido (como mucho,
    ///   de lo esperado), y el siguiente paso con agua apunta a una masa 2 °C más fría. En un refresco
    ///   con otro detrás, ese lleva como poco inóculo 0,5, como tras un «Todavía no»: pasarse y no
    ///   arrancar se confunden a la vista, y no diluir sirve en los dos casos. Si no hay masa madre
    ///   para tanto, lo menos diluido que dé bastante (0,2 y, si no, cualquiera). Lo que quita del horno
    ///   con la luz, en `ovenLightLimits`.
    ///
    /// Lo esperado es lo previsto (`idealMinutes`) o, tras un «Todavía no» en el mismo control, lo
    /// que este estimó.
    ///
    /// Un control de horno (sin fermentación) solo se apunta.
    public static func answer(
        _ bake: Bake, stepID: StepID, _ answer: ControlAnswer, at: Instant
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
            let apart = abs(observed - expected) / expected > readyTolerance
            let early = bake.plan.steps[controlIndex].start - at > lateMinutes
            guard apart || early else { return (answered, []) }
            let resume = resumePoint(answered, through: lastDoneIndex(answered), moving: stepID, at: at, remainingFraction: 1,
                                     factorOverride: apart ? learned : bake.factorOverride)
            return replan(answered, resume: resume, boost: [boost])
        case .notYet:
            // a) Esperar lo que falta.
            let waiting = resumePoint(answered, through: Swift.max(lastDoneIndex(answered), controlIndex - 1), moving: stepID,
                                      at: at, remainingFraction: notYetRemaining, factorOverride: learned)
            var best = search(answered, resume: waiting, boost: [false, true]).map { (answered, waiting, $0) }
            // b) Seguir ya con el refresco siguiente, más lento.
            if let next = nextRefresh(bake, after: controlIndex) {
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
            // Lo menos diluido que dé masa madre bastante: 0,5 si se puede; si no, 0,2; si no, lo que haya.
            let minimums: [Double?] = nextRefresh(bake, after: controlIndex) == nil ? [nil]
                : Planner.lastRefreshInoculums.filter { $0 <= weakStarterMinimumInoculum }.map { $0 }
            guard let outcome = minimums.lazy.compactMap({ search(answered, resume: resume, boost: [boost], minimumNextRefreshInoculum: $0) }).first
            else { return (answered, []) }
            return apply(outcome.plan, to: answered, resume: resume)
        }
    }

    /// El refresco no hecho que va detrás del control `controlIndex` si ese control es el de un
    /// refresco; `nil` si no.
    private static func nextRefresh(_ bake: Bake, after controlIndex: Int) -> PlannedStep? {
        guard case .control(let controlledID) = bake.plan.steps[controlIndex].action, controlledID.refreshNumber != nil else { return nil }
        return bake.plan.steps[(controlIndex + 1)...].first { step in
            if case .refresh = step.action { bake.done[step.id] == nil } else { false }
        }
    }

    /// Lo que quita del horno con la luz un «Se ha pasado»: solo lo de esa misma masa que queda por
    /// hacer. En un refresco, los refrescos siguientes (la masa madre va rápida), pero no la masa
    /// final: que se pase la masa madre no dice nada de cómo irá la masa. En el bloque, la
    /// fermentación final (es la misma masa). En la fermentación final ya no queda nada. Lo que
    /// enciende el usuario en «Tu plan» manda sobre esto (`PlanRequest.ovenLightForced`).
    static func ovenLightLimits(_ bake: Bake) -> Set<OvenLightUse> {
        var limits: Set<OvenLightUse> = []
        for control in bake.controls where control.answer == .overdone {
            switch control.process {
            case .refresh: limits.insert(.refresh)
            case .bulk: limits.insert(.proof)
            default: break
            }
        }
        return limits
    }

    // MARK: - Sin horno

    /// Si se puede decir «Sin horno» en `stepID` a la hora `at`: es una espera en el horno con la luz
    /// (un refresco del día, el bloque o la fermentación final), su masa no ha salido ya y la espera no
    /// ha acabado (nada hecho detrás salvo los pliegues, que van dentro del bloque).
    public static func canGoWithoutOvenLight(_ bake: Bake, stepID: StepID, at: Instant) -> Bool {
        guard bake.ovenLightOut[stepID] == nil, let index = bake.plan.steps.firstIndex(where: { $0.id == stepID }) else { return false }
        let step = bake.plan.steps[index]
        guard OvenLightUse(step.action) != nil, step.place == .ovenLight else { return false }
        return !hasEnded(bake, at: index)
    }

    /// Si la espera `index` ya ha acabado: algo hecho detrás, salvo los pliegues (van dentro del bloque).
    private static func hasEnded(_ bake: Bake, at index: Int) -> Bool {
        bake.plan.steps[(index + 1)...].contains { later in
            if case .fold = later.action { return false }
            return bake.done[later.id] != nil
        }
    }

    /// «Sin horno» en `stepID`: esa espera (`wholeBake` falso: «Este paso») o todas las que quedan
    /// («Todo el pan») dejan de ir al horno con la luz y se rehace lo que queda desde `at`. Si la masa
    /// ya está dentro, sale en `at` (`Bake.ovenLightOut`): la espera no vuelve a empezar y lo que le
    /// falta va enfriándose a temperatura ambiente. Si no se puede (`canGoWithoutOvenLight`), nada cambia.
    public static func withoutOvenLight(_ bake: Bake, stepID: StepID, wholeBake: Bool, at: Instant) -> (Bake, [PlanChange]) {
        guard canGoWithoutOvenLight(bake, stepID: stepID, at: at),
              let index = bake.plan.steps.firstIndex(where: { $0.id == stepID }),
              let use = OvenLightUse(bake.plan.steps[index].action)
        else { return (bake, []) }
        var next = bake
        let refused: Set<OvenLightUse> = wholeBake ? Set(OvenLightUse.allCases) : [use]
        next.request.ovenLightRefused.formUnion(refused)
        next.request.ovenLightForced.subtract(refused)
        var through = Swift.max(lastDoneIndex(bake), startedWaitIndex(bake, before: index, at: at))
        if isInside(bake, at: index, now: at) {
            next.ovenLightOut[stepID] = at
            through = Swift.max(through, index)
        }
        let resume = resumePoint(next, through: through, moving: stepID, at: at, remainingFraction: nil,
                                 factorOverride: next.factorOverride)
        return replan(next, resume: resume, boost: [bake.plan.options.yeastBoost])
    }

    // MARK: - Al horno con luz, a la nevera

    /// Si se puede decir «Al horno con luz» en `stepID` a la hora `at`: una espera a temperatura
    /// ambiente que la receta admite en el horno (un refresco del día, no el de víspera; el bloque; la
    /// fermentación final), con el horno calentando más que la casa, que no ha acabado, no salió ya
    /// del horno ni cambió ya de sitio.
    public static func canGoToOvenLight(_ bake: Bake, stepID: StepID, at: Instant) -> Bool {
        guard bake.request.ovenLightWarms, bake.ovenLightOut[stepID] == nil, bake.placeFrom[stepID] == nil,
              let index = bake.plan.steps.firstIndex(where: { $0.id == stepID }) else { return false }
        let step = bake.plan.steps[index]
        guard OvenLightUse(step.action) != nil, step.place == .ambient, step.id != .refresh(1) else { return false }
        if step.kind == .hands, step.id.refreshNumber == nil { return false }
        return !hasEnded(bake, at: index)
    }

    /// «Al horno con luz» en `stepID`: desde ahora esa espera (y las de su tipo que queden) va al
    /// horno con la luz, como si se hubiera encendido en «Tu plan» (`PlanRequest.ovenLightForced`), y
    /// se rehace lo que queda desde `at`. Si la masa ya está fuera esperando, entra en `at`
    /// (`Bake.placeFrom`): lo que lleva fuera cuenta y lo que falta se templa poco a poco en el horno.
    /// Si no se puede (`canGoToOvenLight`), nada cambia.
    public static func toOvenLight(_ bake: Bake, stepID: StepID, at: Instant) -> (Bake, [PlanChange]) {
        guard canGoToOvenLight(bake, stepID: stepID, at: at),
              let index = bake.plan.steps.firstIndex(where: { $0.id == stepID }),
              let use = OvenLightUse(bake.plan.steps[index].action)
        else { return (bake, []) }
        var next = bake
        next.request.ovenLightRefused.remove(use)
        next.request.ovenLightForced.insert(use)
        if use == .proof { next.request.fridgeProofForced = false }
        return move(next, from: bake, index: index, at: at)
    }

    /// Si se puede decir «A la nevera» en `stepID` a la hora `at`: la fermentación final (o en el
    /// molde) de una receta que la admite en la nevera, que no va ya a la nevera, no ha acabado ni
    /// cambió ya de sitio; con la masa ya fermentando, solo si está fuera (no desde el horno con la luz).
    public static func canGoToFridge(_ bake: Bake, stepID: StepID, at: Instant) -> Bool {
        guard bake.request.allowsFridgeProof, bake.placeFrom[stepID] == nil,
              let index = bake.plan.steps.firstIndex(where: { $0.id == stepID }) else { return false }
        let step = bake.plan.steps[index]
        guard step.action == .proof || step.action == .moldProof, step.kind == .wait, step.place != .fridge else { return false }
        if isInside(bake, at: index, now: at), step.place != .ambient || bake.ovenLightOut[stepID] != nil { return false }
        return !hasEnded(bake, at: index)
    }

    /// «A la nevera» en `stepID`: la fermentación final va a la nevera
    /// (`PlanRequest.fridgeProofForced`) y se rehace lo que queda desde `at`: la app elige cuántas
    /// horas (dentro de las de la receta) y la hora del horno, que se precalienta con el pan en la
    /// nevera. Si la masa ya está fermentando fuera, entra en `at` (`Bake.placeFrom`). Si no se puede
    /// (`canGoToFridge`), nada cambia.
    public static func toFridge(_ bake: Bake, stepID: StepID, at: Instant) -> (Bake, [PlanChange]) {
        guard canGoToFridge(bake, stepID: stepID, at: at), let index = bake.plan.steps.firstIndex(where: { $0.id == stepID })
        else { return (bake, []) }
        var next = bake
        next.request.fridgeProofForced = true
        next.request.fridgeProofRefused = false
        return move(next, from: bake, index: index, at: at)
    }

    /// Rehace el plan con la espera `index` en su sitio nuevo (lo que ya dice `next.request`); si la
    /// masa ya está dentro, entra en `at`.
    private static func move(_ next: Bake, from bake: Bake, index: Int, at: Instant) -> (Bake, [PlanChange]) {
        var next = next
        var through = Swift.max(lastDoneIndex(bake), startedWaitIndex(bake, before: index, at: at))
        if isInside(bake, at: index, now: at) {
            next.placeFrom[bake.plan.steps[index].id] = at
            through = Swift.max(through, index)
        }
        let resume = resumePoint(next, through: through, moving: bake.plan.steps[index].id, at: at, remainingFraction: nil,
                                 factorOverride: next.factorOverride)
        return replan(next, resume: resume, boost: [bake.plan.options.yeastBoost])
    }

    /// La última espera de antes de `index` que ya ha empezado a la hora `at` (−1 si ninguna): al
    /// cambiar de sitio una espera de más adelante, la que está en marcha cuenta como hecha y no
    /// vuelve a empezar en `at`.
    private static func startedWaitIndex(_ bake: Bake, before index: Int, at: Instant) -> Int {
        bake.plan.steps[..<index].indices.last { i in
            let step = bake.plan.steps[i]
            return (step.kind == .wait || step.id.refreshNumber != nil) && isInside(bake, at: i, now: at)
        } ?? -1
    }

    /// Si la masa de la espera `index` ya está dentro: un refresco, desde que se marca; el bloque y la
    /// fermentación final, desde su hora si todo lo de antes con manos o control está hecho.
    private static func isInside(_ bake: Bake, at index: Int, now: Instant) -> Bool {
        let step = bake.plan.steps[index]
        if step.kind == .hands { return bake.done[step.id] != nil }
        guard now >= step.start else { return false }
        return bake.plan.steps[..<index].allSatisfy { ($0.kind != .hands && $0.kind != .control) || bake.done[$0.id] != nil }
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
    /// se queda con el más cercano del último intento que lo tenga (`nil` si ninguno). Sin el horno
    /// con la luz que quitan los «Se ha pasado» (`ovenLightLimits`); `minimumNextRefreshInoculum` va a
    /// `Planner.Limits`.
    private static func search(_ bake: Bake, resume: ResumePoint, boost: [Bool], minimumNextRefreshInoculum: Double? = nil) -> Outcome? {
        let limits = Planner.Limits(noOvenLight: ovenLightLimits(bake), minimumNextRefreshInoculum: minimumNextRefreshInoculum)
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
        _ bake: Bake, through last: Int, moving id: StepID, at: Instant, remainingFraction: Double?,
        factorOverride: [FermentationProcess: Double]
    ) -> ResumePoint {
        var resume = ResumePoint(done: doneSteps(bake, through: last, moving: id), at: at, remainingFraction: remainingFraction,
                                 factorOverride: factorOverride)
        resume.ovenLightOut = bake.ovenLightOut
        resume.placeFrom = bake.placeFrom
        return resume
    }

    /// Los pasos del plan hasta `last`. El que se marca o se responde ahora (`id`) va con su hora
    /// real si se aparta más de 10 min de la prevista; los demás, tal como están en el plan: lo que
    /// se hizo en una operación anterior ya quedó en el plan entonces y no cambia después (un «Sí»
    /// tardío que no rehace el plan no mueve el control en un replan posterior).
    private static func doneSteps(_ bake: Bake, through last: Int, moving id: StepID) -> [PlannedStep] {
        bake.plan.steps.prefix(last + 1).map { $0.id == id ? actual($0, markedAt: bake.done[$0.id]) : $0 }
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
    static func changes(from old: Plan, to new: Plan, done: Set<StepID>) -> [PlanChange] {
        var oldSteps: [StepID: PlannedStep] = [:]
        for step in old.steps { oldSteps[step.id] = step }
        var changes: [PlanChange] = []
        for step in new.steps where !done.contains(step.id) {
            guard let before = oldSteps[step.id] else {
                changes.append(PlanChange(stepID: step.id, field: .added(at: step.start)))
                continue
            }
            if abs(step.start - before.start) >= changeMinutes {
                changes.append(PlanChange(stepID: step.id, field: .start(old: before.start, new: step.start)))
            }
            var kinds = step.ingredients.map(\.kind)
            kinds += before.ingredients.map(\.kind).filter { !kinds.contains($0) }
            for kind in kinds {
                let was = before.ingredients.first { $0.kind == kind }?.grams ?? 0
                let now = step.ingredients.first { $0.kind == kind }?.grams ?? 0
                if abs(now - was) >= changeGrams {
                    changes.append(PlanChange(stepID: step.id, field: .grams(kind, old: was, new: now)))
                }
            }
            if let was = before.waterCelsius, let now = step.waterCelsius, abs(now - was) >= changeCelsius {
                changes.append(PlanChange(stepID: step.id, field: .waterCelsius(old: was, new: now)))
            }
        }
        return changes
    }
}
