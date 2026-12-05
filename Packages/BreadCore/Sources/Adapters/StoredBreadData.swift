import Application
import Foundation

/// Por qué no se puede leer el fichero local.
public enum StoredFormatError: Error, Hashable {
    case unsupportedVersion(Int)
}

/// El formato de los datos guardados, `{"version": 1, "data": …}`: el del fichero del iPhone y el de
/// la copia en GitHub, que es el mismo (así un fichero vale para los dos).
enum StoredBreadData {
    static let currentVersion = 1

    private struct Header: Decodable {
        let version: Int
    }

    private struct Envelope: Codable {
        let version: Int
        let data: BreadData
    }

    static func decode(_ contents: Data) throws -> BreadData {
        let decoder = JSONDecoder()
        let header = try decoder.decode(Header.self, from: contents)
        guard header.version == currentVersion else { throw StoredFormatError.unsupportedVersion(header.version) }
        return try decoder.decode(Envelope.self, from: contents).data
    }

    static func encode(_ data: BreadData) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(Envelope(version: currentVersion, data: data))
    }
}
