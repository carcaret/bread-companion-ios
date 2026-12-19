import Application
import BreadCoreTesting
import Domain
import Testing

private func day(_ iso: String) -> LocalDate { LocalDate(iso: iso)! }

@Suite("Datos de la app")
struct BreadDataTests {
    @Test("los valores iniciales son los de la spec")
    func initialValues() {
        let data = BreadData.initial
        #expect(data.starters.isEmpty)
        #expect(data.yeastFactor == 1)
        #expect(data.activeBake == nil)
        #expect(data.history.isEmpty)
        #expect(data.settings.gaps.count == 1)
        #expect(data.settings.gaps[0].name == "Dormir")
        #expect(data.settings.gaps[0].gap == Gap(weekdays: [1, 2, 3, 4, 5, 6, 7], start: TimeOfDay(hour: 23, minute: 30), end: TimeOfDay(hour: 7, minute: 30)))
        #expect(data.settings.home == Home(day: 21, night: 19, ovenLight: 27))
        #expect(data.settings.equipment == Equipment(pots: 1, molds: [20, 20]))
    }

    @Test("vacía es sin masas madre, sin horneada en curso y sin historial, con los ajustes que sean")
    func isEmpty() throws {
        #expect(BreadData.initial.isEmpty)
        var settings = BreadData.initial
        settings.settings.equipment = Equipment(pots: 3, molds: [])
        settings.yeastFactor = 1.2
        #expect(settings.isEmpty)
        let sample = BreadDataStoreContract.sample
        var starters = BreadData.initial
        starters.starters = sample.starters
        #expect(!starters.isEmpty)
        var active = BreadData.initial
        active.activeBake = sample.activeBake
        #expect(!active.isEmpty)
        var history = BreadData.initial
        history.history = sample.history
        #expect(!history.isEmpty)
    }

    @Test("al terminar una horneada, aprende, guarda la nota y la pasa al historial")
    func finishLearnsAndArchives() throws {
        var data = BreadDataStoreContract.sample
        let active = try #require(data.activeBake)
        let older = data.history
        let learned = SpeedLearning.learn(from: active)

        data.finishActiveBake(note: "Muy buena")

        #expect(data.activeBake == nil)
        #expect(data.history.count == older.count + 1)
        #expect(data.history[0].id == active.id)
        #expect(data.history[0].note == "Muy buena")
        #expect(Array(data.history.dropFirst()) == older)
        // No aprendió nada de la levadura (sin controles): el factor de los datos se queda.
        #expect(data.yeastFactor == BreadDataStoreContract.sample.yeastFactor)
        for starter in learned.starters { #expect(data.starters.contains(starter)) }
    }

    @Test("al terminar, la masa madre refrescada queda con la reserva y la fecha del último refresco")
    func finishUpdatesRefreshedStarter() throws {
        var data = BreadDataStoreContract.sample
        var bake = try #require(data.activeBake)
        let refreshes = bake.plan.steps.filter { $0.id.refreshNumber != nil }
        try #require(!refreshes.isEmpty)
        for step in refreshes { bake = BakeEngine.markDone(bake, stepID: step.id, at: step.start).0 }
        data.replaceActive(bake)
        let jar = try #require(bake.request.starters.first { $0.kind == bake.request.ferment })

        data.finishActiveBake(note: nil)

        // Lo que se guardó del último refresco (20 g) y su fecha; lo que quedaba del tarro viejo, fuera.
        let after = try #require(data.starters.first { $0.id == jar.id })
        #expect(after.grams == 20)
        #expect(after.lastRefreshed == refreshes.map(\.start).max { $0.secondsSinceEpoch < $1.secondsSinceEpoch }?.localDate)
        #expect(after.lastRefreshed != jar.lastRefreshed)
    }

    @Test("al terminar una horneada que no aprendió nada de la levadura, el factor de la levadura de los datos se queda")
    func finishKeepsYeastFactorWhenNothingLearned() throws {
        var data = BreadDataStoreContract.sample
        let bake = try #require(data.activeBake)
        try #require(bake.controls.isEmpty)
        try #require(bake.request.yeastFactor != data.yeastFactor)
        try #require(SpeedLearning.learn(from: bake).yeastFactor == bake.request.yeastFactor)
        let before = data.yeastFactor

        data.finishActiveBake(note: nil)

        #expect(data.yeastFactor == before)
    }

    @Test("al terminar, una masa madre que la horneada no tocó se queda como está en los datos (aunque se cambiara durante la horneada)")
    func finishKeepsUntouchedStarters() throws {
        var data = BreadDataStoreContract.sample
        let sample = try #require(data.activeBake)
        // La misma horneada sin nada hecho: no ha refrescado ni respondido ningún control.
        let bake = Bake(id: sample.id, request: sample.request, plan: sample.plan)
        data.replaceActive(bake)
        let jar = try #require(bake.request.jar)
        let index = try #require(data.starters.firstIndex { $0.id == jar.id })
        data.starters[index].grams = 77

        data.finishActiveBake(note: nil)

        #expect(data.starters[index].grams == 77)
    }

    @Test("al terminar una horneada que aprendió de la levadura, guarda el factor aprendido y no toca ningún tarro")
    func finishStoresLearnedYeastFactor() throws {
        var data = BreadDataStoreContract.sample
        let starters = data.starters
        let past = try #require(data.history.first)
        var bake = Bake(id: "levadura", request: past.request, plan: past.plan)
        let control = try #require(bake.plan.steps.first { $0.kind == .control })
        bake = BakeEngine.answer(bake, stepID: control.id, .notYet, at: control.start).0
        let learned = SpeedLearning.learn(from: bake).yeastFactor
        try #require(learned != bake.request.yeastFactor)
        data.replaceActive(bake)

        data.finishActiveBake(note: nil)

        #expect(data.yeastFactor == learned)
        #expect(data.starters == starters)
    }

    @Test("terminar sin horneada activa no cambia nada")
    func finishWithoutActive() {
        var data = BreadData.initial
        data.finishActiveBake(note: "nada")
        #expect(data == .initial)
    }

    @Test("cancelar quita la horneada activa sin pasarla al historial ni aprender: masas madre, levadura, ajustes e historial no cambian")
    func cancelDropsActiveBake() throws {
        let before = BreadDataStoreContract.sample
        try #require(before.activeBake != nil)
        var data = before

        data.cancelActiveBake()

        #expect(data.activeBake == nil)
        #expect(data.history == before.history)
        #expect(data.starters == before.starters)
        #expect(data.yeastFactor == before.yeastFactor)
        #expect(data.settings == before.settings)
    }

    @Test("cancelar sin horneada activa no cambia nada")
    func cancelWithoutActive() {
        var data = BreadData.initial
        data.cancelActiveBake()
        #expect(data == .initial)
    }

    @Test("empezar y sustituir la horneada activa")
    func startAndReplace() throws {
        let sample = BreadDataStoreContract.sample
        let bake = try #require(sample.activeBake)
        var data = BreadData.initial
        data.start(bake)
        #expect(data.activeBake == bake)
        var other = bake
        other.note = "otra"
        data.replaceActive(other)
        #expect(data.activeBake == other)
    }

    @Test("no se puede borrar la masa madre de la horneada activa")
    func cannotRemoveActiveStarter() throws {
        var data = BreadDataStoreContract.sample
        let used = try #require(data.activeBake?.request.starters.first { $0.kind == data.activeBake?.request.ferment }?.id)
        let blocked = data.removeStarter(id: used)
        #expect(blocked == false)
        #expect(data.starters.contains { $0.id == used })
        let other = try #require(data.starters.first { $0.id != used }?.id)
        let removed = data.removeStarter(id: other)
        #expect(removed)
        #expect(!data.starters.contains { $0.id == other })
        let missing = data.removeStarter(id: "no-existe")
        #expect(missing == false)
    }

    @Test("sin horneada activa se puede borrar cualquier masa madre")
    func removeWithoutActive() {
        var data = BreadData.initial
        let id = data.addStarter(kind: .wheatStarter, grams: 50, lastRefreshed: day("2026-10-01"))
        let removed = data.removeStarter(id: id)
        #expect(removed)
        #expect(data.starters.isEmpty)
    }

    @Test("los ids de masa madre no se repiten: trigo, trigo-2")
    func uniqueStarterIDs() {
        var data = BreadData.initial
        let first = data.addStarter(kind: .wheatStarter, grams: 50, lastRefreshed: day("2026-10-01"))
        let second = data.addStarter(kind: .wheatStarter, grams: 40, lastRefreshed: day("2026-10-02"))
        let rye = data.addStarter(kind: .ryeStarter, grams: 30, lastRefreshed: day("2026-10-02"))
        #expect([first, second, rye] == ["trigo", "trigo-2", "centeno"])
        let removed = data.removeStarter(id: first)
        #expect(removed)
        let third = data.addStarter(kind: .wheatStarter, grams: 20, lastRefreshed: day("2026-10-03"))
        #expect(third == "trigo")
        #expect(data.starters.map(\.id) == ["trigo-2", "centeno", "trigo"])
    }
}
