import Application
import Foundation

/// La configuración de la copia en GitHub en un JSON junto a los datos
/// (`Application Support/BreadCompanion/sync.json`). El token no va aquí: va al Llavero.
public struct JSONFileSyncSettingsStore: SyncSettingsStore {
    /// El formato del fichero, propio del adaptador: así cambiar el modelo no rompe lo que ya está
    /// guardado.
    private struct Stored: Codable {
        struct Location: Codable {
            var repository: String
            var branch: String
            var path: String
        }

        var location: Location?
        var hasPendingUpload: Bool
        /// Lo que se añadió después: un `sync.json` sin ellos se lee sin versión ni conflicto.
        var version: String?
        var hasConflict: Bool?
        /// Desde el 2026-12-23; sin ellas, ninguna.
        var sentVersions: [String]?
    }

    private let file: URL

    public init(file: URL) {
        self.file = file
    }

    /// `Application Support/BreadCompanion/sync.json` del usuario.
    public static func applicationSupport() throws -> JSONFileSyncSettingsStore {
        JSONFileSyncSettingsStore(file: try JSONFile.applicationSupport("sync.json"))
    }

    public func load() async throws -> SyncSettings {
        guard let contents = try JSONFile.read(file) else { return SyncSettings() }
        let stored = try JSONDecoder().decode(Stored.self, from: contents)
        let location = stored.location.map { SyncLocation(repository: $0.repository, branch: $0.branch, path: $0.path) }
        return SyncSettings(location: location, hasPendingUpload: stored.hasPendingUpload, version: stored.version.map(RemoteVersion.init),
                            hasConflict: stored.hasConflict ?? false, sentVersions: (stored.sentVersions ?? []).map(RemoteVersion.init))
    }

    public func save(_ settings: SyncSettings) async throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let location = settings.location.map { Stored.Location(repository: $0.repository, branch: $0.branch, path: $0.path) }
        let stored = Stored(location: location, hasPendingUpload: settings.hasPendingUpload, version: settings.version?.rawValue,
                            hasConflict: settings.hasConflict, sentVersions: settings.sentVersions.map(\.rawValue))
        try JSONFile.write(encoder.encode(stored), to: file)
    }
}
