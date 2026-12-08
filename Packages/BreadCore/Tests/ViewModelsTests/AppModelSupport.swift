import Application
import BreadCoreTesting
import Domain
import RecipeCatalog
import ViewModels

extension AppModel {
    /// La app sobre ese almacén, sin GitHub configurado: lo de los tests que no son de la
    /// sincronización.
    convenience init(store: any BreadDataStore, clock: any Clock, reminders: (any Reminders)?, activity: (any BakeActivity)? = nil,
                     thermostat: OvenThermostat? = nil, recipes: [Recipe], guide: [GuideEntry]) {
        let sync = SyncServices(settings: InMemorySyncSettingsStore(), credentials: InMemoryCredentialStore(), remote: InMemoryRemote(),
                                background: RecordingBackgroundActivity())
        self.init(repository: BreadRepository(store: store, sync: sync, clock: clock), clock: clock, reminders: reminders, activity: activity,
                  thermostat: thermostat, recipes: recipes, guide: guide)
    }
}

/// La app y la sincronización sobre el arnés, ya arrancadas, con el reloj de `SyncFixtures`.
@MainActor
func syncModels(_ harness: SyncHarness, repository: BreadRepository? = nil, activity: RecordingBakeActivity? = nil)
    async throws -> (AppModel, SyncModel) {
    let app = AppModel(repository: repository ?? harness.repository(), clock: FixedClock(now: SyncFixtures.now), reminders: nil,
                       activity: activity, recipes: try RecipeCatalog.all(), guide: [])
    let sync = SyncModel(app: app)
    await app.start()
    await sync.load()
    return (app, sync)
}
