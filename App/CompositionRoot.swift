import Adapters
import AppleAdapters
import Application
import Domain
import Foundation
import RecipeCatalog
import ViewModels

/// Raíz de composición: el único sitio de la app que conoce los adaptadores concretos y los
/// conecta con los modelos. Las vistas reciben lo que necesitan desde aquí.
@MainActor
struct CompositionRoot {
    let model: AppModel
    let today: TodayModel
    let starters: StartersModel
    let history: HistoryModel
    let guide: GuideModel
    let settings: SettingsModel
    /// La copia en GitHub (la sección de Ajustes y lo que se hace solo al arrancar, al volver a la
    /// app, al volver la red y al salir).
    let sync: SyncModel
    /// Home Assistant: la sección de Ajustes (el aviso y el termómetro los usan la app y «Hoy»).
    let homeAssistant: HomeAssistantModel
    /// En la demo, la red no cuenta: no hay GitHub de verdad.
    private let isDemo: Bool
    /// La zona de las fechas y horas de las pantallas (los selectores de «Nuevo plan»): la del
    /// iPhone, con sus cambios de hora; en la demo, la diferencia fija de su reloj.
    let timeZone: TimeZone
    private let clock: any Clock
    /// El delegado que enseña los avisos con la app abierta; se guarda aquí porque el centro de
    /// notificaciones no lo retiene. En la demo no hay avisos.
    private let reminderPresenter: ForegroundReminderPresenter?

    init(demo: DemoEnvironment = DemoEnvironment()) {
        let recipes = Self.bundled("las recetas", RecipeCatalog.all)
        let clock: any Clock = demo.isDemo ? demo.clock : SystemClock(timeZone: .autoupdatingCurrent)
        self.clock = clock
        reminderPresenter = demo.isDemo ? nil : ForegroundReminderPresenter()
        timeZone = demo.isDemo ? TimeZone(secondsFromGMT: DemoData.now.utcOffsetSeconds) ?? .autoupdatingCurrent : .autoupdatingCurrent
        isDemo = demo.isDemo
        let repository = BreadRepository(
            store: demo.isDemo ? demo.store(recipes: recipes) : Self.store(),
            // En la demo, una copia que nunca sale del iPhone ni toca el Llavero.
            sync: demo.isDemo ? demo.sync(recipes: recipes) : Self.sync(),
            clock: clock)
        // En la demo, un Home Assistant en memoria que nunca sale del iPhone ni toca el Llavero.
        let thermostat = demo.isDemo ? DemoHomeAssistant.thermostat() : Self.thermostat()
        model = AppModel(
            repository: repository,
            clock: clock,
            // En la demo no se programan avisos: no son del usuario, y pedirían permiso.
            // Alarmas de verdad; si no hay permiso para ellas, notificaciones normales.
            reminders: demo.isDemo ? nil : AlarmReminders(fallback: UserNotificationReminders()),
            // La actividad en directo de la pantalla de bloqueo; en la demo no, como los avisos.
            activity: demo.isDemo ? nil : LiveBakeActivity(),
            thermostat: thermostat,
            recipes: recipes,
            guide: Self.bundled("la guía", GuideCatalog.all)
        )
        // El portapapeles también en la demo; si un test de interfaz lo pide, lo copiado va además a
        // un fichero, donde lo mira (`LaunchEnvironment.copiedTextFile`).
        let clipboard = PasteboardClipboard()
        today = TodayModel(app: model, clock: clock,
                           clipboard: demo.copiedTextFile.map { DemoClipboard(system: clipboard, file: $0) } ?? clipboard,
                           thermostat: thermostat)
        starters = StartersModel(app: model)
        history = HistoryModel(app: model)
        guide = GuideModel(app: model)
        settings = SettingsModel(app: model)
        sync = SyncModel(app: model)
        homeAssistant = HomeAssistantModel(thermostat: thermostat)
    }

    /// Cada vez que vuelve la red (en la demo, nunca).
    func reconnections() -> AsyncStream<Void> {
        isDemo ? AsyncStream { $0.finish() } : ConnectivityMonitor.reconnections()
    }

    /// «Nuevo plan», nuevo cada vez que se abre: el borrador por defecto parte de ese momento.
    func newPlan() -> NewPlanModel {
        NewPlanModel(app: model, clock: clock)
    }

    /// El día de hoy en el iPhone (en la demo, el de su reloj).
    func currentDay() -> LocalDate {
        clock.now().localDate
    }

    /// El fichero de Application Support del iPhone. Si no se puede ni saber dónde está, nada de
    /// guardar en otro sitio en silencio (se perdería al cerrar): la app enseña el error de los datos.
    private static func store() -> any BreadDataStore {
        do {
            return try JSONFileBreadDataStore.applicationSupport()
        } catch {
            return UnavailableStore(error: error)
        }
    }

    /// La copia en GitHub: `sync.json` al lado de los datos, el token en el Llavero y la API de
    /// GitHub. Si no se sabe dónde va `sync.json`, como con los datos: la app enseña el error.
    private static func sync() -> SyncServices {
        let settings: any SyncSettingsStore
        do {
            settings = try JSONFileSyncSettingsStore.applicationSupport()
        } catch {
            settings = UnavailableSyncSettings(error: error)
        }
        return SyncServices(settings: settings, credentials: KeychainCredentialStore(), remote: GitHubBreadDataSource(),
                            background: UIKitBackgroundActivity())
    }

    /// Home Assistant: `home-assistant.json` al lado de los datos, el token en el Llavero (aparte del
    /// de GitHub) y su API REST. Si no se sabe dónde va el fichero, sin configurar: el pan no lo necesita.
    private static func thermostat() -> OvenThermostat {
        let settings: any HomeAssistantSettingsStore
        do {
            settings = try JSONFileHomeAssistantSettingsStore.applicationSupport()
        } catch {
            settings = UnavailableHomeAssistantSettings(error: error)
        }
        return OvenThermostat(settings: settings, credentials: KeychainCredentialStore(service: "com.carcaret.breadcompanion.homeassistant"),
                              home: HomeAssistantREST())
    }

    /// Una configuración de Home Assistant que no se puede usar: leer y guardar fallan con el error de por qué.
    private struct UnavailableHomeAssistantSettings: HomeAssistantSettingsStore {
        let error: any Error

        func load() async throws -> HomeAssistantSettings { throw error }

        func save(_ settings: HomeAssistantSettings) async throws { throw error }
    }

    /// Una configuración de la copia que no se puede usar: leer y guardar fallan con el error de por qué.
    private struct UnavailableSyncSettings: SyncSettingsStore {
        let error: any Error

        func load() async throws -> SyncSettings { throw error }

        func save(_ settings: SyncSettings) async throws { throw error }
    }

    /// Un almacén que no se puede usar: leer y guardar fallan con el error de por qué.
    private struct UnavailableStore: BreadDataStore {
        let error: any Error

        func load() async throws -> BreadData? { throw error }

        func save(_ data: BreadData) async throws { throw error }
    }

    /// Las recetas y la guía van dentro de la app (y sus tests comprueban que se leen): si no se
    /// pueden leer, la app está mal hecha.
    private static func bundled<T>(_ what: String, _ load: () throws -> [T]) -> [T] {
        do {
            return try load()
        } catch {
            preconditionFailure("No se pudo leer \(what) de la app: \(error)")
        }
    }
}
