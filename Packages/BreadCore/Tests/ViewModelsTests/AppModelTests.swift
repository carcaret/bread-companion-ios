import Application
import BreadCoreTesting
import Domain
import RecipeCatalog
import Testing
import ViewModels

@MainActor
@Suite("Estado de la app")
struct AppModelTests {
    private func now() throws -> Instant {
        let date = try #require(LocalDate(iso: "2026-10-02"))
        return try #require(Instant(date, hour: 11, minute: 0, utcOffsetSeconds: 7200))
    }

    private func model(_ store: InMemoryBreadDataStore, reminders: RecordingReminders? = nil,
                       activity: RecordingBakeActivity? = nil) throws -> AppModel {
        AppModel(store: store, clock: FixedClock(now: try now()), reminders: reminders, activity: activity,
                 recipes: try RecipeCatalog.all(), guide: [])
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

    @Test("hasta que termina de cargar no está cargada; tras cargar bien, sí")
    func isLoaded() async throws {
        let app = try model(InMemoryBreadDataStore(storage: .init(BreadDataStoreContract.sample)))
        #expect(!app.isLoaded)
        await app.start()
        #expect(app.isLoaded)
    }

    @Test("con el fichero ilegible no queda cargada; al reintentar con el fichero ya bien, sí")
    func isLoadedAfterRetry() async throws {
        let store = InMemoryBreadDataStore(storage: .init(BreadDataStoreContract.sample))
        await store.storage.fail(loading: true)
        let app = try model(store)
        await app.start()
        #expect(!app.isLoaded)
        await store.storage.fail()
        await app.start()
        #expect(app.isLoaded)
        #expect(app.loadError == nil)
    }

    @Test("el aviso de que no se pudo guardar se puede cerrar")
    func dismissSaveError() async throws {
        let store = InMemoryBreadDataStore()
        let app = try model(store)
        await app.start()
        await store.storage.fail(saving: true)
        await app.update { $0.yeastFactor = 1.4 }
        #expect(app.saveError != nil)
        app.dismissSaveError()
        #expect(app.saveError == nil)
        #expect(app.data.yeastFactor == 1.4)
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

    // MARK: - Orden de los guardados

    @Test("dos cambios seguidos se guardan uno detrás de otro y en orden: en el fichero queda el último")
    func savesInOrder() async throws {
        let store = SlowFirstSaveStore()
        let app = AppModel(store: store, clock: FixedClock(now: try now()), reminders: nil, recipes: try RecipeCatalog.all(), guide: [])
        await app.start()
        // Como los Stepper de Ajustes: un Task por toque.
        let first = Task { await app.update { $0.yeastFactor = 1.4 } }
        let second = Task { await app.update { $0.yeastFactor = 1.5 } }
        await first.value
        await second.value
        #expect(await store.saved.map(\.yeastFactor) == [1.4, 1.5])
        #expect(app.data.yeastFactor == 1.5)
    }

    @Test("los avisos se reprograman uno detrás de otro, nunca dos a la vez, y quedan los del último cambio")
    func reschedulesInOrder() async throws {
        let reminders = SlowReminders()
        let app = AppModel(store: InMemoryBreadDataStore(storage: .init(BreadDataStoreContract.sample)), clock: FixedClock(now: try now()),
                           reminders: reminders, recipes: try RecipeCatalog.all(), guide: [])
        await app.start()
        let first = Task { await app.update { $0.yeastFactor = 1.4 } }
        let second = Task { await app.update { $0.finishActiveBake(note: nil) } }
        await first.value
        await second.value
        #expect(reminders.mostAtOnce == 1)
        #expect(reminders.replacements.count == 3)
        #expect(reminders.replacements.last == [])
    }

    // MARK: - Avisos

    @Test("al arrancar con una horneada en curso, programa sus avisos")
    func startSchedulesReminders() async throws {
        let reminders = RecordingReminders()
        let app = try model(InMemoryBreadDataStore(storage: .init(BreadDataStoreContract.sample)), reminders: reminders)
        await app.start()
        let bake = try #require(BreadDataStoreContract.sample.activeBake)
        let expected = ReminderPlanner.reminders(for: bake, now: try now())
        #expect(!expected.isEmpty)
        #expect(reminders.replacements == [expected])
    }

    @Test("al arrancar sin horneada en curso, quita los avisos que hubiera")
    func startWithoutBakeClearsReminders() async throws {
        let reminders = RecordingReminders()
        let app = try model(InMemoryBreadDataStore(), reminders: reminders)
        await app.start()
        #expect(reminders.replacements == [[]])
    }

    @Test("con el fichero ilegible no toca los avisos")
    func unreadableKeepsReminders() async throws {
        let store = InMemoryBreadDataStore(storage: .init(BreadDataStoreContract.sample))
        await store.storage.fail(loading: true)
        let reminders = RecordingReminders()
        let app = try model(store, reminders: reminders)
        await app.start()
        #expect(reminders.replacements.isEmpty)
    }

    @Test("tras cada cambio reprograma los avisos de la horneada en curso; al terminarla, los quita")
    func updateReschedules() async throws {
        let reminders = RecordingReminders()
        let app = try model(InMemoryBreadDataStore(storage: .init(BreadDataStoreContract.sample)), reminders: reminders)
        await app.start()
        var bake = try #require(app.data.activeBake)
        let second = try #require(bake.plan.steps.first { $0.kind == .hands && bake.done[$0.id] == nil })
        bake = BakeEngine.markDone(bake, stepID: second.id, at: second.start).0

        await app.update { $0.replaceActive(bake) }
        #expect(reminders.replacements.last == ReminderPlanner.reminders(for: bake, now: try now()))
        #expect(reminders.replacements.last?.contains { $0.id == "pan-\(bake.id)-\(second.id)" } == false)

        await app.update { $0.finishActiveBake(note: nil) }
        #expect(reminders.replacements.last == [])
    }

    // MARK: - Actividad en directo

    @Test("una horneada nueva no saca la actividad; al marcar el primer paso, sí")
    func activityWaitsForFirstStep() async throws {
        let activity = RecordingBakeActivity()
        var data = BreadDataStoreContract.sample
        let started = try #require(data.activeBake)
        data.activeBake = Bake(id: started.id, request: started.request, plan: started.plan)
        let app = try model(InMemoryBreadDataStore(storage: .init(data)), activity: activity)
        await app.start()
        #expect(activity.shown.count == 1 && activity.shown[0] == nil)

        var bake = try #require(app.data.activeBake)
        let first = try #require(bake.plan.steps.first)
        bake = BakeEngine.markDone(bake, stepID: first.id, at: first.start).0
        await app.update { $0.replaceActive(bake) }
        let status = try #require(BakeStatusPlanner.status(for: bake))
        #expect(activity.shown.last == status)
    }

    @Test("al arrancar con una horneada en curso, la enseña; tras cada cambio la pone al día; al terminar, la quita")
    func activityFollowsTheBake() async throws {
        let activity = RecordingBakeActivity()
        let app = try model(InMemoryBreadDataStore(storage: .init(BreadDataStoreContract.sample)), activity: activity)
        await app.start()
        var bake = try #require(app.data.activeBake)
        #expect(activity.shown == [BakeStatusPlanner.status(for: bake)])

        let next = try #require(bake.plan.steps.first { $0.kind == .hands && bake.done[$0.id] == nil })
        bake = BakeEngine.markDone(bake, stepID: next.id, at: next.start).0
        await app.update { $0.replaceActive(bake) }
        #expect(activity.shown.last == BakeStatusPlanner.status(for: bake))

        await app.update { $0.finishActiveBake(note: nil) }
        #expect(activity.shown.last == .some(nil))
    }

    @Test("al cancelar la horneada en curso, quita sus avisos y su actividad")
    func cancelClearsRemindersAndActivity() async throws {
        let activity = RecordingBakeActivity()
        let reminders = RecordingReminders()
        let app = try model(InMemoryBreadDataStore(storage: .init(BreadDataStoreContract.sample)), reminders: reminders, activity: activity)
        await app.start()
        try #require(app.data.activeBake != nil)
        try #require(reminders.replacements.last?.isEmpty == false)

        await app.update { $0.cancelActiveBake() }

        #expect(app.data.activeBake == nil)
        #expect(reminders.replacements.last == [])
        #expect(activity.shown.last == .some(nil))
    }

    @Test("con el fichero ilegible no toca la actividad")
    func unreadableKeepsActivity() async throws {
        let store = InMemoryBreadDataStore(storage: .init(BreadDataStoreContract.sample))
        await store.storage.fail(loading: true)
        let activity = RecordingBakeActivity()
        let app = try model(store, activity: activity)
        await app.start()
        #expect(activity.shown.isEmpty)
    }
}

/// Un almacén cuyo primer guardado tarda y los demás no; apunta lo guardado en el orden en que
/// termina. Sin nada guardado al arrancar.
private actor SlowFirstSaveStore: BreadDataStore {
    private(set) var saved: [BreadData] = []
    private var calls = 0

    func load() async throws -> BreadData? { nil }

    func save(_ data: BreadData) async throws {
        calls += 1
        if calls == 1 { try await Task.sleep(for: .milliseconds(300)) }
        saved.append(data)
    }
}

/// Avisos que tardan en sustituirse: apunta cuántas sustituciones llegaron a ir a la vez.
@MainActor
private final class SlowReminders: Reminders {
    private(set) var replacements: [[Reminder]] = []
    private(set) var mostAtOnce = 0
    private var running = 0

    func replace(with reminders: [Reminder]) async {
        running += 1
        mostAtOnce = max(mostAtOnce, running)
        try? await Task.sleep(for: .milliseconds(100))
        running -= 1
        replacements.append(reminders)
    }

    func delivery() async -> ReminderDelivery? { .alarms }
}
