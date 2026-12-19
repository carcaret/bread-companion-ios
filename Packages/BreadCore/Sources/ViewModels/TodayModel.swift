import Application
import Domain
import Observation
import Presentation

/// «Hoy»: la horneada en curso con sus pasos. El usuario solo marca «Hecho», responde los controles
/// y, al final, termina; si una respuesta o un paso marcado tarde cambia el plan, enseña qué ha
/// cambiado. Y un botón: «Copiar plan para Claude».
@MainActor
@Observable
public final class TodayModel {
    /// Una fila de la lista: el día (cuando cambia), un hueco en que no se puede (entre dos pasos) o un paso.
    public enum Row: Equatable, Sendable {
        case day(String)
        case gap(String)
        case step(StepRow)
    }

    /// En qué punto está un paso (`StepState`, con los controles pendientes aparte).
    public enum State: Equatable, Sendable {
        /// Hecho; con la hora real («07:42») si lo marcó el usuario.
        case done(String?)
        /// Una espera o el horno, en marcha.
        case running
        /// El primer paso con manos o control que falta por hacer.
        case now
        case pending
        /// Un control que falta por hacer y aún no toca.
        case control
    }

    /// El botón de la fila: «Hecho» en un paso con manos, las tres respuestas en un control. Solo lo
    /// tiene el paso de «ahora»; las esperas y el horno, nunca. «Hecho», además, solo desde
    /// `markDoneLeadMinutes` antes de la hora del paso: un toque sin querer horas antes lo daría por
    /// hecho sin poder deshacerlo y quitaría su aviso.
    public enum Action: Equatable, Sendable {
        case markDone
        case answer
    }

    public struct StepRow: Equatable, Sendable, Identifiable {
        public let id: StepID
        /// La hora prevista, «07:30».
        public let time: String
        public let title: String
        /// Las cantidades y detalles del paso; en un control, las señales que mirar.
        public let lines: [String]
        public let why: String?
        /// El id de la entrada de la guía que lo explica.
        public let guideEntry: String?
        public let state: State
        public let action: Action?
        /// En el paso con manos de ahora que aún no toca (sin «Hecho»), a qué hora toca: «Toca a las 07:30».
        public let due: String?
        /// Una espera en el horno con luz que no ha acabado: lleva «Sin horno» (`BakeEngine.canGoWithoutOvenLight`).
        public let canGoWithoutOvenLight: Bool
        /// Una espera a temperatura ambiente que puede ir al horno con luz: lleva «Al horno con luz»
        /// (`BakeEngine.canGoToOvenLight`).
        public let canGoToOvenLight: Bool
        /// La fermentación final que puede ir a la nevera: lleva «A la nevera» (`BakeEngine.canGoToFridge`).
        public let canGoToFridge: Bool
    }

    /// Cuántos minutos antes de su hora sale «Hecho» en el paso con manos de ahora.
    public static let markDoneLeadMinutes = 30

    /// La cabecera: qué pan, cuánto, cuándo está listo y si va a tiempo.
    public struct Header: Equatable, Sendable {
        public let recipe: String
        public let pieces: String
        public let ready: String
        public let status: PlanText.Status
    }

    /// «Qué ha cambiado»: tras una respuesta o un paso tarde que rehace el plan.
    public struct ChangeSheet: Equatable, Sendable {
        public let summary: String
        public let rows: [ChangeText.Row]
    }

    /// Lo que ha cambiado la última respuesta o el último paso marcado; `nil` si nada (o tras «Vale»).
    public private(set) var changes: ChangeSheet?
    /// Lo que marcaba el termómetro del horno con la luz la última vez que se miró (`refreshOven`),
    /// con algo dentro; si no, `nil`.
    public private(set) var ovenCelsius: Double?

    private let app: AppModel
    private let clock: any Clock
    /// El portapapeles del iPhone; sin él (la demo, los tests de otras pantallas), copiar no hace nada.
    private let clipboard: (any Clipboard)?
    /// El termómetro del horno con la luz (Home Assistant); sin él, no se enseña.
    private let thermostat: OvenThermostat?

    public init(app: AppModel, clock: any Clock, clipboard: (any Clipboard)?, thermostat: OvenThermostat? = nil) {
        self.app = app
        self.clock = clock
        self.clipboard = clipboard
        self.thermostat = thermostat
    }

    /// La horneada en curso; `nil` si no hay (la pantalla ofrece empezar una).
    public var bake: Bake? { app.data.activeBake }

    public var header: Header? {
        guard let bake else { return nil }
        return Header(recipe: BakeText.title(bake.request), pieces: BakeText.amount(bake.request), ready: PlanText.readyLine(bake.plan),
                      status: PlanText.status(bake, now: clock.now()))
    }

    /// Los pasos del plan en orden, con un día delante cuando cambia el día local y un hueco entre
    /// dos pasos si un rato en que no se puede empieza entre ellos.
    public var rows: [Row] {
        guard let bake else { return [] }
        let now = clock.now()
        let steps = bake.plan.steps
        let gaps = blockedRows(bake)
        var rows: [Row] = []
        var day: LocalDate?
        for (index, step) in steps.enumerated() {
            if index > 0 {
                let previous = steps[index - 1].start
                for gap in gaps where gap.start >= previous && gap.start < step.start {
                    rows.append(.gap(gap.text))
                }
            }
            if step.start.localDate != day {
                day = step.start.localDate
                rows.append(.day(TimeText.dayHeader(step.start.localDate)))
            }
            rows.append(.step(row(step, in: bake, now: now)))
        }
        return rows
    }

    /// «Hecho» en un paso con manos. Si se marca tarde y el plan cambia, deja `changes`.
    public func markDone(_ stepID: StepID) async {
        guard let bake else { return }
        let (next, changes) = BakeEngine.markDone(bake, stepID: stepID, at: clock.now())
        await apply(next, changes: changes, to: bake)
    }

    /// La respuesta a un control. Si el plan cambia, deja `changes`.
    public func answer(_ stepID: StepID, _ answer: ControlAnswer) async {
        guard let bake else { return }
        let (next, changes) = BakeEngine.answer(bake, stepID: stepID, answer, at: clock.now())
        await apply(next, changes: changes, to: bake)
    }

    /// «Sin horno» en una espera en el horno con luz: solo esa («Este paso») o todo lo que queda
    /// («Todo el pan»). Si la masa está dentro, sale ahora. Si el plan cambia, deja `changes`.
    public func withoutOvenLight(_ stepID: StepID, wholeBake: Bool) async {
        guard let bake else { return }
        let (next, changes) = BakeEngine.withoutOvenLight(bake, stepID: stepID, wholeBake: wholeBake, at: clock.now())
        await apply(next, changes: changes, to: bake)
    }

    /// «Al horno con luz» en una espera a temperatura ambiente: desde ahora va al horno (si la masa
    /// ya está fuera esperando, entra ahora). Si el plan cambia, deja `changes`.
    public func toOvenLight(_ stepID: StepID) async {
        guard let bake else { return }
        let (next, changes) = BakeEngine.toOvenLight(bake, stepID: stepID, at: clock.now())
        await apply(next, changes: changes, to: bake)
    }

    /// «A la nevera» en la fermentación final: desde ahora va a la nevera. Si el plan cambia, deja `changes`.
    public func toFridge(_ stepID: StepID) async {
        guard let bake else { return }
        let (next, changes) = BakeEngine.toFridge(bake, stepID: stepID, at: clock.now())
        await apply(next, changes: changes, to: bake)
    }

    /// Mira el termómetro del horno con la luz si hay algo dentro; la pantalla lo pide cada minuto
    /// mientras se ve. Sin nada dentro, o sin respuesta, no hay lectura.
    public func refreshOven() async {
        guard let thermostat, BakeEngine.ovenLightTarget(bake) != nil, case .success(let celsius)? = await thermostat.temperature() else {
            ovenCelsius = nil
            return
        }
        ovenCelsius = celsius
    }

    /// «Vale» en «Qué ha cambiado».
    public func dismissChanges() {
        changes = nil
    }

    /// «Copiar plan para Claude».
    public func copyForClaude() {
        guard let bake else { return }
        clipboard?.copy(ClaudeText.plan(bake, now: clock.now()))
    }

    /// Se puede terminar a partir de la hora de listo o con todos los pasos con manos hechos.
    public var canFinish: Bool {
        guard let bake else { return false }
        return clock.now() >= bake.plan.ready
            || bake.plan.steps.allSatisfy { $0.kind != .hands || bake.done[$0.id] != nil }
    }

    /// «Terminar»: la horneada pasa al historial con la nota (sin nota si va vacía) y se aprende de
    /// ella (`BreadData.finishActiveBake`). Si aún no se puede terminar, no hace nada.
    public func finish(note: String?) async {
        guard canFinish else { return }
        let note = note.flatMap { $0.allSatisfy(\.isWhitespace) ? nil : $0 }
        changes = nil
        await app.update { $0.finishActiveBake(note: note) }
    }

    /// «Cancelar este pan»: quita la horneada en curso sin pasarla al historial ni aprender de ella
    /// (`BreadData.cancelActiveBake`), a cualquier hora. Sin horneada, el cambio no hace nada.
    public func cancel() async {
        changes = nil
        await app.update { $0.cancelActiveBake() }
    }

    // MARK: - Privado

    /// Guarda la horneada si ha cambiado y enseña los cambios del plan, si los hay.
    private func apply(_ next: Bake, changes: [PlanChange], to bake: Bake) async {
        guard next != bake else { return }
        await app.update { $0.replaceActive(next) }
        guard app.data.activeBake == next else { return }
        self.changes = changes.isEmpty ? nil : ChangeSheet(summary: ChangeText.summary(changes),
                                                            rows: ChangeText.rows(changes, plan: next.plan))
    }

    private func row(_ step: PlannedStep, in bake: Bake, now: Instant) -> StepRow {
        let state: State
        switch StepState.of(step, in: bake, now: now) {
        case .done(let time): state = .done(time.map(TimeText.hourMinute))
        case .running: state = .running
        case .current: state = .now
        case .pending: state = step.kind == .control ? .control : .pending
        }
        var action: Action?
        var due: String?
        if state == .now {
            if step.kind == .control {
                action = .answer
            } else if now >= step.start.adding(minutes: -Self.markDoneLeadMinutes) {
                action = .markDone
            } else {
                due = TodayText.dueAt(TimeText.hourMinute(step.start))
            }
        }
        return StepRow(id: step.id, time: TimeText.hourMinute(step.start), title: StepText.title(step, in: bake.plan),
                       lines: lines(step, in: bake),
                       why: StepText.why(step, in: bake.plan), guideEntry: StepText.guideEntry(step), state: state, action: action, due: due,
                       canGoWithoutOvenLight: BakeEngine.canGoWithoutOvenLight(bake, stepID: step.id, at: now),
                       canGoToOvenLight: BakeEngine.canGoToOvenLight(bake, stepID: step.id, at: now),
                       canGoToFridge: BakeEngine.canGoToFridge(bake, stepID: step.id, at: now))
    }

    /// Las líneas de un paso; en un control, las señales que mirar. Una espera en el horno con la luz
    /// lleva lo que marcó de media el termómetro, si se midió, o lo que marca ahora, si sigue dentro.
    private func lines(_ step: PlannedStep, in bake: Bake) -> [String] {
        if step.kind == .control { return step.signals }
        let inside = BakeEngine.ovenLightStays(bake).contains { $0.stepID == step.id && $0.until == nil }
        return StepText.lines(step, outOfOvenAt: bake.ovenLightOut[step.id], ovenLightCelsius: bake.ovenLightCelsius[step.id],
                              ovenLightNow: inside ? ovenCelsius : nil)
    }

    /// Un rato en que no se puede durante el plan, con su texto.
    private struct BlockedRow {
        let start: Instant
        let text: String
    }

    /// Los ratos bloqueados del plan (los huecos y los ratos sueltos de la petición), cada uno con
    /// el nombre del hueco de los ajustes del que sale; si no sale de ninguno, «No puedes».
    private func blockedRows(_ bake: Bake) -> [BlockedRow] {
        let request = bake.request
        guard let first = bake.plan.steps.first else { return [] }
        let from = first.start
        let to = bake.plan.ready
        let offsets = request.utcOffsets
        let spans = blockedSpans(request.gaps, extra: request.extraBlocked, from: from, to: to, utcOffset: offsets.seconds(on:))
        let named: [(spans: [Span], name: String)] = request.gaps.compactMap { gap in
            guard let name = app.data.settings.gaps.first(where: { $0.gap == gap })?.name else { return nil }
            return (blockedSpans([gap], extra: [], from: from, to: to, utcOffset: offsets.seconds(on:)), name)
        }
        return spans.map { span in
            let name = named.first { $0.spans.contains { $0.overlaps(span) } }?.name ?? GapText.unnamed
            return BlockedRow(start: span.start, text: GapText.span(span, name: name))
        }
    }
}
