/// El reloj de la simulación: coloca los pasos uno tras otro respetando los huecos, alarga la
/// espera anterior cuando un paso con manos tiene que esperar y, al reanudar, copia los pasos
/// hechos y salta a `ResumePoint.at`. Cada hora que coloca lleva la diferencia con UTC de su día
/// (`UTCOffsets.localize`).
struct Timeline {
    /// Cuánto tiempo desde el principio se miran los huecos.
    static let windowMinutes = 7 * 24 * 60

    /// La espera cuyo final marca el paso siguiente.
    private struct OpenWait {
        let index: Int
        /// Lo antes que puede acabar.
        var end: Instant
        var fermentation: Fermentation?
        let isDone: Bool
    }

    private let home: Home
    private let offsets: UTCOffsets
    private let spans: [Span]
    private let earliestStart: Instant
    private let done: [StepID: PlannedStep]
    private let resume: ResumePoint?
    private var resumed = false
    private(set) var steps: [PlannedStep] = []
    /// Lo antes que puede empezar el paso siguiente.
    private(set) var cursor: Instant
    private var open: OpenWait?
    /// Un control espera a saber cuándo empieza el paso siguiente: van a la misma hora.
    private var pendingControl: PlannedStep?

    /// `spans`: los tramos bloqueados, si ya están calculados (de antes del inicio hasta, como poco,
    /// `windowMinutes` después); si no, se calculan aquí.
    init(request: PlanRequest, start: Instant, resume: ResumePoint?, spans: [Span]? = nil) {
        home = request.home
        offsets = request.utcOffsets
        earliestStart = request.earliestStart
        self.resume = resume
        var done: [StepID: PlannedStep] = [:]
        for step in resume?.done ?? [] { done[step.id] = step }
        self.done = done
        cursor = request.utcOffsets.localize(start)
        let windowStart = Swift.min(resume?.at.secondsSinceEpoch ?? start.secondsSinceEpoch, start.secondsSinceEpoch)
        let windowEnd = Swift.max(resume?.at.secondsSinceEpoch ?? start.secondsSinceEpoch, start.secondsSinceEpoch)
        self.spans = spans ?? blockedSpans(
            request.gaps, extra: request.extraBlocked,
            from: Instant(secondsSinceEpoch: windowStart, utcOffsetSeconds: start.utcOffsetSeconds),
            to: Instant(secondsSinceEpoch: windowEnd, utcOffsetSeconds: start.utcOffsetSeconds).adding(minutes: Self.windowMinutes),
            utcOffset: request.utcOffsets.seconds(on:))
    }

    /// Lo antes que acaba la espera abierta (el pico de un refresco, p. ej.).
    var openWaitEnd: Instant? { open?.end }

    /// Dónde empezaría ahora una espera: al acabar lo anterior.
    var waitStart: Instant { earliest(notBefore: nil) }

    /// Un paso hecho, si lo está.
    func doneStep(_ id: StepID) -> PlannedStep? { done[id] }

    // MARK: - Colocar pasos

    /// Un paso con manos de `make(start).minutes` minutos. `attended` son los minutos desde el
    /// inicio en los que hace falta estar (con `inclusiveEnd`, también el instante final, como al
    /// sacar el pan del horno). Cierra la espera abierta, con su control si lo tiene.
    @discardableResult
    mutating func hands(
        _ id: StepID, attended: Int, inclusiveEnd: Bool = false, notBefore: Instant? = nil,
        make: (Instant) throws -> PlannedStep
    ) throws -> PlannedStep {
        if let step = done[id] { return adoptDone(step, wait: nil) }
        _ = try enterResume(startsFermentation: false)
        let start = attend(earliest(notBefore: notBefore), minutes: attended, inclusiveEnd: inclusiveEnd)
        settle(at: start)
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
        _ id: StepID, notBefore: Instant? = nil,
        make: (Instant) throws -> (PlannedStep, Fermentation)
    ) throws -> PlannedStep {
        if let step = done[id] {
            let (_, fermentation) = try make(step.start)
            return adoptDone(step, wait: fermentation)
        }
        let fraction = try enterResume(startsFermentation: true)
        let start = attend(earliest(notBefore: notBefore), minutes: PlannedStep.mixingMinutes, inclusiveEnd: false)
        settle(at: start)
        let (made, fermentation) = try make(start)
        var step = made
        let ideal = try fermentation.minutes(start: start, home: home, offsets: offsets, fraction: fraction,
                                             coldStart: fraction >= 1)
        step.start = start
        step.minutes = ideal
        step.idealMinutes = ideal
        step.meanCelsius = fermentation.meanCelsius(start: start, minutes: ideal, home: home, offsets: offsets)
        step.process = fermentation.process
        step.factor = fermentation.factor
        if fraction >= 1 {
            step.breakdown = fermentation.breakdown(minutes: ideal, start: start, coldStart: true, home: home, offsets: offsets)
        }
        openWait(step, fermentation: fermentation)
        cursor = start.adding(minutes: PlannedStep.mixingMinutes)
        return step
    }

    /// Una espera que empieza en cuanto acaba lo anterior: de fermentación (con `fermentation`) o de
    /// `minutes` minutos fijos (reposo, enfriado).
    @discardableResult
    mutating func wait(
        _ id: StepID, action: StepAction, place: Place, fermentation: Fermentation?, minutes: Int = 0
    ) throws -> PlannedStep {
        if let step = done[id] { return adoptDone(step, wait: fermentation) }
        let fraction = try enterResume(startsFermentation: fermentation != nil)
        var start = offsets.localize(earliest(notBefore: nil))
        // Un control pendiente se hace al acabar la espera que controla; esta empieza después.
        if pendingControl != nil { start = attend(start, minutes: 0, inclusiveEnd: true) }
        settle(at: start)
        var step = PlannedStep(id: id, action: action, kind: .wait, start: start, minutes: minutes, place: place)
        var fermentation = fermentation
        if let waiting = fermentation {
            let ideal = try waiting.minutes(start: start, home: home, offsets: offsets, fraction: fraction,
                                            coldStart: fraction >= 1)
            if let tail = waiting.ambientTailMinutes, waiting.ambientFrom == nil {
                fermentation = waiting.settled(start: start, minutes: ideal, tail: tail)
            }
            guard let fermentation else { throw PlanFailure.invalidOptions }
            step.minutes = ideal
            step.idealMinutes = ideal
            step.meanCelsius = fermentation.meanCelsius(start: start, minutes: ideal, home: home, offsets: offsets)
            step.process = fermentation.process
            step.factor = fermentation.factor
            if fraction >= 1 {
                step.breakdown = fermentation.breakdown(minutes: ideal, start: start, coldStart: true, home: home, offsets: offsets)
            }
        }
        openWait(step, fermentation: fermentation)
        cursor = start
        return step
    }

    /// Un paso con manos de `minutes` minutos dentro de la espera abierta, `lead` minutos antes de
    /// que acabe (sacar la masa del horno con la luz para precalentarlo): no la cierra, y la masa de
    /// esa espera pasa a estar a temperatura ambiente desde que empieza el paso.
    @discardableResult
    mutating func beforeOpenWaitEnds(_ id: StepID, lead: Int, minutes: Int, make: (Instant) -> PlannedStep) throws -> PlannedStep {
        if let step = done[id] {
            steps.append(step)
            return step
        }
        _ = try enterResume(startsFermentation: false)
        let target = open.map { $0.end.adding(minutes: -lead) } ?? cursor
        let step = make(attend(later(target, cursor), minutes: minutes, inclusiveEnd: false))
        steps.append(step)
        if var wait = open, var fermentation = wait.fermentation, !wait.isDone {
            fermentation.ambientFrom = step.start
            wait.fermentation = fermentation
            open = wait
        }
        cursor = step.start.adding(minutes: step.minutes)
        return step
    }

    /// Un paso con manos dentro de la espera abierta (un pliegue): no la cierra.
    @discardableResult
    mutating func inside(_ id: StepID, minutes: Int, notBefore: Instant, make: (Instant) -> PlannedStep) throws -> PlannedStep {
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

    /// Un control de 0 min al final de la espera abierta. Va a la hora del paso siguiente: si ese
    /// paso tiene que esperar a que acabe un hueco, el control también, y la espera se alarga.
    mutating func control(of controlledID: StepID, signals: [String]) throws {
        let id = StepID.control(of: controlledID)
        if let step = done[id] {
            adoptDone(step, wait: nil)
            return
        }
        _ = try enterResume(startsFermentation: false)
        settlePending()
        pendingControl = PlannedStep(id: id, action: .control(controlledID), kind: .control, start: cursor, minutes: 0, signals: signals)
    }

    /// Un paso que empieza a una hora dada, sin tocar el cursor ni la espera abierta (los hornos
    /// de una tanda, al acabar de meter las piezas).
    @discardableResult
    mutating func fixed(_ id: StepID, start: Instant, make: (Instant) -> PlannedStep) throws -> PlannedStep {
        if let step = done[id] {
            steps.append(step)
            return step
        }
        _ = try enterResume(startsFermentation: false)
        let step = make(offsets.localize(start))
        steps.append(step)
        return step
    }

    /// El paso siguiente no empieza antes de `instant`.
    mutating func advance(to instant: Instant) {
        cursor = later(cursor, instant)
    }

    /// Los pasos, con el último control colocado si quedaba pendiente.
    mutating func finish() -> [PlannedStep] {
        settlePending()
        return steps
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
        return offsets.localize(Instant(secondsSinceEpoch: start, utcOffsetSeconds: instant.utcOffsetSeconds))
    }

    /// El paso siguiente empieza en `instant`: el control pendiente va a esa hora y la espera
    /// abierta se cierra ahí.
    private mutating func settle(at instant: Instant) {
        close(at: instant)
        if var control = pendingControl {
            control.start = instant
            steps.append(control)
            pendingControl = nil
        }
    }

    /// Coloca el control pendiente lo antes posible (no hay paso con manos detrás).
    private mutating func settlePending() {
        guard pendingControl != nil else { return }
        let start = attend(earliest(notBefore: nil), minutes: 0, inclusiveEnd: true)
        settle(at: start)
        cursor = start
    }

    /// Cierra la espera abierta en `instant`: si no está hecha, se alarga hasta ahí.
    private mutating func close(at instant: Instant) {
        guard let wait = open else { return }
        open = nil
        guard !wait.isDone else { return }
        var step = steps[wait.index]
        step.minutes = instant - step.start
        if let fermentation = wait.fermentation {
            step.meanCelsius = fermentation.meanCelsius(start: step.start, minutes: step.minutes, home: home,
                                                        offsets: offsets)
        }
        steps[wait.index] = step
    }

    private mutating func openWait(_ step: PlannedStep, fermentation: Fermentation?) {
        steps.append(step)
        open = OpenWait(index: steps.count - 1, end: step.start.adding(minutes: step.minutes),
                        fermentation: fermentation, isDone: false)
    }

    /// Copia un paso hecho tal cual. Si es una espera, queda abierta para lo que queda.
    @discardableResult
    private mutating func adoptDone(_ step: PlannedStep, wait fermentation: Fermentation?) -> PlannedStep {
        settlePending()
        open = nil
        steps.append(step)
        if step.kind == .wait || isMixAndWait(step.action) {
            open = OpenWait(index: steps.count - 1, end: step.start.adding(minutes: step.minutes),
                            fermentation: fermentation, isDone: true)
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
    /// espera de fermentación ya hecha, acaba cuando diga el modelo con la espera entera desde su
    /// inicio (y su historia: si salió del horno, desde entonces fuera), no antes de `at`; con
    /// `remainingFraction`, lo que tarda desde `at` en hacer esa parte (sin arranque en frío, salvo lo
    /// que quede de él si la espera empezó hace menos: un refresco recién sacado de la nevera).
    /// Devuelve la fracción para el propio paso si es una espera de fermentación que empieza en `at`
    /// (1 en cualquier otro caso).
    private mutating func enterResume(startsFermentation: Bool) throws -> Double {
        guard let resume, !resumed else { return 1 }
        resumed = true
        cursor = offsets.localize(resume.at)
        if startsFermentation {
            // Una espera nueva empieza en `at`: la hecha que estuviera abierta se da por acabada.
            open = nil
            return resume.remainingFraction ?? 1
        }
        guard var wait = open else { return 1 }
        wait.end = resume.at
        if let fermentation = wait.fermentation {
            var step = steps[wait.index]
            if let fraction = resume.remainingFraction {
                // Lo que quede del arranque en frío va primero; lo que avanza empieza al acabar.
                var coldLeft = 0
                if let days = fermentation.coldStartDays, fermentation.fixedMinutes == nil {
                    coldLeft = Swift.max(0, FermentationModel.coldStartMinutes(days: days) - (resume.at - fermentation.initialAt))
                }
                let progressStart = resume.at.adding(minutes: coldLeft)
                let remaining = try fermentation.minutes(start: progressStart, home: home, offsets: offsets, fraction: fraction,
                                                         coldStart: false)
                wait.end = progressStart.adding(minutes: remaining)
            } else {
                let whole = try fermentation.minutes(start: step.start, home: home, offsets: offsets, fraction: 1, coldStart: true)
                wait.end = later(step.start.adding(minutes: whole), resume.at)
            }
            // Si la masa sale ahora del horno con la luz o cambia ahora de sitio, lo previsto para la
            // espera pasa a ser lo que ya lleva más lo que le falta donde va (es con lo que se compara
            // al responder su control, y con lo que se aprende), y su sitio, el nuevo.
            let moved = resume.placeFrom[step.id] == resume.at
            if resume.ovenLightOut[step.id] == resume.at || moved {
                step.idealMinutes = wait.end - step.start
                step.breakdown = step.breakdown?.adjusted(toTotal: wait.end - step.start)
                if moved { step.place = fermentation.place }
                steps[wait.index] = step
            }
        }
        open = wait
        return 1
    }

    private func later(_ a: Instant, _ b: Instant) -> Instant {
        a.secondsSinceEpoch >= b.secondsSinceEpoch ? a : b
    }
}
