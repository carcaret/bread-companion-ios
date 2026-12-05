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
    case handsInGap(stepID: String)
    /// Una espera de fermentación fuera de la nevera se alarga más del margen
    /// (`Planner.stretchAllowance`) mientras no se puede atender: la masa madre o la masa se pasaría.
    case overfermentsInGap(stepID: String)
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
    /// Por °C de masa fuera de `doughCelsius` y por °C de media de un refresco fuera de `refreshCelsius`.
    static let doughPenalty = 5.0
    static let refreshPenalty = 5.0
    /// Cada espera en el horno con la luz (el bloque, los refrescos del mismo día, la fermentación
    /// final): para no usarlo sin necesidad.
    static let ovenLightPenalty = 2.0
    /// Una espera que se alarga más de esta fracción sobre lo ideal penaliza 60 × el exceso: «muchos»
    /// puntos (spec §7.5), más que estar listo horas antes.
    static let stretchAllowance = 0.25
    static let stretchPenalty = 60.0
    /// Fermentación final fuera de la nevera con la casa de día a `fridgeProofAbove` o más.
    static let warmProofPenalty = 3.0
    /// Por cada hora que el pan está listo antes de la hora pedida.
    static let earlyPenaltyPerHour = 1.0

    /// Elige el plan de una horneada nueva.
    public static func plan(_ request: PlanRequest) -> PlanResult {
        plan(request, resume: nil, pinned: nil)
    }

    /// Lo que una horneada en curso prohíbe al rehacer el plan.
    struct Limits {
        /// Tras un «se ha pasado»: nada en el horno con luz (ni refrescos, ni bloque, ni fermentación final).
        var noOvenLight = false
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

    /// La parte de la puntuación que solo depende de las opciones: fermento fuera del rango
    /// preferido, cada espera en el horno con la luz y fermentación final fuera con calor. Ningún
    /// plan con esas opciones puntúa menos.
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

// MARK: - La búsqueda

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
private struct Search {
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
        // El horno con la luz es para templar una casa fría, no para forzar con calor (§7.5): el
        // bloque y la fermentación final solo van si la casa de día está por debajo de la
        // temperatura de masa de la receta; los refrescos del mismo día (con dos o más: hay refresco
        // de arranque), si está por debajo de la de sus refrescos.
        let coldForDough = request.home.day < recipe.rules.doughCelsius.lowerBound
        let coldForRefresh = recipe.rules.refreshCelsius.map { request.home.day < $0.lowerBound } ?? false
        let hasBulk = recipe.steps.contains { if case .bulk = $0 { true } else { false } }
        var bulkPlaces: [Place] = hasBulk && coldForDough ? [.ambient, .ovenLight] : [.ambient]
        var refreshPlaces: [Place] = coldForRefresh && wakeUpStepID() != nil ? [.ambient, .ovenLight] : [.ambient]
        var proofs: [(Place, Int?)] = coldForDough ? [(.ambient, nil), (.ovenLight, nil)] : [(.ambient, nil)]
        if let hours = recipe.rules.fridgeProofHours {
            let low = Int((hours.lowerBound * 60).rounded(.up))
            let high = Int((hours.upperBound * 60).rounded(.down))
            if low <= high {
                for minutes in stride(from: low, through: high, by: Planner.fridgeProofStepMinutes) { proofs.append((.fridge, minutes)) }
            }
        }
        var boosts = allowYeastBoost ? [false, true] : [false]

        if limits.noOvenLight || !request.ovenLightAllowed {
            bulkPlaces.removeAll { $0 == .ovenLight }
            refreshPlaces.removeAll { $0 == .ovenLight }
            proofs.removeAll { $0.0 == .ovenLight }
        }
        if let minimum = limits.minimumNextRefreshInoculum {
            // El siguiente refresco no hecho es el de arranque si no está hecho; si no, el último.
            let done = Set(resume?.done.map(\.id) ?? [])
            if let wakeUp = wakeUpStepID(), !done.contains(wakeUp) {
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

    /// El id del refresco de arranque si la masa madre lleva más de 3 días en la nevera el día del
    /// arranque más tardío posible: entonces se prueba su inóculo. (Un arranque anterior con 3
    /// días o menos no lo lleva y el constructor no mira esa opción.)
    func wakeUpStepID() -> String? {
        guard let jar = request.jar else { return nil }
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
        return StarterRefreshes.wakeUpStepID(jar: jar, daysInFridge: jar.lastRefreshed.days(until: latestStart.localDate))
    }

    /// Qué opciones no cambian porque su primer paso ya está hecho: el fermento y el inóculo del
    /// último refresco con ese refresco (el último), el fermento de víspera o la mezcla hechos (los
    /// refrescos de antes no dependen de la cantidad de fermento); la levadura de apoyo (va en la
    /// mezcla) con la mezcla hecha; el inóculo del refresco de arranque con ese refresco hecho; el
    /// sitio del bloque con el reposo hecho; la fermentación final con el formado hecho; el sitio de
    /// los refrescos del mismo día con el segundo refresco hecho.
    func pinnedFields() -> (ferment: Bool, yeastBoost: Bool, firstInoculum: Bool, inoculum: Bool, bulk: Bool, proof: Bool, refresh: Bool) {
        guard let pinned, let resume else { return (false, false, false, false, false, false, false) }
        let done = Set(resume.done.map(\.id))
        var lastRefresh = done.contains("mix")
        if !lastRefresh, let start = fixedStart,
           let plan = PlanBuilder.build(request, options: pinned, start: start, resume: nil),
           let last = plan.steps.last(where: { if case .refresh = $0.action { true } else { false } }) {
            lastRefresh = done.contains(last.id)
        }
        let ferment = lastRefresh || done.contains("preferment")
        let firstInoculum = done.contains("mix") || wakeUpStepID().map(done.contains) == true
        return (ferment, done.contains("mix"), firstInoculum, lastRefresh, done.contains("rest"), done.contains("shape"),
                done.contains("refresh-2") || done.contains("mix") || done.contains("preferment"))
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
    /// hasta `earliestStart` (como mucho 24 más). Vale cualquiera que llegue a tiempo: estar listo
    /// antes solo penaliza (`earlyPenaltyPerHour`).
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
    func overfermentedInGaps(_ steps: [PlannedStep], spans: [Span]? = nil) -> [String] {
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
    func handsInGaps(_ steps: [PlannedStep], spans: [Span]) -> [String] {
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
