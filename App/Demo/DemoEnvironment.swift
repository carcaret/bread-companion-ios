import Adapters
import Application
import Domain
import Foundation

/// Lo que cambia al arrancar para las capturas y los tests de interfaz (`LaunchArgument`): el reloj
/// parado y los datos de ejemplo en una carpeta temporal nueva, sin tocar los datos de verdad.
/// Nunca se usa en el iPhone. Lo usa solo `CompositionRoot`.
struct DemoEnvironment {
    let isDemo: Bool
    let isDataUnreadable: Bool
    let isDataEmpty: Bool
    let isSaveFailing: Bool
    let isGitHubConflicted: Bool
    /// En la demo, el fichero donde escribir también lo que se copia, si el test lo pide.
    let copiedTextFile: URL?

    init(arguments: [String] = ProcessInfo.processInfo.arguments,
         environment: [String: String] = ProcessInfo.processInfo.environment) {
        isDemo = LaunchArgument.demo.isPresent(in: arguments)
        isDataUnreadable = LaunchArgument.unreadableData.isPresent(in: arguments)
        isDataEmpty = LaunchArgument.emptyData.isPresent(in: arguments)
        isSaveFailing = LaunchArgument.saveFails.isPresent(in: arguments)
        isGitHubConflicted = LaunchArgument.githubConflict.isPresent(in: arguments)
        copiedTextFile = isDemo ? environment[LaunchEnvironment.copiedTextFile].map { URL(fileURLWithPath: $0) } : nil
    }

    /// El reloj de la demo, parado en `DemoData.now`.
    var clock: any Clock { FixedClock(instant: DemoData.now) }

    /// La copia en GitHub de la demo, que nunca sale del iPhone (`DemoSync`). Con
    /// `-github-conflicto`, GitHub tiene los datos de ejemplo sin el historial.
    func sync(recipes: [Recipe]) -> SyncServices {
        var remote: BreadData?
        if isGitHubConflicted {
            remote = DemoData.make(recipes: recipes)
            remote?.history = []
        }
        return DemoSync.services(conflict: remote)
    }

    /// Un fichero nuevo en una carpeta temporal con los datos de ejemplo; con `-sin-datos`, sin
    /// nada (el primer arranque); con `-datos-ilegibles`, estropeado (la pantalla de error); con
    /// `-guardar-falla`, ningún cambio se guarda (el aviso «No se pudo guardar»).
    func store(recipes: [Recipe]) -> any BreadDataStore {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("demo-\(UUID().uuidString)")
            .appendingPathComponent("bread-data.json")
        let store = JSONFileBreadDataStore(file: file)
        if isDataUnreadable {
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Data("esto no es un bread-data.json".utf8).write(to: file)
            return store
        }
        return DemoStore(file: store, seed: isDataEmpty ? nil : DemoData.make(recipes: recipes), failsSaving: isSaveFailing)
    }
}

/// El fichero de la demo, con los datos de ejemplo guardados en él justo antes de la primera
/// lectura: así se guardan con el mismo formato que los de verdad, y lo que cambie la demo se
/// guarda encima.
actor DemoStore: BreadDataStore {
    private let file: JSONFileBreadDataStore
    private var seed: BreadData?
    private let failsSaving: Bool

    init(file: JSONFileBreadDataStore, seed: BreadData?, failsSaving: Bool) {
        self.file = file
        self.seed = seed
        self.failsSaving = failsSaving
    }

    func load() async throws -> BreadData? {
        if let seed {
            try await file.save(seed)
            self.seed = nil
        }
        return try await file.load()
    }

    func save(_ data: BreadData) async throws {
        if failsSaving { throw SaveFailure() }
        seed = nil
        try await file.save(data)
    }
}

/// El error de guardar con `-guardar-falla`.
private struct SaveFailure: Error, CustomStringConvertible {
    var description: String { "La demo no guarda nada." }
}
