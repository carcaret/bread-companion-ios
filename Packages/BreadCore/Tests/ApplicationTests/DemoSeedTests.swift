import Application
import Domain
import Presentation
import RecipeCatalog
import Testing

@Suite("Datos de la demo")
struct DemoSeedTests {
    private func instant(_ iso: String, _ hour: Int, _ minute: Int) throws -> Instant {
        let date = try #require(LocalDate(iso: iso))
        return try #require(Instant(date, hour: hour, minute: minute, utcOffsetSeconds: 7200))
    }

    /// El reloj de la demo: vie 2 oct 2026, 22:55 en Madrid.
    private func now() throws -> Instant {
        try instant("2026-10-02", 22, 55)
    }

    private func data() throws -> BreadData {
        DemoSeed.data(recipes: try RecipeCatalog.all(), now: try now(), utcOffsets: UTCOffsets(fixed: 7200))
    }

    @Test("dos masas madre: trigo de 15 g del 23 sep y centeno de 10 g del 29 sep")
    func starters() throws {
        let starters = try data().starters
        #expect(starters.map(\.kind) == [.wheatStarter, .ryeStarter])
        #expect(starters.map(\.grams) == [15, 10])
        #expect(starters.map(\.lastRefreshed.iso) == ["2026-09-23", "2026-09-29"])
    }

    @Test("la horneada en curso es el trigo con masa madre para mañana a las 16:00, en hora")
    func activeBakeOnTime() throws {
        let bake = try #require(try data().activeBake)
        #expect(bake.request.recipe.id == "wheat")
        #expect(bake.request.ferment == .wheatStarter)
        #expect(bake.request.anchor == .readyBy(try instant("2026-10-03", 16, 0)))
        #expect(PlanText.status(bake, now: try now()) == .onTime)
    }

    @Test("el primer refresco está hecho y el paso de ahora es su control")
    func currentStepIsStarterControl() throws {
        let bake = try #require(try data().activeBake)
        let now = try now()
        #expect(bake.done["refresh-1"] != nil)
        let current = bake.plan.steps.filter { StepState.of($0, in: bake, now: now) == .current }.map(\.id)
        #expect(current == ["control-refresh-1"])
    }

    // Los tests de interfaz de «Hoy» (UITests/TodayTests.swift) cuentan con esto.
    @Test("en la demo, «Todavía no» en el control de ahora cambia el plan")
    func notYetChangesThePlan() throws {
        let bake = try #require(try data().activeBake)
        let (_, changes) = BakeEngine.answer(bake, stepID: "control-refresh-1", .notYet, at: try now())
        #expect(!changes.isEmpty)
    }

    @Test("en la demo, «Sí» 20 min antes del control adelanta el plan: el paso de ahora es con manos, toca ya (sale «Hecho») y marcarlo no cambia el plan")
    func readyLeavesAHandsStep() throws {
        let bake = try #require(try data().activeBake)
        let now = try now()
        let (answered, readyChanges) = BakeEngine.answer(bake, stepID: "control-refresh-1", .ready, at: now)
        #expect(!readyChanges.isEmpty)
        let current = try #require(StepState.current(in: answered, now: now))
        #expect(current.kind == .hands)
        #expect(current.start == now)
        let (_, doneChanges) = BakeEngine.markDone(answered, stepID: current.id, at: now)
        #expect(doneChanges.isEmpty)
    }

    // El test de interfaz de «Sin horno» (UITests/TodayTests.swift) cuenta con esto.
    @Test("en la demo, el bloque va al horno con luz y «Sin horno» en él cambia el plan")
    func bulkInOvenLight() throws {
        let bake = try #require(try data().activeBake)
        let now = try now()
        #expect(try #require(bake.plan.steps.first { $0.id == "bulk" }).place == .ovenLight)
        #expect(BakeEngine.canGoWithoutOvenLight(bake, stepID: "bulk", at: now))
        let (after, changes) = BakeEngine.withoutOvenLight(bake, stepID: "bulk", wholeBake: false, at: now)
        #expect(!changes.isEmpty)
        #expect(!BakeEngine.canGoWithoutOvenLight(after, stepID: "bulk", at: now))
    }

    @Test("en la demo, la fermentación final puede ir a la nevera y se rehace el plan")
    func proofToFridge() throws {
        let bake = try #require(try data().activeBake)
        let now = try now()
        #expect(BakeEngine.canGoToFridge(bake, stepID: "proof", at: now))
        let (after, changes) = BakeEngine.toFridge(bake, stepID: "proof", at: now)
        #expect(!changes.isEmpty)
        #expect(try #require(after.plan.steps.first { $0.id == "proof" }).place == .fridge)
        #expect(!BakeEngine.canGoToFridge(after, stepID: "proof", at: now))
    }

    @Test("en el historial, una horneada con la nota «Se aplanó al sacarla»")
    func historyWithNote() throws {
        let history = try data().history
        #expect(history.count == 1)
        #expect(history.first?.note == "Se aplanó al sacarla")
        let past = try #require(history.first)
        #expect(past.plan.ready < (try now()))
    }
}
