import Application
import Domain
import Observation

/// Estado de la app: los datos del usuario, cargados al arrancar. Es la única puerta a los datos: las
/// pantallas los leen de aquí y le pasan sus cambios, que se ven al momento y se guardan (y se copian
/// en GitHub: `BreadRepository`), y la copia en GitHub (`SyncModel`) trae por aquí lo de GitHub.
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

    /// Los datos guardados y su copia en GitHub. Solo se le habla dentro de `serialized`.
    private let repository: BreadRepository
    private let clock: any Clock
    /// Los avisos del iPhone; sin ellos (la demo, los tests), no se programan.
    private let reminders: (any Reminders)?
    private let activity: (any BakeActivity)?
    /// El horno con la luz con Home Assistant; sin él (la demo, los tests), nada.
    private let thermostat: OvenThermostat?
    /// Lo último encargado a Home Assistant (el aviso y las medias). Va aparte de los guardados:
    /// la red puede tardar, y un guardado no espera por ella; cada encargo espera al anterior, así
    /// que el aviso queda como pide el último cambio.
    private var lastOvenWork: Task<Void, Never>?
    /// El último guardado (con su reprogramación de avisos) encargado. Cada uno espera al anterior:
    /// así hay un solo escritor, en orden, y en el fichero y en los avisos queda el último cambio
    /// aunque lleguen muchos seguidos (los Stepper de Ajustes lanzan uno por toque). Lo que hace la
    /// copia en GitHub con los datos (`syncing`) va en la misma cola.
    private var lastWrite: Task<Void, Never>?
    /// Cuenta los cambios de las pantallas: lo de GitHub no sustituye a lo que se ve si alguien ha
    /// cambiado algo mientras se preguntaba.
    private var revision = 0

    public init(repository: BreadRepository, clock: any Clock, reminders: (any Reminders)?, activity: (any BakeActivity)? = nil,
                thermostat: OvenThermostat? = nil, recipes: [Recipe], guide: [GuideEntry]) {
        self.repository = repository
        self.clock = clock
        self.reminders = reminders
        self.activity = activity
        self.thermostat = thermostat
        self.recipes = recipes
        self.guide = guide
    }

    /// Al arrancar: lee los datos; sin nada guardado (primer arranque), los iniciales. Si ya se
    /// leyeron, no hace nada.
    public func start() async {
        guard !isLoaded else { return }
        do {
            data = try await repository.start()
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
        revision += 1
        await serialized { [self] in
            do {
                try await repository.update(newData)
                saveError = nil
            } catch {
                saveError = String(describing: error)
            }
            await reschedule(for: newData)
        }
    }

    /// Cómo llegan los avisos de la horneada; `nil` si no hay avisos (la demo) o aún no se sabe.
    public func reminderDelivery() async -> ReminderDelivery? {
        await reminders?.delivery()
    }

    /// Al volver a la app: el aviso del horno con la luz y las medias que falten, por si antes no
    /// había conexión con Home Assistant. Espera a que acabe.
    public func refreshOven() async {
        guard isLoaded, loadError == nil else { return }
        followOven(data)
        await ovenSettled()
    }

    /// Espera a que acabe lo encargado a Home Assistant, también lo que encarguen las medias que se
    /// guardan por el camino.
    func ovenSettled() async {
        while let work = lastOvenWork {
            await work.value
            if lastOvenWork == work { return }
        }
    }

    /// Cierra el aviso de que el último cambio no se pudo guardar.
    public func dismissSaveError() {
        saveError = nil
    }

    /// Lo que pasa en la copia en GitHub sin que nadie lo pida (para `SyncModel`, su único oyente).
    var syncEvents: AsyncStream<SyncEvent> { repository.events }

    /// Una operación de la copia en GitHub (`SyncModel`) que puede traer los datos de GitHub: la
    /// operación y los datos que trae, si los trae. Va en la cola de los guardados, detrás de los
    /// cambios ya encargados: así llegan antes al repositorio, que los sube en vez de pisarlos. Lo
    /// que trae pasa a ser lo que se ve (con sus avisos y su actividad) si nadie ha cambiado nada
    /// mientras tanto; si alguien lo ha hecho, manda lo suyo, que se guarda detrás y queda por subir.
    /// Devuelve el resultado de la operación y si se aplicó lo de GitHub.
    func syncing<Value: Sendable>(_ operation: @escaping @Sendable (BreadRepository) async -> (Value, BreadData?)) async
        -> (value: Value, applied: Bool) {
        let before = revision
        return await serialized { [self] in
            let (value, remote) = await operation(repository)
            guard let remote, revision == before else { return (value, false) }
            data = remote
            loadError = nil
            isLoaded = true
            await reschedule(for: remote)
            return (value, true)
        }
    }

    /// Hace `work` cuando termine lo encargado antes, y espera a que acabe.
    private func serialized<Value: Sendable>(_ work: @escaping @MainActor @Sendable () async -> Value) async -> Value {
        let previous = lastWrite
        let task = Task { @MainActor in
            await previous?.value
            return await work()
        }
        lastWrite = Task { _ = await task.value }
        return await task.value
    }

    /// Sustituye los avisos por los de la horneada en curso de esos datos desde ahora y pone al día
    /// la actividad en directo; sin horneada, quita los dos.
    private func reschedule(for data: BreadData) async {
        if let reminders {
            let planned = data.activeBake.map { ReminderPlanner.reminders(for: $0, now: clock.now()) } ?? []
            await reminders.replace(with: planned)
        }
        await activity?.show(BakeStatusPlanner.status(for: data.activeBake))
        followOven(data)
    }

    /// Encarga a Home Assistant poner o quitar el aviso del horno con la luz según la horneada de
    /// esos datos (`OvenThermostat.follow`) y medir las esperas que han salido del horno; las medias
    /// se guardan como un cambio más (que vuelve a pasar por aquí y ya no encuentra nada que medir).
    private func followOven(_ data: BreadData) {
        guard let thermostat else { return }
        let previous = lastOvenWork
        let clock = clock
        lastOvenWork = Task { @MainActor [weak self] in
            await previous?.value
            await thermostat.follow(data.activeBake)
            let measured = await thermostat.measure(data, now: clock.now())
            guard !measured.isEmpty, let self else { return }
            await update { data in
                for measurement in measured { data.recordOvenLight(measurement) }
            }
        }
    }
}
