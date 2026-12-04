/// El plan no se puede construir con esas opciones.
struct Impossible: Error {}

/// Una espera de fermentación: qué proceso, con qué masa, dónde y a qué velocidad.
struct Fermentation {
    /// Durante las 2 primeras horas la masa está a la temperatura con la que se mezcló.
    static let freshMixMinutes = 120

    let process: FermentationProcess
    let inoculum: Double
    let hydration: Double
    let place: Place
    let mixCelsius: Double
    let factor: Double
    let coldStartDays: Int?
    /// Multiplica lo que da el modelo (0,75 con levadura de apoyo).
    var scale = 1.0
    /// Duración elegida en lugar del modelo (la fermentación final en la nevera).
    var fixedMinutes: Int?

    /// Temperatura de la masa a cada hora, con la mezcla hecha en `mixedAt`.
    func temperature(mixedAt: Instant, home: Home) -> (Instant) -> Double {
        let place = place
        if fixedMinutes != nil { return { home.celsius(at: $0, place: place) } }
        let freshUntil = mixedAt.secondsSinceEpoch + Self.freshMixMinutes * 60
        let mixCelsius = mixCelsius
        return { $0.secondsSinceEpoch < freshUntil ? mixCelsius : home.celsius(at: $0, place: place) }
    }

    /// Minutos desde `start`: `fraction` de lo que pide el modelo (o de la duración elegida).
    /// `coldStart` dice si cuenta el arranque en frío (no, si la espera ya estaba en marcha).
    func minutes(start: Instant, mixedAt: Instant, home: Home, fraction: Double, coldStart: Bool) throws -> Int {
        let full: Double
        if let fixedMinutes {
            full = Double(fixedMinutes)
        } else {
            guard let model = FermentationModel.duration(
                process, inoculum: inoculum, hydration: hydration, start: start,
                temperature: temperature(mixedAt: mixedAt, home: home), factor: factor,
                coldStartDays: coldStart ? coldStartDays : nil
            ) else { throw Impossible() }
            full = Double(model) * scale
        }
        guard fraction.isFinite, fraction >= 0 else { throw Impossible() }
        return Int((full * fraction).rounded(.up))
    }

    /// Media de la temperatura en pasos de 15 min sobre `minutes` minutos desde `start`.
    func meanCelsius(start: Instant, minutes: Int, mixedAt: Instant, home: Home) -> Double {
        let temperature = temperature(mixedAt: mixedAt, home: home)
        let samples = Swift.max(1, (minutes + 14) / 15)
        var sum = 0.0
        for sample in 0..<samples { sum += temperature(start.adding(minutes: sample * 15)) }
        return sum / Double(samples)
    }
}

/// El reloj de la simulación: coloca los pasos uno tras otro respetando los huecos, alarga la
/// espera anterior cuando un paso con manos tiene que esperar y, al reanudar, copia los pasos
/// hechos y salta a `ResumePoint.at`.
struct Timeline {
    /// La espera cuyo final marca el paso siguiente.
    private struct OpenWait {
        let index: Int
        /// Lo antes que puede acabar.
        var end: Instant
        let fermentation: Fermentation?
        let mixedAt: Instant
        let isDone: Bool
    }

    private let home: Home
    private let spans: [Span]
    private let earliestStart: Instant
    private let done: [String: PlannedStep]
    private let resume: ResumePoint?
    private var resumed = false
    private(set) var steps: [PlannedStep] = []
    /// Lo antes que puede empezar el paso siguiente.
    private(set) var cursor: Instant
    private var open: OpenWait?

    init(request: PlanRequest, start: Instant, resume: ResumePoint?) {
        home = request.home
        earliestStart = request.earliestStart
        self.resume = resume
        var done: [String: PlannedStep] = [:]
        for step in resume?.done ?? [] { done[step.id] = step }
        self.done = done
        cursor = start
        let windowStart = resume.map { Swift.min($0.at.secondsSinceEpoch, start.secondsSinceEpoch) } ?? start.secondsSinceEpoch
        let windowEnd = Swift.max(resume?.at.secondsSinceEpoch ?? start.secondsSinceEpoch, start.secondsSinceEpoch)
        spans = blockedSpans(
            request.gaps, extra: request.extraBlocked,
            from: Instant(secondsSinceEpoch: windowStart, utcOffsetSeconds: start.utcOffsetSeconds),
            to: Instant(secondsSinceEpoch: windowEnd, utcOffsetSeconds: start.utcOffsetSeconds).adding(minutes: 72 * 60),
            utcOffset: request.utcOffset)
    }

    // MARK: - Colocar pasos

    /// Un paso con manos de `make(start).minutes` minutos. `attended` son los minutos desde el
    /// inicio en los que hace falta estar (con `inclusiveEnd`, también el instante final, como al
    /// sacar el pan del horno). Cierra la espera abierta.
    @discardableResult
    mutating func hands(
        _ id: String, attended: Int, inclusiveEnd: Bool = false, notBefore: Instant? = nil,
        make: (Instant) throws -> PlannedStep
    ) throws -> PlannedStep {
        if let step = done[id] { return adoptDone(step, wait: nil) }
        _ = try enterResume(startsFermentation: false)
        let start = attend(earliest(notBefore: notBefore), minutes: attended, inclusiveEnd: inclusiveEnd)
        close(at: start)
        let step = try make(start)
        steps.append(step)
        cursor = start.adding(minutes: step.minutes)
        return step
    }

    /// Un paso que empieza con `PlannedStep.mixingMinutes` de manos y sigue con una espera de
    /// fermentación (un refresco, el fermento de víspera). `make` recibe la hora y devuelve el paso
    /// (ingredientes, agua) y su fermentación, que depende de la temperatura de ese momento.
    @discardableResult
    mutating func mixAndWait(
        _ id: String, notBefore: Instant? = nil,
        make: (Instant) throws -> (PlannedStep, Fermentation)
    ) throws -> PlannedStep {
        if let step = done[id] {
            let (_, fermentation) = try make(step.start)
            return adoptDone(step, wait: fermentation)
        }
        let fraction = try enterResume(startsFermentation: true)
        let start = attend(earliest(notBefore: notBefore), minutes: PlannedStep.mixingMinutes, inclusiveEnd: false)
        close(at: start)
        let (made, fermentation) = try make(start)
        var step = made
        let ideal = try fermentation.minutes(start: start, mixedAt: start, home: home, fraction: fraction, coldStart: fraction >= 1)
        step.start = start
        step.minutes = ideal
        step.idealMinutes = ideal
        step.meanCelsius = fermentation.meanCelsius(start: start, minutes: ideal, mixedAt: start, home: home)
        openWait(step, fermentation: fermentation, mixedAt: start)
        cursor = start.adding(minutes: PlannedStep.mixingMinutes)
        return step
    }

    /// Una espera que empieza en cuanto acaba lo anterior: de fermentación (con `fermentation`) o
    /// de `minutes` minutos fijos (reposo, enfriado).
    @discardableResult
    mutating func wait(
        _ id: String, action: StepAction, place: Place, fermentation: Fermentation?, minutes: Int = 0
    ) throws -> PlannedStep {
        if let step = done[id] { return adoptDone(step, wait: fermentation) }
        let fraction = try enterResume(startsFermentation: fermentation != nil)
        let start = earliest(notBefore: nil)
        close(at: start)
        var step = PlannedStep(id: id, action: action, kind: .wait, start: start, minutes: minutes, place: place)
        if let fermentation {
            let ideal = try fermentation.minutes(start: start, mixedAt: start, home: home, fraction: fraction, coldStart: fraction >= 1)
            step.minutes = ideal
            step.idealMinutes = ideal
            step.meanCelsius = fermentation.meanCelsius(start: start, minutes: ideal, mixedAt: start, home: home)
        }
        openWait(step, fermentation: fermentation, mixedAt: start)
        cursor = start
        return step
    }

    /// Un paso con manos dentro de la espera abierta (un pliegue): no la cierra.
    @discardableResult
    mutating func inside(_ id: String, minutes: Int, notBefore: Instant, make: (Instant) -> PlannedStep) throws -> PlannedStep {
        if let step = done[id] {
            steps.append(step)
            return step
        }
        _ = try enterResume(startsFermentation: false)
        let step = make(attend(later(notBefore, cursor), minutes: minutes, inclusiveEnd: false))
        steps.append(step)
        cursor = step.start.adding(minutes: step.minutes)
        return step
    }

    /// La espera abierta no acaba antes de `instant` (el bloque, tras el último pliegue).
    mutating func extendOpenWait(to instant: Instant) {
        guard var wait = open else { return }
        wait.end = later(wait.end, instant)
        open = wait
    }

    /// Un control de 0 min al final de la espera abierta.
    mutating func control(of controlledID: String, signals: [String]) throws {
        let id = "control-\(controlledID)"
        try hands(id, attended: 0) { start in
            PlannedStep(id: id, action: .control(controlledID), kind: .control, start: start, minutes: 0, signals: signals)
        }
    }

    /// Un paso que empieza justo en el cursor sin moverlo (los hornos de una tanda).
    @discardableResult
    mutating func atCursor(_ id: String, make: (Instant) -> PlannedStep) throws -> PlannedStep {
        if let step = done[id] {
            steps.append(step)
            return step
        }
        _ = try enterResume(startsFermentation: false)
        let step = make(cursor)
        steps.append(step)
        return step
    }

    /// El paso siguiente no empieza antes de `instant`.
    mutating func advance(to instant: Instant) {
        cursor = later(cursor, instant)
    }

    // MARK: - Por dentro

    private func earliest(notBefore: Instant?) -> Instant {
        var earliest = cursor
        if let open { earliest = later(earliest, open.end) }
        if let notBefore { earliest = later(earliest, notBefore) }
        return earliest
    }

    /// Lo antes, desde `instant`, en que se puede estar `minutes` minutos sin pisar un hueco ni
    /// empezar antes de `earliestStart`.
    private func attend(_ instant: Instant, minutes: Int, inclusiveEnd: Bool) -> Instant {
        var start = Swift.max(instant.secondsSinceEpoch, earliestStart.secondsSinceEpoch)
        for span in spans {
            let blockStart = span.start.secondsSinceEpoch
            let blockEnd = span.end.secondsSinceEpoch
            if blockEnd <= start { continue }
            let end = start + minutes * 60
            let overlaps = inclusiveEnd || minutes == 0 ? blockStart <= end : blockStart < end
            guard overlaps else { break }
            start = blockEnd
        }
        return Instant(secondsSinceEpoch: start, utcOffsetSeconds: instant.utcOffsetSeconds)
    }

    /// Cierra la espera abierta en `instant`: si no está hecha, se alarga hasta ahí.
    private mutating func close(at instant: Instant) {
        guard let wait = open else { return }
        open = nil
        guard !wait.isDone else { return }
        var step = steps[wait.index]
        step.minutes = instant - step.start
        if let fermentation = wait.fermentation {
            step.meanCelsius = fermentation.meanCelsius(start: step.start, minutes: step.minutes, mixedAt: wait.mixedAt, home: home)
        }
        steps[wait.index] = step
    }

    private mutating func openWait(_ step: PlannedStep, fermentation: Fermentation?, mixedAt: Instant) {
        steps.append(step)
        open = OpenWait(index: steps.count - 1, end: step.start.adding(minutes: step.minutes),
                        fermentation: fermentation, mixedAt: mixedAt, isDone: false)
    }

    /// Copia un paso hecho tal cual. Si es una espera (`wait` con su fermentación, o una espera
    /// sin ella), queda abierta para lo que queda.
    private mutating func adoptDone(_ step: PlannedStep, wait fermentation: Fermentation?) -> PlannedStep {
        open = nil
        steps.append(step)
        if step.kind == .wait || isMixAndWait(step.action) {
            open = OpenWait(index: steps.count - 1, end: step.start.adding(minutes: step.minutes),
                            fermentation: fermentation, mixedAt: step.start, isDone: true)
        }
        cursor = step.start.adding(minutes: step.attendedMinutes)
        return step
    }

    private func isMixAndWait(_ action: StepAction) -> Bool {
        switch action {
        case .refresh, .preferment: true
        default: false
        }
    }

    /// En el primer paso no hecho de una reanudación, el reloj salta a `at`. Si lo abierto es una
    /// espera de fermentación ya hecha, lo que queda de ella dura el modelo desde `at` ×
    /// `remainingFraction`. Devuelve la fracción para el propio paso si es una espera de
    /// fermentación (1 en cualquier otro caso).
    private mutating func enterResume(startsFermentation: Bool) throws -> Double {
        guard let resume, !resumed else { return 1 }
        resumed = true
        cursor = resume.at
        if startsFermentation {
            // Una espera nueva empieza en `at`: la hecha que estuviera abierta se da por acabada.
            open = nil
            return resume.remainingFraction
        }
        guard var wait = open else { return 1 }
        wait.end = resume.at
        if let fermentation = wait.fermentation {
            let remaining = try fermentation.minutes(start: resume.at, mixedAt: wait.mixedAt, home: home,
                                                     fraction: resume.remainingFraction, coldStart: false)
            wait.end = resume.at.adding(minutes: remaining)
        }
        open = wait
        return 1
    }

    private func later(_ a: Instant, _ b: Instant) -> Instant {
        a.secondsSinceEpoch >= b.secondsSinceEpoch ? a : b
    }
}
