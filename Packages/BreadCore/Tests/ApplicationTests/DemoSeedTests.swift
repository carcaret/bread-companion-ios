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

    @Test("en el historial, una horneada con la nota «Se aplanó al sacarla»")
    func historyWithNote() throws {
        let history = try data().history
        #expect(history.count == 1)
        #expect(history.first?.note == "Se aplanó al sacarla")
        let past = try #require(history.first)
        #expect(past.plan.ready < (try now()))
    }
}
