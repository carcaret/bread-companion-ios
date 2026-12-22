// La búsqueda de `Planner`: las combinaciones de opciones y horas de inicio que prueba y cómo elige.

/// Un plan probado, con lo que falla y su puntuación.
struct Candidate {
    let plan: Plan
    let conflicts: [Conflict]
    let score: Double
    let handsSteps: Int

    /// Mejor pan; en empate, menos pasos con manos. En empate total gana el primero encontrado.
    func isBetter(than other: Candidate) -> Bool {
        if score < other.score - Planner.tolerance { return true }
        if score > other.score + Planner.tolerance { return false }
        return handsSteps < other.handsSteps
    }

    /// Sin masa pasada en un hueco antes que con ella (un pan que llega tarde aún sale bien; uno
    /// pasado, no); después, menos conflictos; en empate, menos retraso y después mejor pan.
    func isCloser(than other: Candidate) -> Bool {
        if overferments != other.overferments { return !overferments }
        if conflicts.count != other.conflicts.count { return conflicts.count < other.conflicts.count }
        if lateMinutes != other.lateMinutes { return lateMinutes < other.lateMinutes }
        return isBetter(than: other)
    }

    /// Alguna espera se pasa en un hueco (`Conflict.overfermentsInGap`).
    var overferments: Bool {
        conflicts.contains { if case .overfermentsInGap = $0 { true } else { false } }
    }

    /// Minutos de retraso sobre la hora pedida (0 si llega).
    var lateMinutes: Int {
        for conflict in conflicts { if case .lateBy(let minutes) = conflict { return minutes } }
        return 0
    }
}

/// Recorre las combinaciones de opciones de la más prometedora a la menos y, para cada una, las
/// horas de inicio que encajan con el ancla.
struct Search {
    let request: PlanRequest
    let resume: ResumePoint?
    let pinned: PlanOptions?
    let allowYeastBoost: Bool
    let limits: Planner.Limits
    /// Al reanudar, el inicio del plan original.
    let fixedStart: Instant?
    /// Los tramos bloqueados de toda la búsqueda, calculados una vez: desde la víspera del inicio más
    /// temprano posible hasta `Timeline.windowMinutes` (y un día) después del más tardío. Valen para
    /// cada plan probado y para mirar sus conflictos (de más no cambia nada: solo cuentan los que
    /// tocan los pasos).
    let spans: [Span]

    var best: Candidate?
    var closest: Candidate?
    var fermentationTooLong = false
    var notEnoughStarter = false
    /// Algún intento falló por entrada inválida, y alguno por otra cosa.
    var invalidInput = false
    var otherFailure = false

    init(request: PlanRequest, resume: ResumePoint?, pinned: PlanOptions?, allowYeastBoost: Bool, limits: Planner.Limits) {
        self.request = request
        self.resume = resume
        self.pinned = pinned
        self.allowYeastBoost = allowYeastBoost
        self.limits = limits
        let fixedStart = resume.map { resume in
            resume.done.min { $0.start.secondsSinceEpoch < $1.start.secondsSinceEpoch }?.start ?? resume.at
        }
        self.fixedStart = fixedStart
        var instants = [request.earliestStart]
        switch request.anchor {
        case .readyBy(let instant), .startAt(let instant): instants.append(instant)
        }
        if let fixedStart { instants.append(fixedStart) }
        if let at = resume?.at { instants.append(at) }
        let seconds = instants.map(\.secondsSinceEpoch)
        let offset = request.earliestStart.utcOffsetSeconds
        let day = 24 * 60
        spans = blockedSpans(
            request.gaps, extra: request.extraBlocked,
            from: Instant(secondsSinceEpoch: seconds.min() ?? 0, utcOffsetSeconds: offset).adding(minutes: -day),
            to: Instant(secondsSinceEpoch: seconds.max() ?? 0, utcOffsetSeconds: offset).adding(minutes: Timeline.windowMinutes + day),
            utcOffset: request.utcOffsets.seconds(on:))
    }

    mutating func run() -> PlanResult {
        // De menos a más penalización por las opciones: en cuanto esa parte sola supera al mejor
        // plan encontrado, ninguna combinación que quede puede ganarle.
        let combinations = optionCombinations()
            .map { ($0, Planner.optionsPenalty($0, request: request)) }
            .enumerated()
            .sorted { $0.element.1 != $1.element.1 ? $0.element.1 < $1.element.1 : $0.offset < $1.offset }
            .map(\.element)
        for (options, bound) in combinations {
            if let best, bound > best.score + Planner.tolerance { break }
            explore(options)
        }
        if let best { return .plan(best.plan) }
        if let closest { return .noFit(closest: closest.plan, conflicts: closest.conflicts) }
        if fermentationTooLong { return .noFit(closest: nil, conflicts: [.fermentationTooLong]) }
        if notEnoughStarter { return .noFit(closest: nil, conflicts: [.notEnoughStarter]) }
        return .noFit(closest: nil, conflicts: invalidInput && !otherFailure ? [.invalidInput] : [])
    }

    // MARK: - Opciones

    /// Todas las combinaciones de opciones que admite la receta, salvo las fijadas por `pinned`.
    func optionCombinations() -> [PlanOptions] {
        let recipe = request.recipe
        guard let ferment = recipe.ferments.first(where: { $0.kind == request.ferment }) else { return [] }
        let pins = pinnedFields()

        var ratios: [Double]
        switch request.ferment {
        case .wheatStarter, .ryeStarter: ratios = Planner.grid(ferment.allowed, by: Planner.starterRatioStep)
        case .freshYeast, .dryYeast: ratios = Planner.grid(ferment.allowed, by: Planner.yeastRatioStep)
        case .yeastPreferment: ratios = [ferment.allowed.lowerBound]
        }
        var inoculums: [Double?] = request.ferment.isStarter ? Planner.lastRefreshInoculums : [nil]
        var firstInoculums: [Double?] = wakeUpStepID() != nil ? StarterRefreshes.wakeUpInoculums : [nil]
        // La app usa el horno con la luz para templar una casa fría, no para forzar con calor (§7.5):
        // el bloque y la fermentación final solo van si la casa de día está por debajo de la
        // temperatura de masa de la receta; los refrescos del mismo día (con dos o más: hay refresco
        // de arranque), si está por debajo de la de sus refrescos. El usuario puede encender
        // cualquiera de ellas en «Tu plan» (`ovenLightForced`).
        let coldForDough = request.home.day < recipe.rules.doughCelsius.lowerBound
        let coldForRefresh = recipe.rules.refreshCelsius.map { request.home.day < $0.lowerBound } ?? false
        let hasBulk = recipe.steps.contains { if case .bulk = $0 { true } else { false } }
        var bulkPlaces: [Place] = hasBulk && coldForDough ? [.ambient, .ovenLight] : [.ambient]
        var refreshPlaces: [Place] = coldForRefresh && wakeUpStepID() != nil ? [.ambient, .ovenLight] : [.ambient]
        var proofs: [(Place, Int?)] = coldForDough ? [(.ambient, nil), (.ovenLight, nil)] : [(.ambient, nil)]
        let fridgeProofs = fridgeProofOptions()
        proofs += fridgeProofs
        var boosts = allowYeastBoost ? [false, true] : [false]

        // Las que enciende el usuario («Tu plan»): solo al horno, si calienta y si existen. La
        // fermentación final encendida no pierde la nevera: el horno es para cuando espera fuera, y
        // la nevera, para cuando no cabe antes de un hueco.
        let forced = request.ovenLightWarms ? request.ovenLightForced : []
        if forced.contains(.bulk), hasBulk { bulkPlaces = [.ovenLight] }
        if forced.contains(.refresh), wakeUpStepID() != nil { refreshPlaces = [.ovenLight] }
        if forced.contains(.proof) { proofs = [(.ovenLight, nil)] + fridgeProofs }
        // Lo que quita un «Se ha pasado», salvo lo que haya encendido el usuario.
        let limited = request.ovenLightWarms ? limits.noOvenLight.subtracting(forced) : Set(OvenLightUse.allCases)
        if limited.contains(.bulk) { bulkPlaces = [.ambient] }
        if limited.contains(.refresh) { refreshPlaces = [.ambient] }
        if limited.contains(.proof) {
            proofs.removeAll { $0.0 == .ovenLight }
            if proofs.isEmpty { proofs = [(.ambient, nil)] }
        }
        // Las esperas sin horno («Sin horno»); si ya empezaron, la opción queda fijada más abajo.
        let refused = request.ovenLightRefused
        if refused.contains(.bulk) { bulkPlaces = [.ambient] }
        if refused.contains(.refresh) { refreshPlaces = [.ambient] }
        if refused.contains(.proof) {
            proofs.removeAll { $0.0 == .ovenLight }
            if proofs.isEmpty { proofs = [(.ambient, nil)] }
        }
        // La nevera que elige el usuario para la fermentación final («Tu plan», «A la nevera»).
        if request.fridgeProofForced, !fridgeProofs.isEmpty {
            proofs = fridgeProofs
        } else if request.fridgeProofRefused {
            proofs.removeAll { $0.0 == .fridge }
            if proofs.isEmpty { proofs = [(.ambient, nil)] }
        }
        if let minimum = limits.minimumNextRefreshInoculum {
            // El siguiente refresco no hecho es uno de arranque si queda alguno; si no, el último.
            let done = Set(resume?.done.map(\.id) ?? [])
            if wakeUpStepIDs().contains(where: { !done.contains($0) }) {
                firstInoculums.removeAll { ($0 ?? 0) < minimum }
            } else {
                inoculums.removeAll { ($0 ?? 0) < minimum }
            }
        }

        if let pinned {
            if pins.ferment { ratios = [pinned.fermentRatio] }
            if pins.yeastBoost { boosts = [pinned.yeastBoost] }
            if pins.inoculum { inoculums = [pinned.lastRefreshInoculum] }
            if pins.firstInoculum { firstInoculums = [pinned.firstRefreshInoculum] }
            if pins.bulk { bulkPlaces = [pinned.bulkPlace] }
            if pins.refresh { refreshPlaces = [pinned.refreshPlace] }
            if pins.proof { proofs = [(pinned.proofPlace, pinned.fridgeProofMinutes)] }
        }
        // Los refrescos del día que quedan, al horno si lo pide el usuario aunque alguno ya se hiciera
        // fuera (el hecho se queda donde estuvo: `PlanBuilder` mira su sitio).
        if forced.contains(.refresh), wakeUpStepID() != nil, !limited.contains(.refresh) { refreshPlaces = [.ovenLight] }
        // Una espera que cambió de sitio con la masa dentro («Al horno con luz», «A la nevera») sigue
        // donde está ahora.
        let moved = resume?.placeFrom ?? [:]
        if moved[.bulk] != nil { bulkPlaces = [.ovenLight] }
        if moved.keys.contains(where: { $0.refreshNumber != nil }) { refreshPlaces = [.ovenLight] }
        if moved[.proof] != nil || moved[.moldProof] != nil {
            proofs = request.fridgeProofForced && !fridgeProofs.isEmpty ? fridgeProofs : [(.ovenLight, nil)]
        }

        var combinations: [PlanOptions] = []
        for ratio in ratios {
            for first in firstInoculums {
                for inoculum in inoculums {
                    for refreshPlace in refreshPlaces {
                        for bulk in bulkPlaces {
                            for (proof, fridgeMinutes) in proofs {
                                for boost in boosts {
                                    combinations.append(PlanOptions(
                                        fermentRatio: ratio, lastRefreshInoculum: inoculum, bulkPlace: bulk, proofPlace: proof,
                                        yeastBoost: boost, fridgeProofMinutes: fridgeMinutes, firstRefreshInoculum: first,
                                        refreshPlace: refreshPlace))
                                }
                            }
                        }
                    }
                }
            }
        }
        return combinations
    }

    /// La fermentación final en la nevera, de hora en hora dentro de `rules.fridgeProofHours` (ninguna
    /// si la receta no la admite).
    func fridgeProofOptions() -> [(Place, Int?)] {
        guard let hours = request.recipe.rules.fridgeProofHours else { return [] }
        let low = Int((hours.lowerBound * 60).rounded(.up))
        let high = Int((hours.upperBound * 60).rounded(.down))
        guard low <= high else { return [] }
        return stride(from: low, through: high, by: Planner.fridgeProofStepMinutes).map { (.fridge, $0) }
    }

    /// El primer refresco de arranque, si lo hay (`wakeUpStepIDs`).
    func wakeUpStepID() -> StepID? { wakeUpStepIDs().first }

    /// Los ids de los refrescos de arranque si la masa madre lleva más de 3 días en la nevera el día
    /// del arranque más tardío posible: entonces se prueba su inóculo. (Un arranque anterior con 3
    /// días o menos no lo lleva y el constructor no mira esa opción.)
    func wakeUpStepIDs() -> [StepID] {
        guard let jar = request.jar else { return [] }
        let latestStart: Instant
        if let fixedStart {
            latestStart = fixedStart
        } else {
            switch request.anchor {
            case .startAt(let start): latestStart = start
            case .readyBy(let target):
                latestStart = target.secondsSinceEpoch > request.earliestStart.secondsSinceEpoch ? target : request.earliestStart
            }
        }
        return StarterRefreshes.wakeUpStepIDs(jar: jar, daysInFridge: jar.lastRefreshed.days(until: latestStart.localDate))
    }

    /// Qué opciones no cambian porque su primer paso ya está hecho: el fermento y el inóculo del
    /// último refresco con ese refresco (el último), el fermento de víspera o la mezcla hechos (los
    /// refrescos de antes no dependen de la cantidad de fermento); la levadura de apoyo (va en la
    /// mezcla) con la mezcla hecha; el inóculo de los refrescos de arranque con el último de ellos hecho; el
    /// sitio del bloque con el reposo hecho; la fermentación final con ella ya empezada (entre los pasos
    /// hechos: no al marcar el formado, que es cuando empieza y aún puede ir a la nevera si fuera se
    /// pasaría en un hueco); el sitio de los refrescos del mismo día con el segundo refresco hecho.
    func pinnedFields() -> (ferment: Bool, yeastBoost: Bool, firstInoculum: Bool, inoculum: Bool, bulk: Bool, proof: Bool, refresh: Bool) {
        guard let pinned, let resume else { return (false, false, false, false, false, false, false) }
        let done = Set(resume.done.map(\.id))
        var lastRefresh = done.contains(.mix)
        if !lastRefresh, let start = fixedStart,
           let plan = PlanBuilder.build(request, options: pinned, start: start, resume: nil),
           let last = plan.steps.last(where: { if case .refresh = $0.action { true } else { false } }) {
            lastRefresh = done.contains(last.id)
        }
        let ferment = lastRefresh || done.contains(.preferment)
        // Los de arranque comparten inóculo: queda fijado con el último de ellos hecho.
        let firstInoculum = done.contains(.mix) || wakeUpStepIDs().last.map(done.contains) == true
        let proofStarted = done.contains(.proof) || done.contains(.moldProof)
        return (ferment, done.contains(.mix), firstInoculum, lastRefresh, done.contains(.rest), proofStarted,
                done.contains(.refresh(2)) || done.contains(.mix) || done.contains(.preferment))
    }

    // MARK: - Horas de inicio

    /// Prueba unas opciones en las horas de inicio que tocan según el ancla.
    mutating func explore(_ options: PlanOptions) {
        if let fixedStart {
            consider(build(options, start: fixedStart), mustStartBeforeEarliest: false)
            return
        }
        switch request.anchor {
        case .startAt(let start):
            consider(build(options, start: start), mustStartBeforeEarliest: false)
        case .readyBy(let target):
            exploreReadyBy(options, target: target)
        }
    }

    /// El arranque más tardío (rejilla de 15 min desde `earliestStart`) que acaba a tiempo, por
    /// búsqueda binaria; los 12 anteriores de 15 en 15 min y, después, hacia atrás de 60 en 60 min
    /// hasta `earliestStart` (como mucho 24 más). Vale cualquiera que llegue a tiempo, pero
    /// estar listo antes penaliza mucho (`earlyPenaltyPerHour`).
    mutating func exploreReadyBy(_ options: PlanOptions, target: Instant) {
        let earliest = request.earliestStart
        let lastIndex = (target - earliest) / Planner.startStepMinutes
        var cache: [Int: Plan?] = [:]
        func plan(_ index: Int) -> Plan? {
            if let cached = cache[index] { return cached }
            let built = build(options, start: earliest.adding(minutes: index * Planner.startStepMinutes))
            cache[index] = built
            return built
        }
        func onTime(_ index: Int) -> Bool {
            guard let plan = plan(index) else { return false }
            return plan.ready.secondsSinceEpoch <= target.secondsSinceEpoch
        }

        // Ni empezando lo antes posible llega: haría falta empezar antes. Si así algo se pasa en un
        // hueco, se prueba a empezar más tarde, de hora en hora (como mucho 24), hasta la primera
        // hora en que nada se pasa: las siguientes llegan aún más tarde. Se deja de probar en cuanto
        // llega más tarde que el más cercano que ya se tiene sin nada pasado.
        guard lastIndex >= 0, onTime(0) else {
            consider(plan(0), mustStartBeforeEarliest: true)
            guard let first = plan(0), !overfermentedInGaps(pending(first)).isEmpty else { return }
            let hourly = Planner.hourlyStepMinutes / Planner.startStepMinutes
            for hour in 1...Planner.hourlyStarts {
                guard let later = plan(hour * hourly) else { continue }
                if let closest, !closest.overferments, later.ready - target > closest.lateMinutes { break }
                consider(later, mustStartBeforeEarliest: true)
                if overfermentedInGaps(pending(later)).isEmpty { break }
            }
            return
        }
        var low = 0
        var high = lastIndex
        while low < high {
            let middle = (low + high + 1) / 2
            if onTime(middle) { low = middle } else { high = middle - 1 }
        }
        // El primero que ya no llega, por si ninguno encaja: es de los más cercanos.
        if low < lastIndex { consider(plan(low + 1), mustStartBeforeEarliest: false) }
        let hourly = Planner.hourlyStepMinutes / Planner.startStepMinutes
        let fine = Array(stride(from: low, through: Swift.max(0, low - Planner.earlierStarts), by: -1))
        let coarse = Array(stride(from: low - Planner.earlierStarts - hourly, through: 0, by: -hourly).prefix(Planner.hourlyStarts))
        for index in fine + coarse {
            guard let plan = plan(index), plan.ready.secondsSinceEpoch <= target.secondsSinceEpoch else { continue }
            consider(plan, mustStartBeforeEarliest: false)
        }
    }

    mutating func build(_ options: PlanOptions, start: Instant) -> Plan? {
        switch PlanBuilder.attempt(request, options: options, start: start, resume: resume, spans: spans) {
        case .success(let plan): return plan
        case .failure(let failure):
            if failure == .fermentationTooLong { fermentationTooLong = true }
            if failure == .notEnoughStarter { notEnoughStarter = true }
            if failure == .invalidInput { invalidInput = true } else { otherFailure = true }
            return nil
        }
    }

    // MARK: - Elegir

    mutating func consider(_ plan: Plan?, mustStartBeforeEarliest: Bool) {
        guard let plan else { return }
        let candidate = Candidate(
            plan: plan, conflicts: conflicts(of: plan, mustStartBeforeEarliest: mustStartBeforeEarliest),
            score: Planner.score(plan, request: request),
            handsSteps: plan.steps.filter { $0.kind == .hands }.count)
        if candidate.conflicts.isEmpty {
            if best.map(candidate.isBetter) ?? true { best = candidate }
        } else if closest.map(candidate.isCloser) ?? true {
            closest = candidate
        }
    }

    /// Las reglas 1 y 2: manos en un hueco, empezar antes de `earliestStart` (o necesitarlo para
    /// llegar) y acabar tarde. Los pasos ya hechos no cuentan.
    func conflicts(of plan: Plan, mustStartBeforeEarliest: Bool) -> [Conflict] {
        let pending = pending(plan)
        var conflicts: [Conflict] = handsInGaps(pending, spans: spans).map { .handsInGap(stepID: $0) }
        conflicts += overfermentedInGaps(pending, spans: spans).map { .overfermentsInGap(stepID: $0) }
        let startsEarly = resume == nil && pending.first.map { $0.start.secondsSinceEpoch < request.earliestStart.secondsSinceEpoch } == true
        if mustStartBeforeEarliest || startsEarly { conflicts.append(.startsBeforeEarliest) }
        if case .readyBy(let target) = request.anchor, plan.ready.secondsSinceEpoch > target.secondsSinceEpoch {
            conflicts.append(.lateBy(minutes: plan.ready - target))
        }
        return conflicts
    }

    /// Los pasos que quedan por hacer (todos en un plan nuevo).
    func pending(_ plan: Plan) -> [PlannedStep] {
        let done = Set(resume?.done.map(\.id) ?? [])
        return plan.steps.filter { !done.contains($0.id) }
    }

    /// Las esperas de fermentación fuera de la nevera que se alargan más del margen
    /// (`Planner.stretchAllowance`) y en las que lo alargado toca un tramo bloqueado: acaban en un
    /// hueco (o justo antes, sin sitio para el paso siguiente) y nadie las atiende hasta que acaba.
    /// En la nevera la masa casi no fermenta y aguanta.
    func overfermentedInGaps(_ steps: [PlannedStep], spans: [Span]? = nil) -> [StepID] {
        let spans = spans ?? self.spans
        return steps.compactMap { step in
            guard step.process != nil, let ideal = step.idealMinutes, ideal > 0, step.place != .fridge,
                  Double(step.minutes - ideal) / Double(ideal) > Planner.stretchAllowance else { return nil }
            let overrun = Span(start: step.start.adding(minutes: ideal), end: step.start.adding(minutes: step.minutes))
            return spans.contains { $0.overlaps(overrun) } ? step.id : nil
        }
    }

    /// Los pasos con manos, controles y hornos que tocan un tramo bloqueado (los mismos huecos
    /// que mira el constructor).
    func handsInGaps(_ steps: [PlannedStep], spans: [Span]) -> [StepID] {
        return steps.compactMap { step in
            guard step.attendedMinutes > 0 || step.kind == .control else { return nil }
            let start = step.start.secondsSinceEpoch
            let end = start + step.attendedMinutes * 60
            let touches = spans.contains { span in
                let blockStart = span.start.secondsSinceEpoch
                let blockEnd = span.end.secondsSinceEpoch
                // Un control (0 min) toca el tramo si cae dentro, incluido su principio.
                return end == start ? blockStart <= start && start < blockEnd : blockStart < end && start < blockEnd
            }
            return touches ? step.id : nil
        }
    }
}
