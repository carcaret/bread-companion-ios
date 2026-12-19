import Application
import BreadCoreTesting
import Domain
import Presentation
import RecipeCatalog
import Testing
import ViewModels

/// La app con esos datos ya cargados, con el reloj del viernes 2 de octubre a las 11:00.
@MainActor
private func app(_ data: BreadData, store: InMemoryBreadDataStore? = nil, guide: [GuideEntry] = [],
                 reminders: (any Reminders)? = nil) async throws -> (AppModel, InMemoryBreadDataStore) {
    let store = store ?? InMemoryBreadDataStore(storage: .init(data))
    let date = try #require(LocalDate(iso: "2026-10-02"))
    let now = try #require(Instant(date, hour: 11, minute: 0, utcOffsetSeconds: 7200))
    let app = AppModel(store: store, clock: FixedClock(now: now), reminders: reminders, recipes: try RecipeCatalog.all(), guide: guide)
    await app.start()
    return (app, store)
}

private func day(_ iso: String) throws -> LocalDate { try #require(LocalDate(iso: iso)) }

@MainActor
@Suite("Masas madre")
struct StartersModelTests {
    @Test("una fila por masa madre: nombre y «15 g en la nevera · refrescada el 23 sept»")
    func rows() async throws {
        var data = BreadData.initial
        data.starters = [StarterState(id: "trigo", kind: .wheatStarter, grams: 15, hydration: 1, lastRefreshed: try day("2026-09-23"), factor: 1.2)]
        let (app, _) = try await app(data)
        let model = StartersModel(app: app)
        #expect(model.rows == [StartersModel.Row(id: "trigo", title: "Trigo", detail: "15 g en la nevera · refrescada el 23 sept")])
    }

    @Test("añadir y editar una masa madre se guarda")
    func addAndEdit() async throws {
        let (app, store) = try await app(.initial)
        let model = StartersModel(app: app)
        let id = await model.add(kind: .ryeStarter, grams: 30, lastRefreshed: try day("2026-09-29"))
        #expect(id == "centeno")
        #expect(model.rows.map(\.detail) == ["30 g en la nevera · refrescada el 29 sept"])

        await model.edit(id: "centeno", grams: 12, lastRefreshed: try day("2026-10-01"))

        let saved = try #require(await store.storage.data?.starters.first { $0.id == "centeno" })
        #expect(saved.grams == 12)
        #expect(saved.lastRefreshed == (try day("2026-10-01")))
        #expect(saved.kind == .ryeStarter)
    }

    @Test("solo se añaden masas madre (no levadura)")
    func addOnlyStarters() async throws {
        let (app, _) = try await app(.initial)
        let model = StartersModel(app: app)
        #expect(await model.add(kind: .freshYeast, grams: 30, lastRefreshed: try day("2026-09-29")) == nil)
        #expect(app.data.starters.isEmpty)
    }

    @Test("no se puede borrar la masa madre de la horneada en curso; otra, sí")
    func delete() async throws {
        let data = BreadDataStoreContract.sample
        let used = try #require(data.activeBake?.request.jar?.id)
        let (app, store) = try await app(data)
        let model = StartersModel(app: app)

        #expect(await model.delete(id: used) == false)
        #expect(app.data.starters.contains { $0.id == used })

        let other = try #require(data.starters.first { $0.id != used }?.id)
        #expect(await model.delete(id: other))
        #expect(await store.storage.data?.starters.contains { $0.id == other } == false)
    }
}

@MainActor
@Suite("Historial")
struct HistoryModelTests {
    @Test("una fila por horneada pasada, la más reciente primero: fecha, receta y la primera línea de la nota")
    func rows() async throws {
        var data = BreadDataStoreContract.sample
        let past = try #require(data.history.first)
        data.history.insert(Bake(id: "bake-0", request: past.request, plan: past.plan), at: 0)
        let (app, _) = try await app(data)
        let model = HistoryModel(app: app)
        #expect(model.rows == [
            HistoryModel.Row(id: "bake-0", date: HistoryText.date(past), recipe: "Pan de trigo con levadura fresca", note: nil),
            HistoryModel.Row(id: "bake-1", date: "3 oct", recipe: "Pan de trigo con levadura fresca", note: "Quedó bien; menos sal la próxima"),
        ])
    }

    @Test("el detalle: la nota entera y, por cada control respondido, su pregunta, previsto y real, y la respuesta")
    func detail() async throws {
        var data = BreadDataStoreContract.sample
        let past = try #require(data.history.first)
        var bake = Bake(id: "con-control", request: past.request, plan: past.plan)
        let control = try #require(bake.plan.steps.first { $0.kind == .control })
        bake = BakeEngine.answer(bake, stepID: control.id, .notYet, at: control.start).0
        bake.note = "Bien\nMás tiempo de horno"
        data.history.insert(bake, at: 0)
        let (app, _) = try await app(data)
        let model = HistoryModel(app: app)

        let detail = try #require(model.detail(id: "con-control"))
        #expect(detail.title == "Pan de trigo con levadura fresca")
        #expect(detail.subtitle == "\(HistoryText.fullDate(bake)) · \(BakeText.amount(bake.request))")
        #expect(detail.note == "Bien\nMás tiempo de horno")
        #expect(detail.controls == HistoryText.controls(bake))
        #expect(detail.controls.count == 1)
        #expect(detail.controls.first?.answer == "Todavía no")
        #expect(model.detail(id: "no-existe") == nil)
    }
}

@MainActor
@Suite("Ajustes")
struct SettingsModelTests {
    @Test("los huecos con su nombre y sus días y horas")
    func gaps() async throws {
        let (app, _) = try await app(.initial)
        let model = SettingsModel(app: app)
        #expect(model.gaps == [SettingsModel.GapRow(id: "sleep", name: "Dormir", detail: "Todos los días · 23:30 → 07:30")])
    }

    @Test("la fila de los avisos dice cómo llegan; en naranja si pueden no sonar (notificaciones o sin permiso); sin avisos, no sale")
    func reminders() async throws {
        let reminders = RecordingReminders(delivery: .alarms)
        let (withReminders, _) = try await app(.initial, reminders: reminders)
        let model = SettingsModel(app: withReminders)
        #expect(model.remindersSummary == nil)
        await model.refreshReminders()
        #expect(model.remindersSummary == "Alarmas: suenan también en silencio")
        #expect(!model.remindersWarn)

        reminders.currentDelivery = .notifications
        await model.refreshReminders()
        #expect(model.remindersSummary == "Notificaciones: con el iPhone en silencio no suenan. Toca para permitir las alarmas")
        #expect(model.remindersWarn)

        reminders.currentDelivery = .off
        await model.refreshReminders()
        #expect(model.remindersSummary == "Sin permiso: no avisan. Toca para permitirlos")
        #expect(model.remindersWarn)

        reminders.currentDelivery = nil
        await model.refreshReminders()
        #expect(model.remindersSummary == nil)
        #expect(!model.remindersWarn)

        let (demo, _) = try await app(.initial)
        let demoModel = SettingsModel(app: demo)
        await demoModel.refreshReminders()
        #expect(demoModel.remindersSummary == nil)
    }

    @Test("la pantalla principal resume cada pantalla en su fila, y cambia con lo que se guarda")
    func summaries() async throws {
        let (app, _) = try await app(.initial)
        let model = SettingsModel(app: app)
        #expect(model.gapsSummary == "Dormir")
        #expect(model.temperaturesSummary == "21 / 19 °C · horno 27 °C")
        #expect(model.equipmentSummary == "2 sueltos · 1 olla · 2 moldes de 20 cm")
        await model.addGap(name: "Trabajo", gap: Gap(weekdays: [1, 2, 3, 4, 5], start: TimeOfDay(hour: 9, minute: 0),
                                                     end: TimeOfDay(hour: 17, minute: 0)))
        await model.setPots(0)
        #expect(model.gapsSummary == "2 huecos")
        #expect(model.equipmentSummary == "2 sueltos · 2 moldes de 20 cm")
    }

    @Test("un hueco nuevo se guarda; se puede editar y borrar")
    func addEditDeleteGap() async throws {
        let (app, store) = try await app(.initial)
        let model = SettingsModel(app: app)
        let work = Gap(weekdays: [1, 2, 3, 4, 5], start: TimeOfDay(hour: 9, minute: 0), end: TimeOfDay(hour: 17, minute: 0))

        let id = await model.addGap(name: "Trabajo", gap: work)

        #expect(await store.storage.data?.settings.gaps.last == NamedGap(id: id, name: "Trabajo", gap: work))
        #expect(model.gaps.map(\.name) == ["Dormir", "Trabajo"])

        let gym = Gap(weekdays: [2, 4], start: TimeOfDay(hour: 19, minute: 0), end: TimeOfDay(hour: 20, minute: 30))
        await model.editGap(id: id, name: "Gimnasio", gap: gym)
        #expect(await store.storage.data?.settings.gaps.last == NamedGap(id: id, name: "Gimnasio", gap: gym))

        await model.deleteGap(id: id)
        #expect(await store.storage.data?.settings.gaps.map(\.id) == ["sleep"])
    }

    @Test("los ids de los huecos nuevos no se repiten")
    func uniqueGapIDs() async throws {
        let (app, _) = try await app(.initial)
        let model = SettingsModel(app: app)
        let gap = Gap(weekdays: [6], start: TimeOfDay(hour: 10, minute: 0), end: TimeOfDay(hour: 11, minute: 0))
        let first = await model.addGap(name: "A", gap: gap)
        let second = await model.addGap(name: "B", gap: gap)
        #expect(first != second)
        #expect(first != "sleep" && second != "sleep")
    }

    @Test("la casa por defecto, el horno con luz, las ollas y los moldes se guardan")
    func homeAndEquipment() async throws {
        let (app, store) = try await app(.initial)
        let model = SettingsModel(app: app)
        #expect(model.home == Home(day: 21, night: 19, ovenLight: 27))
        #expect(model.loose == 2)
        #expect(model.pots == 1)
        #expect(model.moldCount == 2)
        #expect(model.moldCentimeters == 20)

        await model.setHome(day: 23, night: 18)
        await model.setOvenLight(29)
        await model.setPots(2)
        await model.setMolds(count: 3, centimeters: 22)

        let settings = try #require(await store.storage.data?.settings)
        #expect(settings.home == Home(day: 23, night: 18, ovenLight: 29))
        #expect(settings.equipment == Equipment(pots: 2, molds: [22, 22, 22]))
        #expect(model.moldCount == 3)
        #expect(model.moldCentimeters == 22)
    }

    @Test("ni ollas ni moldes por debajo de cero")
    func noNegativeEquipment() async throws {
        let (app, _) = try await app(.initial)
        let model = SettingsModel(app: app)
        await model.setPots(-1)
        await model.setMolds(count: -2, centimeters: 20)
        #expect(app.data.settings.equipment == Equipment(pots: 0, molds: []))
    }

    @Test("los panes sueltos a la vez se guardan, como poco 1, y cambiar ollas o moldes no los toca")
    func looseAtOnce() async throws {
        let (app, store) = try await app(.initial)
        let model = SettingsModel(app: app)
        await model.setLoose(3)
        await model.setPots(2)
        await model.setMolds(count: 1, centimeters: 20)
        #expect(model.loose == 3)
        #expect(try #require(await store.storage.data?.settings.equipment) == Equipment(pots: 2, molds: [20], loose: 3))
        await model.setLoose(0)
        #expect(model.loose == 1)
    }
}

@MainActor
@Suite("Guía")
struct GuideModelTests {
    @Test("las secciones en el orden de la guía, con sus entradas; una entrada por su id")
    func sections() async throws {
        let guide = try GuideCatalog.all()
        let (app, _) = try await app(.initial, guide: guide)
        let model = GuideModel(app: app)
        #expect(model.sections.map(\.title) == ["Términos", "Ideas", "Después del horno"])
        for section in model.sections {
            #expect(section.entries == guide.filter { $0.section == section.title })
        }
        #expect(model.entry(id: "agua-templada")?.title == guide.first { $0.id == "agua-templada" }?.title)
        #expect(model.entry(id: "no-existe") == nil)
    }
}
