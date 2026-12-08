@testable import Application
import BreadCoreTesting
import Domain
import Testing

/// El horno con la luz con Home Assistant: la app pone el aviso de temperatura a la del plan cuando
/// entra la masa, lo quita al salir y guarda la media que midió el termómetro.
@Suite("Horno con luz y Home Assistant")
struct OvenThermostatTests {
    private let connection = HomeAssistantConnection(url: "http://casa:8123")

    /// El termostato sobre esos dobles, configurado o no.
    private func thermostat(_ home: FakeHomeAssistant, settings: InMemoryHomeAssistantSettingsStore.Storage? = nil,
                            configured: Bool = true) -> (OvenThermostat, InMemoryHomeAssistantSettingsStore.Storage) {
        let storage = settings ?? InMemoryHomeAssistantSettingsStore.Storage(HomeAssistantSettings(connection: configured ? connection : nil))
        let thermostat = OvenThermostat(settings: InMemoryHomeAssistantSettingsStore(storage: storage),
                                        credentials: InMemoryCredentialStore(storage: .init(configured ? "token-ha" : nil)), home: home)
        return (thermostat, storage)
    }

    // MARK: - El aviso

    @Test("qué hacer con el aviso: ponerlo si hay algo dentro, quitarlo si lo puso la app y ya no hay nada")
    func alertChange() {
        #expect(OvenThermostat.change(armed: nil, wanted: 27) == .arm(27))
        #expect(OvenThermostat.change(armed: 26, wanted: 27) == .arm(27))
        #expect(OvenThermostat.change(armed: 27, wanted: 27) == nil)
        #expect(OvenThermostat.change(armed: 27, wanted: nil) == .disarm)
        #expect(OvenThermostat.change(armed: nil, wanted: nil) == nil)
    }

    @Test("con la masa dentro pone el aviso a la temperatura del plan una sola vez, con el token guardado")
    func armsOnce() async throws {
        let home = FakeHomeAssistant()
        let (thermostat, storage) = thermostat(home)
        let inside = try OvenLightFixtures.bulkInside()
        await thermostat.follow(inside)
        await thermostat.follow(inside)
        #expect(await home.alertCalls == [.setAlert(OvenLightFixtures.ovenCelsius)])
        #expect(await home.tokens == ["token-ha"])
        #expect(await storage.settings.armedCelsius == OvenLightFixtures.ovenCelsius)
    }

    @Test("si el usuario lo quita con la masa dentro, no se vuelve a poner; al salir la masa, se quita")
    func disarmsWhenOut() async throws {
        let home = FakeHomeAssistant()
        let (thermostat, storage) = thermostat(home)
        await thermostat.follow(try OvenLightFixtures.bulkInside())
        // Recuerda que lo puso aunque la app se cierre: otro arranque con lo guardado no lo repite.
        let (reopened, _) = self.thermostat(home, settings: storage)
        await reopened.follow(try OvenLightFixtures.bulkInside())
        await reopened.follow(try OvenLightFixtures.bulkOut())
        await reopened.follow(nil)
        #expect(await home.alertCalls == [.setAlert(OvenLightFixtures.ovenCelsius), .clearAlert])
        #expect(await storage.settings.armedCelsius == nil)
    }

    @Test("sin nada dentro, el aviso que no puso la app no se toca")
    func leavesOthersAlone() async throws {
        let home = FakeHomeAssistant()
        let (thermostat, _) = thermostat(home)
        await thermostat.follow(try OvenLightFixtures.bake())
        await thermostat.follow(nil)
        #expect(await home.calls.isEmpty)
    }

    @Test("sin respuesta de Home Assistant no apunta nada, y lo pone en el siguiente intento")
    func retriesAfterFailure() async throws {
        let home = FakeHomeAssistant()
        let (thermostat, storage) = thermostat(home)
        await home.set(failure: .unreachable)
        await thermostat.follow(try OvenLightFixtures.bulkInside())
        #expect(await storage.settings.armedCelsius == nil)
        await home.set(failure: nil)
        await thermostat.follow(try OvenLightFixtures.bulkInside())
        #expect(await home.alertCalls == [.setAlert(OvenLightFixtures.ovenCelsius)])
    }

    @Test("sin configurar no llama a Home Assistant")
    func notConfigured() async throws {
        let home = FakeHomeAssistant()
        let (thermostat, _) = thermostat(home, configured: false)
        await thermostat.follow(try OvenLightFixtures.bulkInside())
        #expect(await thermostat.temperature() == nil)
        #expect(await home.calls.isEmpty)
    }

    // MARK: - Configurar y leer

    @Test("«Guardar y probar» guarda la conexión y el token y lee el termómetro, o dice por qué no pudo")
    func configure() async throws {
        let home = FakeHomeAssistant()
        let (thermostat, storage) = thermostat(home, configured: false)
        #expect(try await thermostat.configure(connection, token: "nuevo") == .success(26.4))
        #expect(await storage.settings.connection == connection)
        #expect(await thermostat.configuration.token == "nuevo")
        #expect(await home.tokens == ["nuevo"])
        await home.set(failure: .unauthorized)
        #expect(try await thermostat.configure(connection, token: "malo") == .failure(.unauthorized))
        #expect(await thermostat.temperature() == .failure(.unauthorized))
    }

    // MARK: - La media

    @Test("mide las esperas que han salido del horno y no tienen media, de la horneada en curso y del historial")
    func pendingStays() throws {
        let out = OvenLightFixtures.followed(try OvenLightFixtures.bake(id: "vieja"), through: .control(of: .bulk))
        let until = try #require(BakeEngine.ovenLightStays(out).first { $0.stepID == .bulk }?.until)
        var data = BreadData.initial
        data.activeBake = try OvenLightFixtures.bulkInside()
        data.history = [out]
        let pending = OvenThermostat.pending(data, now: until.adding(minutes: 5))
        #expect(pending.map(\.bakeID) == [out.id] && pending.map(\.stay.stepID) == [.bulk])

        // Ya medida, o de hace más de 10 días, no.
        data.recordOvenLight(OvenLightMeasurement(bakeID: out.id, stepID: .bulk, celsius: 26))
        #expect(OvenThermostat.pending(data, now: until.adding(minutes: 5)).isEmpty)
        data.history = [out]
        #expect(OvenThermostat.pending(data, now: until.adding(minutes: 10 * 24 * 60 + 1)).isEmpty)
    }

    @Test("la media sale de lo que marcó el termómetro mientras estuvo dentro")
    func measures() async throws {
        let home = FakeHomeAssistant()
        let (thermostat, _) = thermostat(home)
        let out = try OvenLightFixtures.bulkOut()
        let stay = try #require(BakeEngine.ovenLightStays(out).first { $0.stepID == .bulk })
        let until = try #require(stay.until)
        await home.set(history: [TemperatureReading(at: stay.from, celsius: 26), TemperatureReading(at: until, celsius: 30)])
        var data = BreadData.initial
        data.activeBake = out
        let measured = await thermostat.measure(data, now: until.adding(minutes: 1))
        #expect(measured == [OvenLightMeasurement(bakeID: out.id, stepID: .bulk, celsius: 26)])
        #expect(await home.calls == [.readings(from: stay.from, to: until)])

        // Sin lecturas, no hay media (se pide otra vez la próxima).
        await home.set(history: [])
        #expect(await thermostat.measure(data, now: until.adding(minutes: 1)).isEmpty)
    }

    @Test("la media se guarda en su horneada; si ya no está, no pasa nada")
    func records() throws {
        var data = BreadData.initial
        data.activeBake = try OvenLightFixtures.bulkOut()
        data.history = [try OvenLightFixtures.bake(id: "vieja")]
        data.recordOvenLight(OvenLightMeasurement(bakeID: "horneada-horno", stepID: .bulk, celsius: 26.4))
        data.recordOvenLight(OvenLightMeasurement(bakeID: "vieja", stepID: .proof, celsius: 25))
        data.recordOvenLight(OvenLightMeasurement(bakeID: "otra", stepID: .bulk, celsius: 20))
        #expect(data.activeBake?.ovenLightCelsius == [.bulk: 26.4])
        #expect(data.history.first?.ovenLightCelsius == [.proof: 25])
    }
}
