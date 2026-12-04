import Application
import Foundation

/// Por qué no se puede leer el fichero local.
public enum StoredFormatError: Error, Hashable {
    case unsupportedVersion(Int)
}

/// Los datos de la app en un fichero JSON (`{"version": 1, "data": …}`), en Application Support:
/// se conserva al reinstalar encima. Se leen y guardan enteros; la escritura es atómica.
public struct JSONFileBreadDataStore: BreadDataStore {
    static let currentVersion = 1

    private struct Header: Decodable {
        let version: Int
    }

    private struct Envelope: Codable {
        let version: Int
        let data: BreadData
    }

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
        let decoder = JSONDecoder()
        let header = try decoder.decode(Header.self, from: contents)
        guard header.version == Self.currentVersion else { throw StoredFormatError.unsupportedVersion(header.version) }
        return try decoder.decode(Envelope.self, from: contents).data
    }

    public func save(_ data: BreadData) async throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try JSONFile.write(encoder.encode(Envelope(version: Self.currentVersion, data: data)), to: file)
    }
}
