import Application
import BreadCoreTesting
import Domain
import RecipeCatalog
import Testing
import ViewModels

@MainActor
@Suite("Estado de la app")
struct AppModelTests {
    private func model(_ store: InMemoryBreadDataStore) throws -> AppModel {
        let date = try #require(LocalDate(iso: "2026-10-02"))
        let now = try #require(Instant(date, hour: 11, minute: 0, utcOffsetSeconds: 7200))
        return AppModel(store: store, clock: FixedClock(now: now), reminders: nil, recipes: try RecipeCatalog.all(), guide: [])
    }

    @Test("al arrancar carga lo guardado")
    func loads() async throws {
        let store = InMemoryBreadDataStore(storage: .init(BreadDataStoreContract.sample))
        let app = try model(store)
        await app.start()
        #expect(app.data == BreadDataStoreContract.sample)
        #expect(app.loadError == nil)
    }

    @Test("sin nada guardado (primer arranque), los datos iniciales")
    func firstLaunch() async throws {
        let app = try model(InMemoryBreadDataStore())
        await app.start()
        #expect(app.data == .initial)
        #expect(app.loadError == nil)
    }

    @Test("un cambio se ve al momento y se guarda")
    func update() async throws {
        let store = InMemoryBreadDataStore()
        let app = try model(store)
        await app.start()
        await app.update { $0.yeastFactor = 1.4 }
        #expect(app.data.yeastFactor == 1.4)
        #expect(await store.storage.data?.yeastFactor == 1.4)
        #expect(app.saveError == nil)
    }

    @Test("si no se puede guardar, el cambio se ve y queda el error; al volver a guardar bien, se quita")
    func saveFailure() async throws {
        let store = InMemoryBreadDataStore()
        let app = try model(store)
        await app.start()
        await store.storage.fail(saving: true)
        await app.update { $0.yeastFactor = 1.4 }
        #expect(app.data.yeastFactor == 1.4)
        #expect(app.saveError != nil)
        await store.storage.fail()
        await app.update { $0.yeastFactor = 1.5 }
        #expect(app.saveError == nil)
        #expect(await store.storage.data?.yeastFactor == 1.5)
    }

    @Test("con el fichero ilegible: queda el error y ningún cambio se guarda (no se machaca)")
    func unreadable() async throws {
        let store = InMemoryBreadDataStore(storage: .init(BreadDataStoreContract.sample))
        await store.storage.fail(loading: true)
        let app = try model(store)
        await app.start()
        #expect(app.loadError != nil)

        await app.update { $0.yeastFactor = 1.4 }

        #expect(app.data.yeastFactor != 1.4)
        #expect(await store.storage.saves == 0)
        #expect(await store.storage.data == BreadDataStoreContract.sample)
    }

    @Test("antes de cargar, un cambio no se guarda (no machaca lo que aún no se ha leído)")
    func updateBeforeStart() async throws {
        let store = InMemoryBreadDataStore(storage: .init(BreadDataStoreContract.sample))
        let app = try model(store)
        await app.update { $0.yeastFactor = 1.4 }
        #expect(await store.storage.saves == 0)
        #expect(await store.storage.data == BreadDataStoreContract.sample)
    }
}
