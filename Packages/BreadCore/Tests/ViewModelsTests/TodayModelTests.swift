import Application
import BreadCoreTesting
@testable import Domain
import Presentation
import RecipeCatalog
import Testing
import ViewModels

@MainActor
@Suite("Hoy")
struct TodayModelTests {
    // El 2026-10-02 es viernes. Hora de verano (+2 h).
    private let offset = 7200

    private func at(_ iso: String, _ hour: Int, _ minute: Int = 0) throws -> Instant {
        let date = try #require(LocalDate(iso: iso))
        return try #require(Instant(date, hour: hour, minute: minute, utcOffsetSeconds: offset))
    }

    /// Los datos del 3 de octubre: masa madre de trigo de 15 g refrescada el 23 de septiembre, la
    /// casa a 24 °C de día y 20 °C de noche, una olla y el sueño de 23:30 a 7:30.
    private func october3() throws -> BreadData {
        var data = BreadData.initial
        data.starters = [StarterState(id: "trigo", kind: .wheatStarter, grams: 15, hydration: 1,
                                      lastRefreshed: try #require(LocalDate(iso: "2026-09-23")), factor: 1)]
        data.settings.home = Home(day: 24, night: 20, ovenLight: 27)
        data.settings.equipment = Equipment(pots: 1, molds: [])
        return data
    }

    /// La horneada del 3 de octubre: pan de trigo con masa madre en olla para el sábado a las 16:00,
    /// planificado el viernes a las 11:20.
    private func october3Bake(_ data: BreadData) throws -> Bake {
        let recipes = try RecipeCatalog.all()
        let wheat = try #require(recipes.first { $0.id == "wheat" })
        var draft = PlanDraft(recipe: wheat, data: data, now: try at("2026-10-02", 11, 20), utcOffsets: UTCOffsets(fixed: offset))
        draft.anchor = .readyBy(try at("2026-10-03", 16))
        draft.choose(vessel: .pot, in: wheat)
        let request = try #require(draft.request(recipes: recipes, data: data, offsets: UTCOffsets(fixed: offset)))
        guard case .plan(let plan) = Planner.plan(request) else { throw PlanFailure() }
        return Bake(id: "oct3", request: request, plan: plan)
    }

    private struct PlanFailure: Error {}

    private struct Fixture {
        let today: TodayModel
        let app: AppModel
        let store: InMemoryBreadDataStore
        let reminders: RecordingReminders
        let clipboard: RecordingClipboard
        let clock: FixedClock
    }

    /// «Hoy» sobre esos datos, con el reloj parado en `now`.
    private func fixture(_ data: BreadData, now: Instant) async throws -> Fixture {
        let store = InMemoryBreadDataStore(storage: .init(data))
        let clock = FixedClock(now: now, offsets: UTCOffsets(fixed: offset))
        let reminders = RecordingReminders()
        let clipboard = RecordingClipboard()
        let app = AppModel(store: store, clock: clock, reminders: reminders, recipes: try RecipeCatalog.all(), guide: [])
        await app.start()
        return Fixture(today: TodayModel(app: app, clock: clock, clipboard: clipboard), app: app, store: store, reminders: reminders,
                       clipboard: clipboard, clock: clock)
    }

    /// Los datos del 3 de octubre con su horneada en curso (lo hecho, con `progress`).
    private func started(_ progress: (Bake) throws -> Bake = { $0 }) throws -> (BreadData, Bake) {
        var data = try october3()
        let bake = try progress(try october3Bake(data))
        data.start(bake)
        return (data, bake)
    }

    private func step(_ bake: Bake, _ id: StepID) throws -> PlannedStep {
        try #require(bake.plan.steps.first { $0.id == id })
    }

    private func stepRows(_ rows: [TodayModel.Row]) -> [TodayModel.StepRow] {
        rows.compactMap { if case .step(let row) = $0 { row } else { nil } }
    }

    private func index(of id: StepID, in rows: [TodayModel.Row]) -> Int? {
        rows.firstIndex { if case .step(let row) = $0 { row.id == id } else { false } }
    }

    // MARK: - Filas

    @Test("3 oct: un día del sábado y el hueco «Dormir» entre el refresco de la noche y la mezcla")
    func october3Rows() async throws {
        let (data, bake) = try started()
        let f = try await fixture(data, now: try at("2026-10-02", 11, 20))
        let rows = f.today.rows
        let refresh = try #require(bake.plan.steps.last { if case .refresh = $0.action { true } else { false } })
        let refreshIndex = try #require(index(of: refresh.id, in: rows), "\(rows)")
        let mixIndex = try #require(index(of: "mix", in: rows), "\(rows)")
        let gapIndex = try #require(rows.firstIndex(of: .gap("Dormir · 23:30 → 07:30")), "\(rows)")
        let saturdayIndex = try #require(rows.firstIndex(of: .day("Sábado 3 oct")), "\(rows)")
        #expect(refreshIndex < gapIndex && gapIndex < mixIndex, "\(rows)")
        #expect(gapIndex < saturdayIndex && saturdayIndex < mixIndex, "\(rows)")
        #expect(rows.first == .day("Viernes 2 oct"))
        #expect(rows.filter { if case .gap = $0 { true } else { false } }.count == 1, "\(rows)")
    }

    @Test("una fila por paso del plan con su hora, título, líneas, porqué y guía; un control enseña sus señales")
    func stepRowContents() async throws {
        let (data, bake) = try started()
        let f = try await fixture(data, now: try at("2026-10-02", 11, 20))
        let rows = stepRows(f.today.rows)
        #expect(rows.map(\.id) == bake.plan.steps.map(\.id))
        for (row, step) in zip(rows, bake.plan.steps) {
            #expect(row.time == TimeText.hourMinute(step.start))
            #expect(row.title == StepText.title(step, in: bake.plan))
            #expect(row.why == StepText.why(step, in: bake.plan))
            #expect(row.guideEntry == StepText.guideEntry(step))
            #expect(row.lines == (step.kind == .control ? step.signals : StepText.lines(step)))
        }
        let control = try #require(rows.first { $0.id == "control-refresh-1" })
        #expect(control.title == "¿Está listo el primer refresco?")
        #expect(!control.lines.isEmpty)
    }

    @Test("estados: hecho con su hora, en curso, ahora (el primero sin hacer), pendiente y control; solo «ahora» tiene botón")
    func states() async throws {
        let (data, bake) = try started { bake in
            let refresh = try self.step(bake, "refresh-1")
            return BakeEngine.markDone(bake, stepID: refresh.id, at: refresh.start.adding(minutes: 5)).0
        }
        let refresh = try step(bake, "refresh-1")
        let f = try await fixture(data, now: refresh.start.adding(minutes: 30))
        let rows = stepRows(f.today.rows)
        let byID = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })

        #expect(byID["refresh-1"]?.state == .done(TimeText.hourMinute(refresh.start.adding(minutes: 5))))
        #expect(byID["refresh-1"]?.action == nil)
        #expect(byID["control-refresh-1"]?.state == .now)
        #expect(byID["control-refresh-1"]?.action == .answer)
        #expect(byID["refresh-2"]?.state == .pending)
        #expect(byID["refresh-2"]?.action == nil)
        #expect(byID["control-refresh-2"]?.state == .control)
        #expect(byID["bulk"]?.state == .pending)
        #expect(byID["bulk"]?.action == nil)
        #expect(byID["cool"]?.state == .pending)

        // Más tarde, con el control respondido: la espera del bloque en curso no tiene botón.
        let (data2, bake2) = try started { bake in
            var bake = bake
            for id: StepID in ["refresh-1", "refresh-2", "mix"] {
                let step = try self.step(bake, id)
                bake = BakeEngine.markDone(bake, stepID: id, at: step.start).0
            }
            for id: StepID in ["control-refresh-1", "control-refresh-2"] {
                bake = BakeEngine.answer(bake, stepID: id, .ready, at: try self.step(bake, id).start).0
            }
            return bake
        }
        let bulk = try step(bake2, "bulk")
        let later = try await fixture(data2, now: bulk.start.adding(minutes: 1))
        let laterRows = Dictionary(uniqueKeysWithValues: stepRows(later.today.rows).map { ($0.id, $0) })
        #expect(laterRows["bulk"]?.state == .running)
        #expect(laterRows["bulk"]?.action == nil)
        #expect(laterRows["mix"]?.state == .done(TimeText.hourMinute(try step(bake2, "mix").start)))
        #expect(laterRows["fold-1"]?.state == .now)
        #expect(laterRows["fold-1"]?.action == .markDone)
    }

    @Test("«Hecho» sale desde 30 min antes de la hora del paso; antes, la fila dice a qué hora toca")
    func markDoneFromThirtyMinutesBefore() async throws {
        let (data, bake) = try started { bake in
            var bake = bake
            for id: StepID in ["refresh-1", "refresh-2", "mix"] {
                bake = BakeEngine.markDone(bake, stepID: id, at: try self.step(bake, id).start).0
            }
            for id: StepID in ["control-refresh-1", "control-refresh-2"] {
                bake = BakeEngine.answer(bake, stepID: id, .ready, at: try self.step(bake, id).start).0
            }
            return bake
        }
        let fold = try step(bake, "fold-1")
        #expect(fold.kind == .hands)
        func row(minutesBefore: Int) async throws -> TodayModel.StepRow {
            let f = try await fixture(data, now: fold.start.adding(minutes: -minutesBefore))
            return try #require(stepRows(f.today.rows).first { $0.id == "fold-1" })
        }

        let soon = try await row(minutesBefore: 29)
        #expect(soon.state == .now)
        #expect(soon.action == .markDone)
        #expect(soon.due == nil)

        let exactly = try await row(minutesBefore: 30)
        #expect(exactly.action == .markDone)

        let early = try await row(minutesBefore: 31)
        #expect(early.state == .now)
        #expect(early.action == nil)
        #expect(early.due == TodayText.dueAt(TimeText.hourMinute(fold.start)))

        let late = try await row(minutesBefore: -60)
        #expect(late.action == .markDone)
        #expect(late.due == nil)
    }

    @Test("un control de ahora tiene sus respuestas aunque falte para su hora")
    func controlAnswersAnyTime() async throws {
        let (data, bake) = try started { bake in
            let refresh = try self.step(bake, "refresh-1")
            return BakeEngine.markDone(bake, stepID: refresh.id, at: refresh.start).0
        }
        let control = try step(bake, "control-refresh-1")
        let f = try await fixture(data, now: control.start.adding(minutes: -120))
        let row = try #require(stepRows(f.today.rows).first { $0.id == control.id })
        #expect(row.action == .answer)
        #expect(row.due == nil)
    }

    @Test("la cabecera: receta, piezas, hora de listo y si va a tiempo")
    func header() async throws {
        let (data, bake) = try started()
        let f = try await fixture(data, now: try at("2026-10-02", 11, 20))
        let header = try #require(f.today.header)
        #expect(header.recipe == "Pan de trigo con masa madre de trigo")
        #expect(header.pieces == "2 × 960 g · olla")
        #expect(header.ready == PlanText.readyLine(bake.plan))
        #expect(header.status == .onTime)
    }

    @Test("sin horneada en curso no hay cabecera ni filas")
    func noBake() async throws {
        let f = try await fixture(try october3(), now: try at("2026-10-02", 11, 20))
        #expect(f.today.header == nil)
        #expect(f.today.rows.isEmpty)
        #expect(f.today.canFinish == false)
    }

    // MARK: - Marcar y responder (Review Focus 2)

    @Test("tras «Todavía no», los avisos son los del plan nuevo y ninguno queda con la hora vieja")
    func notYetReschedules() async throws {
        let (data, bake) = try started { bake in
            let refresh = try self.step(bake, "refresh-1")
            return BakeEngine.markDone(bake, stepID: refresh.id, at: refresh.start).0
        }
        let control = try step(bake, "control-refresh-1")
        let now = control.start.adding(minutes: 5)
        let f = try await fixture(data, now: now)

        await f.today.answer(control.id, .notYet)

        let after = try #require(f.app.data.activeBake)
        let moved = after.plan.steps.filter { step in bake.plan.steps.contains { $0.id == step.id && $0.start != step.start } }
        try #require(!moved.isEmpty)
        let last = try #require(f.reminders.replacements.last)
        #expect(last == ReminderPlanner.reminders(for: after, now: now))
        for reminder in last {
            let id = try #require(StepID(rawValue: String(reminder.id.dropFirst("pan-\(after.id)-".count))))
            #expect(reminder.at == (try step(after, id)).start)
        }
        for step in moved {
            let old = try self.step(bake, step.id)
            #expect(!last.contains { $0.id == "pan-\(after.id)-\(step.id)" && $0.at == old.start })
        }
        #expect(await f.store.storage.data?.activeBake == after)
    }

    @Test("tras marcar un paso tarde, los avisos son los del plan nuevo y ninguno queda con la hora vieja")
    func lateMarkReschedules() async throws {
        let (data, bake) = try started()
        let refresh = try step(bake, "refresh-1")
        let now = refresh.start.adding(minutes: 60)
        let f = try await fixture(data, now: now)

        await f.today.markDone(refresh.id)

        let after = try #require(f.app.data.activeBake)
        #expect(after.done[refresh.id] == now)
        let moved = after.plan.steps.filter { step in bake.plan.steps.contains { $0.id == step.id && $0.start != step.start } }
        try #require(!moved.isEmpty)
        let last = try #require(f.reminders.replacements.last)
        #expect(last == ReminderPlanner.reminders(for: after, now: now))
        for step in moved {
            let old = try self.step(bake, step.id)
            #expect(!last.contains { $0.id == "pan-\(after.id)-\(step.id)" && $0.at == old.start })
        }
        #expect(f.today.changes != nil)
    }

    @Test("una respuesta que cambia el plan deja «Qué ha cambiado» con las filas de ChangeText; «Vale» lo quita")
    func changesSheet() async throws {
        let (data, bake) = try started { bake in
            let refresh = try self.step(bake, "refresh-1")
            return BakeEngine.markDone(bake, stepID: refresh.id, at: refresh.start).0
        }
        let control = try step(bake, "control-refresh-1")
        let now = control.start.adding(minutes: 5)
        let (expectedBake, expectedChanges) = BakeEngine.answer(bake, stepID: control.id, .notYet, at: now)
        try #require(!expectedChanges.isEmpty)
        let f = try await fixture(data, now: now)

        await f.today.answer(control.id, .notYet)

        let sheet = try #require(f.today.changes)
        #expect(sheet.summary == "He cambiado el plan")
        #expect(sheet.rows == ChangeText.rows(expectedChanges, plan: expectedBake.plan))
        f.today.dismissChanges()
        #expect(f.today.changes == nil)
    }

    @Test("marcar a tiempo no enseña cambios")
    func onTimeMarkHasNoChanges() async throws {
        let (data, bake) = try started()
        let refresh = try step(bake, "refresh-1")
        let f = try await fixture(data, now: refresh.start)
        await f.today.markDone(refresh.id)
        #expect(f.app.data.activeBake?.done[refresh.id] == refresh.start)
        #expect(f.today.changes == nil)
    }

    // MARK: - Arrancar con una horneada a medias (Review Focus 3)

    @Test("al arrancar con una horneada a medias del día anterior, reprograma los avisos y «ahora» es el primer paso sin hacer")
    func resumeNextDay() async throws {
        let (data, bake) = try started { bake in
            var bake = bake
            let refresh1 = try self.step(bake, "refresh-1")
            bake = BakeEngine.markDone(bake, stepID: refresh1.id, at: refresh1.start).0
            let control = try self.step(bake, "control-refresh-1")
            bake = BakeEngine.answer(bake, stepID: control.id, .ready, at: control.start).0
            let refresh2 = try self.step(bake, "refresh-2")
            return BakeEngine.markDone(bake, stepID: refresh2.id, at: refresh2.start).0
        }
        let now = try at("2026-10-03", 8)
        let f = try await fixture(data, now: now)

        #expect(f.reminders.replacements == [ReminderPlanner.reminders(for: bake, now: now)])
        let rows = stepRows(f.today.rows)
        let first = try #require(bake.plan.steps.first { ($0.kind == .hands || $0.kind == .control) && bake.done[$0.id] == nil })
        #expect(rows.filter { $0.state == .now }.map(\.id) == [first.id])
        #expect(rows.first { $0.id == "refresh-2" }?.state == .done(TimeText.hourMinute(try step(bake, "refresh-2").start)))
    }

    // MARK: - Copiar y terminar

    @Test("«Copiar plan para Claude» pone en el portapapeles el texto de ClaudeText")
    func copyForClaude() async throws {
        let (data, bake) = try started()
        let now = try at("2026-10-02", 12)
        let f = try await fixture(data, now: now)
        f.today.copyForClaude()
        #expect(f.clipboard.copied == [ClaudeText.plan(bake, now: now)])
    }

    @Test("no se puede terminar antes de la hora de listo con pasos con manos sin hacer; sí después, o con todos hechos")
    func canFinish() async throws {
        let (data, bake) = try started()
        let early = try await fixture(data, now: try at("2026-10-02", 12))
        #expect(early.today.canFinish == false)
        await early.today.finish(note: "no")
        #expect(early.app.data.activeBake == bake)

        let late = try await fixture(data, now: bake.plan.ready)
        #expect(late.today.canFinish)

        let (allDone, _) = try started { bake in
            var bake = bake
            for step in bake.plan.steps where step.kind == .hands {
                bake = BakeEngine.markDone(bake, stepID: step.id, at: try self.step(bake, step.id).start).0
            }
            return bake
        }
        let done = try await fixture(allDone, now: try at("2026-10-02", 12))
        #expect(done.today.canFinish)
    }

    @Test("terminar lleva la horneada al historial con su nota y deja la masa madre con 10 g y la fecha del último refresco")
    func finish() async throws {
        let (data, bake) = try started { bake in
            var bake = bake
            for id: StepID in ["refresh-1", "refresh-2"] {
                bake = BakeEngine.markDone(bake, stepID: id, at: try self.step(bake, id).start).0
            }
            return bake
        }
        let lastRefresh = try step(bake, "refresh-2").start
        let f = try await fixture(data, now: bake.plan.ready)

        await f.today.finish(note: "Muy bueno")

        #expect(f.app.data.activeBake == nil)
        #expect(f.app.data.history.first?.id == bake.id)
        #expect(f.app.data.history.first?.note == "Muy bueno")
        let starter = try #require(f.app.data.starters.first { $0.id == "trigo" })
        #expect(starter.grams == 20)
        #expect(starter.lastRefreshed == lastRefresh.localDate)
        #expect(await f.store.storage.data?.history.first?.id == bake.id)
        #expect(f.reminders.replacements.last == [])
    }

    @Test("cancelar quita el pan en marcha a cualquier hora, sin historial ni aprendizaje y sin tocar la masa madre; se guarda y se quitan los avisos")
    func cancel() async throws {
        let (data, bake) = try started { bake in
            BakeEngine.markDone(bake, stepID: "refresh-1", at: try self.step(bake, "refresh-1").start).0
        }
        // Mucho antes de la hora de listo: «Terminar» aún no se puede, cancelar sí.
        let f = try await fixture(data, now: try step(bake, "refresh-1").start.adding(minutes: 30))
        try #require(!f.today.canFinish)
        try #require(f.reminders.replacements.last?.isEmpty == false)

        await f.today.cancel()

        #expect(f.today.bake == nil)
        #expect(f.app.data.history == data.history)
        #expect(f.app.data.starters == data.starters)
        #expect(f.app.data.yeastFactor == data.yeastFactor)
        #expect(await f.store.storage.data?.activeBake == nil)
        #expect(f.reminders.replacements.last == [])
    }

    @Test("terminar con la nota vacía no guarda nota")
    func finishWithEmptyNote() async throws {
        let (data, bake) = try started()
        let f = try await fixture(data, now: bake.plan.ready)
        await f.today.finish(note: "  ")
        #expect(f.app.data.history.first?.id == bake.id)
        #expect(f.app.data.history.first?.note == nil)
    }

    // MARK: - Sin horno

    /// El 3 de octubre en una casa fría (19 °C de día, 17 °C de noche) con el bloque y la fermentación
    /// final en el horno con luz, seguido al pie de la letra hasta la mezcla.
    private func coldHouseUpToMix() throws -> (BreadData, Bake) {
        var data = try october3()
        data.settings.home = Home(day: 19, night: 17, ovenLight: 27)
        let recipes = try RecipeCatalog.all()
        let wheat = try #require(recipes.first { $0.id == "wheat" })
        let start = try at("2026-10-02", 11, 30)
        var draft = PlanDraft(recipe: wheat, data: data, now: start, utcOffsets: UTCOffsets(fixed: offset))
        draft.anchor = .readyBy(try at("2026-10-03", 16))
        draft.earliestStart = start
        draft.choose(vessel: .pot, in: wheat)
        let request = try #require(draft.request(recipes: recipes, data: data, offsets: UTCOffsets(fixed: offset)))
        let options = PlanOptions(fermentRatio: 0.2, lastRefreshInoculum: 0.2, bulkPlace: .ovenLight, proofPlace: .ovenLight,
                                  yeastBoost: false, firstRefreshInoculum: 0.2)
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        var bake = Bake(id: "frio", request: request, plan: plan)
        for id in plan.steps.map(\.id) {
            let step = try step(bake, id)
            switch step.kind {
            case .hands: bake = BakeEngine.markDone(bake, stepID: id, at: step.start.adding(minutes: step.attendedMinutes)).0
            case .control: bake = BakeEngine.answer(bake, stepID: id, .ready, at: step.start).0
            case .wait, .oven: break
            }
            if id == .mix { break }
        }
        data.start(bake)
        return (data, bake)
    }

    @Test("«Sin horno» sale en las esperas en el horno con luz que no han acabado; con la masa dentro, sale y lo dice")
    func withoutOvenLight() async throws {
        let (data, bake) = try coldHouseUpToMix()
        let now = try step(bake, "bulk").start.adding(minutes: 60)
        let f = try await fixture(data, now: now)
        let rows = stepRows(f.today.rows)
        #expect(rows.filter(\.canGoWithoutOvenLight).map(\.id) == ["bulk", "proof"])

        await f.today.withoutOvenLight("bulk", wholeBake: false)
        let after = try #require(f.app.data.activeBake)
        #expect(after.ovenLightOut == ["bulk": now])
        #expect(f.today.changes != nil)
        let bulkRow = try #require(stepRows(f.today.rows).first { $0.id == "bulk" })
        #expect(!bulkRow.canGoWithoutOvenLight)
        #expect(bulkRow.lines.contains("Horno con luz hasta las \(TimeText.hourMinute(now))"))
    }
}
