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
    private let activity: (any BakeActivity)?
    /// El último guardado (con su reprogramación de avisos) encargado. Cada uno espera al anterior:
    /// así hay un solo escritor, en orden, y en el fichero y en los avisos queda el último cambio
    /// aunque lleguen muchos seguidos (los Stepper de Ajustes lanzan uno por toque).
    private var lastWrite: Task<Void, Never>?

    public init(store: any BreadDataStore, clock: any Clock, reminders: (any Reminders)?, activity: (any BakeActivity)? = nil,
                recipes: [Recipe], guide: [GuideEntry]) {
        self.store = store
        self.clock = clock
        self.reminders = reminders
        self.activity = activity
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
        let loaded = data
        await serialized { [self] in await reschedule(for: loaded) }
    }

    /// Un cambio de cualquier pantalla: se ve al momento, se guarda y se reprograman los avisos. Si
    /// los datos no se han podido leer (o aún no se han leído), no hace nada.
    public func update(_ change: (inout BreadData) -> Void) async {
        guard isLoaded, loadError == nil else { return }
        var newData = data
        change(&newData)
        data = newData
        await serialized { [self] in
            do {
                try await store.save(newData)
                saveError = nil
            } catch {
                saveError = String(describing: error)
            }
            await reschedule(for: newData)
        }
    }

    /// Cierra el aviso de que el último cambio no se pudo guardar.
    public func dismissSaveError() {
        saveError = nil
    }

    /// Hace `work` cuando termine lo encargado antes, y espera a que acabe.
    private func serialized(_ work: @escaping @MainActor @Sendable () async -> Void) async {
        let previous = lastWrite
        let task = Task { @MainActor in
            await previous?.value
            await work()
        }
        lastWrite = task
        await task.value
    }

    /// Sustituye los avisos por los de la horneada en curso de esos datos desde ahora y pone al día
    /// la actividad en directo; sin horneada, quita los dos.
    private func reschedule(for data: BreadData) async {
        if let reminders {
            let planned = data.activeBake.map { ReminderPlanner.reminders(for: $0, now: clock.now()) } ?? []
            await reminders.replace(with: planned)
        }
        await activity?.show(BakeStatusPlanner.status(for: data.activeBake))
    }
}
