import Application
import Domain
import Observation

/// Estado de la app: los datos del usuario, cargados al arrancar. Las pantallas los leen de aquí y
/// le pasan sus cambios, que se ven al momento y se guardan.
@MainActor
@Observable
public final class AppModel {
    /// Los datos; hasta que se cargan (o si no se pueden leer), los iniciales.
    public internal(set) var data: BreadData = .initial
    /// Si los datos guardados no se pudieron leer: no se machacan (ningún cambio se guarda) y se avisa.
    public internal(set) var loadError: String?
    /// Si el último cambio no se pudo guardar.
    public internal(set) var saveError: String?
    /// Los datos se han leído bien: hasta entonces, guardar machacaría lo que no se ha leído (y la
    /// app no enseña las pantallas, que saldrían con los datos iniciales).
    public internal(set) var isLoaded = false

    /// Las recetas y la guía del catálogo.
    public let recipes: [Recipe]
    public let guide: [GuideEntry]

    private let store: any BreadDataStore
    private let clock: any Clock
    /// Los avisos del iPhone; sin ellos (la demo, los tests), no se programan.
    private let reminders: (any Reminders)?

    public init(store: any BreadDataStore, clock: any Clock, reminders: (any Reminders)?, recipes: [Recipe], guide: [GuideEntry]) {
        self.store = store
        self.clock = clock
        self.reminders = reminders
        self.recipes = recipes
        self.guide = guide
    }

    /// Al arrancar: lee los datos; sin nada guardado (primer arranque), los iniciales. Si ya se
    /// leyeron, no hace nada.
    public func start() async {
        guard !isLoaded else { return }
        do {
            data = try await store.load() ?? .initial
            loadError = nil
            isLoaded = true
        } catch {
            loadError = String(describing: error)
            return
        }
        await reschedule()
    }

    /// Un cambio de cualquier pantalla: se ve al momento, se guarda y se reprograman los avisos. Si
    /// los datos no se han podido leer (o aún no se han leído), no hace nada.
    public func update(_ change: (inout BreadData) -> Void) async {
        guard isLoaded, loadError == nil else { return }
        var newData = data
        change(&newData)
        data = newData
        do {
            try await store.save(newData)
            saveError = nil
        } catch {
            saveError = String(describing: error)
        }
        await reschedule()
    }

    /// Cierra el aviso de que el último cambio no se pudo guardar.
    public func dismissSaveError() {
        saveError = nil
    }

    /// Sustituye los avisos por los de la horneada en curso desde ahora; sin horneada, los quita.
    private func reschedule() async {
        guard let reminders else { return }
        let planned = data.activeBake.map { ReminderPlanner.reminders(for: $0, now: clock.now()) } ?? []
        await reminders.replace(with: planned)
    }
}
