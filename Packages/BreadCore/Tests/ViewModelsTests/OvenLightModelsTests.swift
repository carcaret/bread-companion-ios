import Application
import BreadCoreTesting
import Domain
import Presentation
import RecipeCatalog
import Testing
import ViewModels

/// Lo que hace la app con Home Assistant: el aviso del horno con la luz tras cada cambio, la media
/// que se guarda al acabar cada espera, lo que marca el termómetro en «Hoy» y la sección de Ajustes.
@MainActor
@Suite("Horno con luz en las pantallas")
struct OvenLightModelsTests {
    private let connection = HomeAssistantConnection(url: "http://casa:8123")

    private func thermostat(_ home: FakeHomeAssistant, configured: Bool = true) -> OvenThermostat {
        OvenThermostat(settings: InMemoryHomeAssistantSettingsStore(storage: .init(HomeAssistantSettings(connection: configured ? connection : nil))),
                       credentials: InMemoryCredentialStore(storage: .init(configured ? "token-ha" : nil)), home: home)
    }

    /// Cuándo sale el bloque del horno en `OvenLightFixtures.bulkOut`.
    private func bulkOutAt() throws -> Instant {
        try #require(BakeEngine.ovenLightStays(try OvenLightFixtures.bulkOut()).first { $0.stepID == .bulk }?.until)
    }

    /// La app con esa horneada en curso, ya arrancada, con el reloj un poco después de que el bloque
    /// salga del horno.
    private func app(_ bake: Bake, home: FakeHomeAssistant, store: InMemoryBreadDataStore? = nil) async throws -> AppModel {
        var data = BreadData.initial
        data.activeBake = bake
        let app = AppModel(store: store ?? InMemoryBreadDataStore(storage: .init(data)),
                           clock: FixedClock(now: try bulkOutAt().adding(minutes: 5), offsets: UTCOffsets(fixed: OvenLightFixtures.offset)),
                           reminders: nil, thermostat: thermostat(home), recipes: try RecipeCatalog.all(), guide: [])
        await app.start()
        return app
    }

    // MARK: - El aviso y la media

    @Test("al arrancar con la masa dentro se pone el aviso; al sacarla se quita y se guarda la media que marcó el termómetro")
    func followsTheBake() async throws {
        let home = FakeHomeAssistant()
        let inside = try OvenLightFixtures.bulkInside()
        let stay = try #require(BakeEngine.ovenLightStays(inside).first { $0.stepID == .bulk })
        await home.set(history: [TemperatureReading(at: stay.from, celsius: 26.4)])
        let store = InMemoryBreadDataStore(storage: .init({ var data = BreadData.initial; data.activeBake = inside; return data }()))
        let app = try await app(inside, home: home, store: store)
        await app.refreshOven()
        #expect(await home.alertCalls == [.setAlert(OvenLightFixtures.ovenCelsius)])

        let out = try OvenLightFixtures.bulkOut()
        await app.update { $0.replaceActive(out) }
        await app.refreshOven()
        #expect(await home.alertCalls == [.setAlert(OvenLightFixtures.ovenCelsius), .clearAlert])
        #expect(app.data.activeBake?.ovenLightCelsius == [.bulk: 26.4])
        #expect(try await store.load()?.activeBake?.ovenLightCelsius == [.bulk: 26.4])
        // Ya medida, no se vuelve a pedir.
        let readings = await home.calls.filter { if case .readings = $0 { true } else { false } }
        await app.refreshOven()
        #expect(await home.calls.filter { if case .readings = $0 { true } else { false } } == readings)
    }

    // MARK: - Al horno con luz y a la nevera

    @Test("«Hoy»: «Al horno con luz» en una espera fuera la lleva al horno; «A la nevera» en la fermentación final, a la nevera")
    func todayMovesWaits() async throws {
        let home = FakeHomeAssistant()
        // El bloque, quitado del horno antes de empezar: queda fuera y puede volver.
        let planned = try OvenLightFixtures.bake()
        let mix = try #require(planned.plan.steps.first { $0.id == .mix })
        let (outside, _) = BakeEngine.withoutOvenLight(planned, stepID: .bulk, wholeBake: false, at: mix.start)
        let app = try await app(outside, home: home)
        let today = TodayModel(app: app, clock: FixedClock(now: mix.start, offsets: UTCOffsets(fixed: OvenLightFixtures.offset)),
                               clipboard: nil, thermostat: thermostat(home))
        let bulk = try #require(row(today, .bulk))
        #expect(bulk.canGoToOvenLight && !bulk.canGoWithoutOvenLight && !bulk.canGoToFridge)
        let proof = try #require(row(today, .proof))
        #expect(proof.canGoToFridge && !proof.canGoToOvenLight)

        await today.toOvenLight(.bulk)
        let moved = try #require(app.data.activeBake)
        #expect(moved.request.ovenLightForced.contains(.bulk))
        #expect(moved.plan.steps.first { $0.id == .bulk }?.place == .ovenLight)
        #expect(try #require(row(today, .bulk)).canGoWithoutOvenLight)

        await today.toFridge(.proof)
        let fridge = try #require(app.data.activeBake)
        #expect(fridge.request.fridgeProofForced)
        #expect(fridge.plan.steps.first { $0.id == .proof }?.place == .fridge)
        #expect(!(try #require(row(today, .proof)).canGoToFridge))
    }

    // MARK: - Hoy

    @Test("«Hoy» enseña lo que marca el termómetro en la espera que está en el horno, y la media en la que ya salió")
    func todayShowsTheOven() async throws {
        let home = FakeHomeAssistant()
        let inside = try OvenLightFixtures.bulkInside()
        let app = try await app(inside, home: home)
        let today = TodayModel(app: app, clock: FixedClock(now: try bulkOutAt()), clipboard: nil, thermostat: thermostat(home))
        await today.refreshOven()
        #expect(today.ovenCelsius == 26.4)
        #expect(lines(today, .bulk).contains("Ahora en el horno: 26,4 °C"))

        var out = try OvenLightFixtures.bulkOut()
        out.recordOvenLight(26.1, for: .bulk)
        await app.update { $0.replaceActive(out) }
        await today.refreshOven()
        #expect(today.ovenCelsius == nil)
        #expect(lines(today, .bulk).contains("Media en el horno: 26,1 °C"))
        #expect(!lines(today, .bulk).contains { $0.hasPrefix("Ahora") })
    }

    @Test("sin Home Assistant configurado, o sin respuesta, «Hoy» no enseña lectura")
    func todayWithoutReading() async throws {
        let home = FakeHomeAssistant()
        let app = try await app(try OvenLightFixtures.bulkInside(), home: home)
        let unconfigured = TodayModel(app: app, clock: FixedClock(now: try bulkOutAt()), clipboard: nil, thermostat: thermostat(home, configured: false))
        await unconfigured.refreshOven()
        #expect(unconfigured.ovenCelsius == nil)
        await home.set(failure: .unreachable)
        let offline = TodayModel(app: app, clock: FixedClock(now: try bulkOutAt()), clipboard: nil, thermostat: thermostat(home))
        await offline.refreshOven()
        #expect(offline.ovenCelsius == nil)
    }

    private func row(_ today: TodayModel, _ id: StepID) -> TodayModel.StepRow? {
        for row in today.rows {
            if case .step(let step) = row, step.id == id { return step }
        }
        return nil
    }

    private func lines(_ today: TodayModel, _ id: StepID) -> [String] {
        for row in today.rows {
            if case .step(let step) = row, step.id == id { return step.lines }
        }
        return []
    }

    // MARK: - Ajustes

    @Test("sin configurar lo dice; «Guardar y probar» guarda y enseña lo que marca el termómetro, con los de siempre si se dejan vacíos")
    func settings() async throws {
        let home = FakeHomeAssistant()
        let thermostat = thermostat(home, configured: false)
        let model = HomeAssistantModel(thermostat: thermostat)
        await model.load()
        #expect(model.status == HomeAssistantText.notConfigured && !model.hasProblem)
        #expect(model.summary == HomeAssistantText.notConfigured && !model.isConfigured)
        #expect(!model.canSave)
        model.url = " http://casa:8123 "
        model.token = "nuevo\n"
        model.thermometer = ""
        #expect(model.canSave)
        await model.configure()
        #expect(model.status == "26,4 °C" && !model.hasProblem)
        #expect(model.summary == "26,4 °C" && model.isConfigured)
        #expect(model.url == "http://casa:8123" && model.thermometer == HomeAssistantConnection.defaultThermometer)
        #expect(await thermostat.configuration.token == "nuevo")

        // Otro arranque lee lo guardado.
        let reopened = HomeAssistantModel(thermostat: thermostat)
        await reopened.load()
        #expect(reopened.url == "http://casa:8123" && reopened.token == "nuevo" && reopened.status == "26,4 °C")
        #expect(reopened.isConfigured)
    }

    @Test("los campos vacíos enseñan el termómetro y el aviso que se usan si se dejan así")
    func prompts() {
        #expect(HomeAssistantText.thermometerPrompt == HomeAssistantConnection.defaultThermometer)
        #expect(HomeAssistantText.alertPrompt == HomeAssistantConnection.defaultAlert)
    }

    @Test("si no puede leer el termómetro, dice por qué y qué revisar")
    func settingsProblems() async throws {
        let home = FakeHomeAssistant()
        let model = HomeAssistantModel(thermostat: thermostat(home))
        await home.set(failure: .unauthorized)
        await model.load()
        #expect(model.status == HomeAssistantText.tokenRejected && model.hasProblem)
        // En la fila de Ajustes, en corto: sin conexión, o que hay que revisar dentro.
        #expect(model.summary == HomeAssistantText.checkInside)
        await home.set(failure: .unreachable)
        await model.load()
        #expect(model.summary == HomeAssistantText.offlineShort)
        #expect(HomeAssistantModel.reason(.unreachable) == HomeAssistantText.offline)
        #expect(HomeAssistantModel.reason(.notFound) == HomeAssistantText.notFound)
        #expect(HomeAssistantModel.reason(.invalidContent) == HomeAssistantText.noReading)
        #expect(HomeAssistantModel.reason(.failed(status: 500)) == HomeAssistantText.failed)
    }
}
