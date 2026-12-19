import Application
import BreadCoreTesting
import Domain
import Presentation
import RecipeCatalog
import Testing
import ViewModels

@MainActor
@Suite("Nuevo plan")
struct NewPlanModelTests {
    // El 2026-10-02 es viernes. Hora de verano (+2 h).
    private let offset = 7200

    private func at(_ iso: String, _ hour: Int, _ minute: Int = 0) throws -> Instant {
        let date = try #require(LocalDate(iso: iso))
        return try #require(Instant(date, hour: hour, minute: minute, utcOffsetSeconds: offset))
    }

    /// Los datos del 3 de octubre: masa madre de trigo de 15 g refrescada el 23 de septiembre, la
    /// casa a 24 °C de día y 20 °C de noche, el horno con luz a 27 °C, una olla y el sueño de 23:30
    /// a 7:30.
    private func october3(starters: Bool = true) throws -> BreadData {
        let refreshed = try #require(LocalDate(iso: "2026-09-23"))
        var data = BreadData.initial
        data.starters = starters
            ? [StarterState(id: "trigo", kind: .wheatStarter, grams: 15, hydration: 1,
                            lastRefreshed: refreshed, factor: 1)]
            : []
        data.settings.home = Home(day: 24, night: 20, ovenLight: 27)
        data.settings.equipment = Equipment(pots: 1, molds: [])
        return data
    }

    /// El reloj del viernes 2 de octubre a las 11:20: se puede empezar a las 11:30 y, por defecto,
    /// el pan es para el sábado a las 14:00.
    private func clock() throws -> FixedClock {
        FixedClock(now: try at("2026-10-02", 11, 20), offsets: UTCOffsets(fixed: offset))
    }

    private func model(_ data: BreadData, store: InMemoryBreadDataStore = InMemoryBreadDataStore()) async throws -> (NewPlanModel, AppModel) {
        let clock = try clock()
        try await store.save(data)
        let app = AppModel(store: store, clock: clock, reminders: nil, recipes: try RecipeCatalog.all(), guide: [])
        await app.start()
        return (NewPlanModel(app: app, clock: clock), app)
    }

    @Test("empieza en el pan, con el borrador por defecto de la primera receta")
    func initialState() async throws {
        let data = try october3()
        let (model, _) = try await model(data)
        #expect(model.stage == .bread)
        #expect(model.recipes.map(\.id) == ["wheat", "rye"])
        #expect(model.draft == PlanDraft(recipe: model.recipes[0], data: data, now: try at("2026-10-02", 11, 20), utcOffsets: UTCOffsets(fixed: offset)))
        #expect(model.ferments == [.wheatStarter, .yeastPreferment, .freshYeast])
        #expect(model.result == nil)
    }

    @Test("elegir otra receta cambia los fermentos que se ofrecen y el borrador")
    func chooseRecipe() async throws {
        let (model, _) = try await model(try october3())
        model.choose(recipeID: "rye")
        #expect(model.draft.recipeID == "rye")
        #expect(model.draft.ferment == .ryeStarter)
        #expect(model.ferments == [.ryeStarter])
    }

    @Test("«Cómo lo horneas»: los recipientes de la receta, cuántos caben a la vez y el peso que admite cada uno")
    func vessels() async throws {
        let (model, _) = try await model(try october3())
        #expect(model.vessels == [.loose, .mold(cm: 20), .pot])
        #expect(model.draft.vessel == .loose)
        #expect(model.capacity(for: .loose) == 2)
        #expect(model.capacity(for: .mold(cm: 20)) == 0)
        #expect(model.capacity(for: .pot) == 1)
        #expect(model.maxPieceWeight == 1000)

        model.choose(vessel: .mold(cm: 20))
        #expect(model.draft.vessel == .mold(cm: 20))
        #expect(model.draft.pieceWeight == 700)
        #expect(model.maxPieceWeight == 700)
        model.choose(vessel: .pot)
        #expect(model.maxPieceWeight == 2000)
        #expect(model.draft.pieceWeight == 700)

        model.choose(recipeID: "rye")
        #expect(model.vessels == [.mold(cm: 20)])
        #expect(model.draft.vessel == .mold(cm: 20))
    }

    @Test("el recipiente elegido va en la horneada")
    func vesselInBake() async throws {
        let (model, app) = try await model(try october3())
        model.choose(vessel: .pot)
        model.draft.anchor = .readyBy(try at("2026-10-03", 16))
        #expect(await model.begin())
        #expect(app.data.activeBake?.request.vessel == .pot)
    }

    @Test("siguiente y atrás recorren los tres pasos; de «cuándo» a «plan» calcula el plan")
    func stages() async throws {
        let (model, _) = try await model(try october3())
        model.back()
        #expect(model.stage == .bread)
        model.next()
        #expect(model.stage == .ferment)
        model.next()
        #expect(model.stage == .when)
        #expect(model.result == nil)
        model.next()
        #expect(model.stage == .plan)
        #expect(model.result != nil)
        model.next()
        #expect(model.stage == .plan)
        model.back()
        #expect(model.stage == .when)
        model.back()
        model.back()
        #expect(model.stage == .bread)
    }

    // MARK: - Masa madre que falta (Review Focus 5)

    @Test("masa madre sin tener ninguna de ese tipo: dice cuál falta y dónde añadirla")
    func missingStarter() async throws {
        let (model, _) = try await model(try october3(starters: false))
        #expect(model.draft.ferment == .wheatStarter)
        #expect(model.missingStarter == "No tienes masa madre de trigo. Añádela en Masas madre.")
        model.draft.ferment = .freshYeast
        #expect(model.missingStarter == nil)
        model.choose(recipeID: "rye")
        #expect(model.missingStarter == "No tienes masa madre de centeno. Añádela en Masas madre.")
    }

    @Test("con la masa madre de ese tipo no falta nada; la de otro tipo no sirve")
    func starterPresent() async throws {
        let (model, _) = try await model(try october3())
        #expect(model.missingStarter == nil)
        model.choose(recipeID: "rye")
        #expect(model.missingStarter == "No tienes masa madre de centeno. Añádela en Masas madre.")
    }

    @Test("sin la masa madre, el plan dice qué falta y «Empezar» no crea la horneada")
    func missingStarterBlocksBegin() async throws {
        let store = InMemoryBreadDataStore()
        let (model, app) = try await model(try october3(starters: false), store: store)
        model.compute()
        #expect(model.result == .noFit(message: "No tienes masa madre de trigo. Añádela en Masas madre.", closest: nil))
        let saves = await store.storage.saves
        #expect(await model.begin() == false)
        #expect(app.data.activeBake == nil)
        #expect(await store.storage.saves == saves)
    }

    // MARK: - El 3 de octubre (Review Focus 4)

    @Test("3 oct con el pan para las 16:00: hay plan")
    func october3AtFour() async throws {
        let (model, _) = try await model(try october3())
        model.draft.anchor = .readyBy(try at("2026-10-03", 16))
        model.compute()
        guard case .plan(let plan) = try #require(model.result) else {
            Issue.record("se esperaba un plan: \(String(describing: model.result))")
            return
        }
        #expect(plan.ready <= (try at("2026-10-03", 16)))
    }

    @Test("3 oct con el pan para las 14:00 (por defecto): no llega, dice por qué y da el plan más cercano")
    func october3AtTwo() async throws {
        let (model, _) = try await model(try october3())
        model.compute()
        guard case .noFit(let message, let closest) = try #require(model.result) else {
            Issue.record("se esperaba noFit: \(String(describing: model.result))")
            return
        }
        let plan = try #require(closest)
        // El más cercano empieza a las 11:30 y aun así llega tarde: basta con la hora de listo.
        #expect(message.hasPrefix("No llega a la hora: estaría listo el sábado 3 oct a las \(TimeText.hourMinute(plan.ready))."), "\(message)")
        #expect(!message.contains("Habría que empezar antes"), "\(message)")
        #expect(plan.ready > (try at("2026-10-03", 14)))
    }

    @Test("«Empezar» con el plan más cercano crea la horneada con ese plan, la petición del borrador y el id del instante, y la guarda")
    func beginWithClosest() async throws {
        let store = InMemoryBreadDataStore()
        let data = try october3()
        let (model, app) = try await model(data, store: store)
        model.compute()
        guard case .noFit(_, let closest?) = try #require(model.result) else {
            Issue.record("se esperaba noFit con plan más cercano")
            return
        }

        #expect(await model.begin())

        let bake = try #require(app.data.activeBake)
        let now = try at("2026-10-02", 11, 20)
        #expect(bake.id == String(now.secondsSinceEpoch))
        #expect(bake.plan == closest)
        #expect(bake.request == model.draft.request(recipes: model.recipes, data: data, offsets: try clock().utcOffsets(from: now.localDate, days: 1)))
        #expect(await store.storage.data?.activeBake == bake)
    }

    @Test("«Empezar» sin haber calculado calcula antes; con un plan, la horneada lleva ese plan")
    func beginComputes() async throws {
        let (model, app) = try await model(try october3())
        model.draft.anchor = .readyBy(try at("2026-10-03", 16))
        #expect(await model.begin())
        guard case .plan(let plan) = try #require(model.result) else {
            Issue.record("se esperaba un plan")
            return
        }
        #expect(app.data.activeBake?.plan == plan)
    }

    @Test("si se cambia el borrador después de calcular, «Empezar» usa el borrador nuevo")
    func beginRecomputesAfterChange() async throws {
        let (model, app) = try await model(try october3())
        model.compute()
        model.draft.anchor = .readyBy(try at("2026-10-03", 16))
        #expect(await model.begin())
        #expect(app.data.activeBake?.request.anchor == .readyBy(try at("2026-10-03", 16)))
        guard case .plan = try #require(model.result) else {
            Issue.record("se esperaba un plan")
            return
        }
    }

    @Test("si el plan calculado empieza antes de ahora, «Empezar» lo recalcula desde ahora")
    func beginRecomputesFromNow() async throws {
        let (model, app) = try await model(try october3())
        model.draft.ferment = .freshYeast
        model.draft.earliestStart = try at("2026-10-02", 9)
        model.draft.anchor = .startAt(try at("2026-10-02", 9))
        model.compute()
        guard case .plan(let stale) = try #require(model.result) else {
            Issue.record("se esperaba un plan: \(String(describing: model.result))")
            return
        }
        try #require(try #require(stale.steps.first).start < (try at("2026-10-02", 11, 20)))

        #expect(await model.begin())

        let bake = try #require(app.data.activeBake)
        #expect(try #require(bake.plan.steps.first).start >= (try at("2026-10-02", 11, 20)))
        #expect(bake.request.earliestStart == (try at("2026-10-02", 11, 30)))
        #expect(model.result == .plan(bake.plan))
    }

    @Test("si al recalcular desde ahora el plan ya no encaja, «Empezar» no empieza y enseña por qué")
    func beginStopsWhenRecomputedPlanNoLongerFits() async throws {
        // Con levadura fresca y el pan para el viernes a las 16:00: desde las 7:30 llega; desde las
        // 11:30, no. (Con la masa madre de 9 días ningún plan llega al sábado a las 14:00 sin dejar
        // algo pasado de noche, ni empezando a las 7:30.)
        let (model, app) = try await model(try october3())
        model.draft.ferment = .freshYeast
        model.draft.anchor = .readyBy(try at("2026-10-02", 16))
        model.draft.earliestStart = try at("2026-10-02", 7, 30)
        model.compute()
        guard case .plan(let stale) = try #require(model.result) else {
            Issue.record("se esperaba un plan desde las 7:30: \(String(describing: model.result))")
            return
        }
        try #require(try #require(stale.steps.first).start < (try at("2026-10-02", 11, 20)))

        #expect(await model.begin() == false)

        #expect(app.data.activeBake == nil)
        guard case .noFit = try #require(model.result) else {
            Issue.record("se esperaba noFit: \(String(describing: model.result))")
            return
        }
        #expect(model.draft.earliestStart == (try at("2026-10-02", 11, 30)))
    }

    @Test("con una horneada en curso, «Empezar» no hace nada")
    func beginWithActiveBake() async throws {
        let store = InMemoryBreadDataStore()
        var data = try october3()
        let active = try #require(BreadDataStoreContract.sample.activeBake)
        data.start(active)
        let (model, app) = try await model(data, store: store)
        model.draft.anchor = .readyBy(try at("2026-10-03", 16))
        let saves = await store.storage.saves
        #expect(await model.begin() == false)
        #expect(app.data.activeBake == active)
        #expect(await store.storage.saves == saves)
    }

    @Test("con el fichero ilegible no se puede empezar (Review Focus 1)")
    func unreadableBlocksBegin() async throws {
        let store = InMemoryBreadDataStore(storage: .init(try october3()))
        await store.storage.fail(loading: true)
        let clock = try clock()
        let app = AppModel(store: store, clock: clock, reminders: nil, recipes: try RecipeCatalog.all(), guide: [])
        await app.start()
        let model = NewPlanModel(app: app, clock: clock)
        model.draft.ferment = .freshYeast
        #expect(await model.begin() == false)
        #expect(app.data.activeBake == nil)
        #expect(await store.storage.saves == 0)
    }

    // MARK: - Lo que enseña la pantalla (Task 8)

    @Test("enseña las masas madre y los huecos de los ajustes; la petición, la del último cálculo")
    func screenData() async throws {
        let data = try october3()
        let (model, _) = try await model(data)
        #expect(model.starters == data.starters)
        #expect(model.gaps == data.settings.gaps)
        #expect(model.planRequest == nil)
        model.compute()
        #expect(model.planRequest?.recipe.id == "wheat")
        #expect(model.planRequest?.earliestStart == (try at("2026-10-02", 11, 30)))
    }

    @Test("«Listo a las» / «Empiezo a las»: al cambiar, empieza desde «puedo empezar desde» y vuelve a la hora de listo que había")
    func anchorMode() async throws {
        let (model, _) = try await model(try october3())
        #expect(model.isReadyBy)
        let ready = try at("2026-10-03", 16)
        model.draft.anchor = .readyBy(ready)
        model.isReadyBy = false
        #expect(model.draft.anchor == .startAt(try at("2026-10-02", 11, 30)))
        #expect(!model.isReadyBy)
        model.isReadyBy = true
        #expect(model.draft.anchor == .readyBy(ready))
    }

    @Test("una hora del selector pasa a instante con la diferencia con UTC de ese día, al minuto")
    func instantFromPicker() async throws {
        let (model, _) = try await model(try october3())
        let saturday = try at("2026-10-03", 9, 15)
        #expect(model.instant(secondsSinceEpoch: saturday.secondsSinceEpoch + 42) == saturday)
    }

    @Test("«Añadir un hueco solo para este plan»: de 2 h, una hora después de «puedo empezar desde»")
    func addExtraGap() async throws {
        let (model, _) = try await model(try october3())
        model.addExtraGap()
        #expect(model.draft.extraBlocked == [Span(start: try at("2026-10-02", 12, 30), end: try at("2026-10-02", 14, 30))])
    }

    @Test("un hueco solo para este plan: el inicio lo mueve entero, el fin no queda antes del inicio, y se quita")
    func editExtraGap() async throws {
        let (model, _) = try await model(try october3())
        model.addExtraGap()
        model.setExtraGap(at: 0, start: try at("2026-10-02", 16))
        #expect(model.draft.extraBlocked == [Span(start: try at("2026-10-02", 16), end: try at("2026-10-02", 18))])
        model.setExtraGap(at: 0, end: try at("2026-10-02", 19, 30))
        #expect(model.draft.extraBlocked == [Span(start: try at("2026-10-02", 16), end: try at("2026-10-02", 19, 30))])
        model.setExtraGap(at: 0, end: try at("2026-10-02", 15))
        #expect(model.draft.extraBlocked == [Span(start: try at("2026-10-02", 16), end: try at("2026-10-02", 16, 1))])
        model.setExtraGap(at: 3, start: try at("2026-10-02", 10))
        model.removeExtraGap(at: 0)
        #expect(model.draft.extraBlocked.isEmpty)
    }

    @Test("«Empezar» solo con un plan o con el más cercano; sin masa madre, no")
    func canBegin() async throws {
        let (model, _) = try await model(try october3(starters: false))
        #expect(!model.canBegin)
        model.compute()
        #expect(!model.canBegin)
        model.draft.ferment = .freshYeast
        model.compute()
        #expect(model.canBegin)
    }

    @Test("con una horneada en curso no hay «Empezar», aunque haya plan")
    func canBeginWithActiveBake() async throws {
        var data = try october3()
        data.start(try #require(BreadDataStoreContract.sample.activeBake))
        let (model, _) = try await model(data)
        model.draft.anchor = .readyBy(try at("2026-10-03", 16))
        model.compute()
        #expect(model.result != nil)
        #expect(!model.canBegin)
    }

    // Antes, con levadura fresca salía un plan que amasaba a las 23:00 y dejaba la masa sola toda la
    // noche (el bloque de 1 h 45 min alargado a casi 10 h); ahora eso es un conflicto. Desde que la
    // masa guarda el calor (`DoughTemperature`), la fermentación final aprovecha el del bloque en el
    // horno con la luz y amasando el sábado a las 7:30 llega a las 14:00.
    @Test("el primer arranque (los tests de interfaz, «-sin-datos»): con levadura fresca amasa por la mañana y llega; con fermento de víspera, sin el horno con la luz y la casa a 20 °C, no llega")
    func firstRunAtNight() async throws {
        // Como la demo: vie 2 oct a las 22:55.
        let store = InMemoryBreadDataStore()
        try await store.save(.initial)
        let clock = FixedClock(now: try at("2026-10-02", 22, 55), offsets: UTCOffsets(fixed: offset))
        let app = AppModel(store: store, clock: clock, reminders: nil, recipes: try RecipeCatalog.all(), guide: [])
        await app.start()
        let model = NewPlanModel(app: app, clock: clock)
        model.draft.ferment = .freshYeast
        model.compute()
        guard case .plan(let plan) = try #require(model.result) else {
            Issue.record("se esperaba un plan: \(String(describing: model.result))")
            return
        }
        #expect(try #require(plan.steps.first { $0.id == "mix" }).start == (try at("2026-10-03", 7, 30)))
        // Con fermento de víspera, sin el horno con la luz y la casa a 20 °C de día no llega (el test de
        // interfaz de «no llega»); a 21 °C, sí.
        model.draft.ferment = .yeastPreferment
        model.draft.canUseOvenLight = false
        model.compute()
        guard case .plan = try #require(model.result) else {
            Issue.record("se esperaba un plan a 21 °C: \(String(describing: model.result))")
            return
        }
        model.draft.day = 20
        model.compute()
        guard case .noFit(let message, .some) = try #require(model.result) else {
            Issue.record("se esperaba noFit con el más cercano: \(String(describing: model.result))")
            return
        }
        #expect(message.hasPrefix("No llega a la hora"), "\(message)")
    }

    @Test("«Tu plan»: el horno con luz por espera; quitar una rehace el plan sin ella y deja su fila apagada para volver a ponerla")
    func ovenLightPerWait() async throws {
        var data = try october3()
        data.settings.home = Home(day: 19, night: 17, ovenLight: 27)
        let store = InMemoryBreadDataStore()
        try await store.save(data)
        let app = AppModel(store: store, clock: try clock(), reminders: nil, recipes: try RecipeCatalog.all(), guide: [])
        await app.start()
        let model = NewPlanModel(app: app, clock: try clock())
        model.draft.anchor = .readyBy(try at("2026-10-03", 16))
        model.compute()
        let first = try #require(model.ovenLightRows.first { $0.isOn })

        model.setOvenLight(first.use, on: false)
        #expect(model.draft.ovenLightRefused == [first.use])
        #expect(model.planRequest?.ovenLightRefused == [first.use])
        let row = try #require(model.ovenLightRows.first { $0.use == first.use })
        #expect(!row.isOn)

        model.setOvenLight(first.use, on: true)
        #expect(model.draft.ovenLightRefused.isEmpty)
    }

    @Test("«Tu plan»: encender una fermentación que la app no lleva al horno con luz la mete en él; apagarla la saca")
    func ovenLightForced() async throws {
        var data = try october3()
        // A 25 °C la masa ya está a su temperatura: la app no usa el horno, pero calienta más (27 °C).
        data.settings.home = Home(day: 25, night: 22, ovenLight: 27)
        let store = InMemoryBreadDataStore()
        try await store.save(data)
        let app = AppModel(store: store, clock: try clock(), reminders: nil, recipes: try RecipeCatalog.all(), guide: [])
        await app.start()
        let model = NewPlanModel(app: app, clock: try clock())
        model.draft.anchor = .readyBy(try at("2026-10-03", 16))
        model.compute()
        #expect(model.ovenLightRows.map(\.use).contains(.proof))
        #expect(model.ovenLightRows.allSatisfy { !$0.isOn })

        model.setOvenLight(.proof, on: true)
        #expect(model.draft.ovenLightForced == [.proof])
        #expect(model.draft.ovenLightRefused.isEmpty)
        #expect(model.planRequest?.ovenLightForced == [.proof])
        #expect(try #require(model.ovenLightRows.first { $0.use == .proof }).isOn)

        model.setOvenLight(.proof, on: false)
        #expect(model.draft.ovenLightForced.isEmpty)
        #expect(model.draft.ovenLightRefused == [.proof])
        #expect(!(try #require(model.ovenLightRows.first { $0.use == .proof }).isOn))
    }
    @Test("«Tu plan»: la fermentación final en la nevera a elección; encendida va a la nevera, apagada no, y el centeno no la ofrece")
    func fridgeProofToggle() async throws {
        var data = try october3()
        data.settings.home = Home(day: 19, night: 17, ovenLight: 27)
        let store = InMemoryBreadDataStore()
        try await store.save(data)
        let app = AppModel(store: store, clock: try clock(), reminders: nil, recipes: try RecipeCatalog.all(), guide: [])
        await app.start()
        let model = NewPlanModel(app: app, clock: try clock())
        model.draft.anchor = .readyBy(try at("2026-10-03", 20))
        model.compute()
        let row = try #require(model.fridgeProofRow)
        #expect(row.title == "Fermentación final")
        #expect(!row.isOn)

        model.setFridgeProof(on: true)
        #expect(model.draft.fridgeProofForced)
        #expect(model.planRequest?.fridgeProofForced == true)
        #expect(try #require(model.fridgeProofRow).isOn)
        #expect(!(model.ovenLightRows.first { $0.use == .proof }?.isOn ?? false))

        // Encender el horno con luz en la fermentación final la saca de la nevera.
        model.setOvenLight(.proof, on: true)
        #expect(!model.draft.fridgeProofForced)
        #expect(!(try #require(model.fridgeProofRow).isOn))

        model.setFridgeProof(on: false)
        #expect(model.draft.fridgeProofRefused)
        #expect(model.planRequest?.fridgeProofRefused == true)
        #expect(!(try #require(model.fridgeProofRow).isOn))

        model.choose(recipeID: "rye")
        model.compute()
        #expect(model.fridgeProofRow == nil)
    }
}
