import Application
import Foundation

/// Los datos de la app en un fichero JSON (`{"version": 1, "data": …}`, `StoredBreadData`), en
/// Application Support: se conserva al reinstalar encima. Se leen y guardan enteros; la escritura es
/// atómica.
public struct JSONFileBreadDataStore: BreadDataStore {
    private let file: URL

    public init(file: URL) {
        self.file = file
    }

    /// `Application Support/BreadCompanion/bread-data.json` del usuario.
    public static func applicationSupport() throws -> JSONFileBreadDataStore {
        JSONFileBreadDataStore(file: try JSONFile.applicationSupport("bread-data.json"))
    }

    public func load() async throws -> BreadData? {
        guard let contents = try JSONFile.read(file) else { return nil }
        return try StoredBreadData.decode(contents)
    }

    public func save(_ data: BreadData) async throws {
        try JSONFile.write(StoredBreadData.encode(data), to: file)
    }
}
