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
    private let clock: any Clock

    init(demo: DemoEnvironment = DemoEnvironment()) {
        let recipes = Self.bundled("las recetas", RecipeCatalog.all)
        let clock: any Clock = demo.isDemo ? demo.clock : SystemClock(timeZone: .autoupdatingCurrent)
        self.clock = clock
        model = AppModel(
            store: demo.isDemo ? demo.store(recipes: recipes) : Self.store(),
            clock: clock,
            // En la demo no se programan avisos: no son del usuario, y pedirían permiso.
            reminders: demo.isDemo ? nil : UserNotificationReminders(),
            recipes: recipes,
            guide: Self.bundled("la guía", GuideCatalog.all)
        )
        // El portapapeles también en la demo: los tests de interfaz miran lo copiado.
        today = TodayModel(app: model, clock: clock, clipboard: PasteboardClipboard())
        starters = StartersModel(app: model)
        history = HistoryModel(app: model)
        guide = GuideModel(app: model)
        settings = SettingsModel(app: model)
    }

    /// «Nuevo plan», nuevo cada vez que se abre: el borrador por defecto parte de ese momento.
    func newPlan() -> NewPlanModel {
        NewPlanModel(app: model, clock: clock)
    }

    /// Application Support del iPhone; en el improbable caso de que no exista, la carpeta temporal
    /// (los datos no sobrevivirían, pero la app arranca).
    private static func store() -> any BreadDataStore {
        (try? JSONFileBreadDataStore.applicationSupport())
            ?? JSONFileBreadDataStore(file: FileManager.default.temporaryDirectory.appendingPathComponent("bread-data.json"))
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
