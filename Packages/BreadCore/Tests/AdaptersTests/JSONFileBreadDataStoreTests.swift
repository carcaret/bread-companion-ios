import Adapters
import Application
import BreadCoreTesting
import Foundation
import Testing

@Suite("Datos en fichero JSON")
struct JSONFileBreadDataStoreTests {
    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("datos/bread-data.json")
    }

    private func write(_ text: String, to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    @Test(arguments: BreadDataStoreContract.allCases)
    func jsonFileContract(_ check: BreadDataStoreContract) async throws {
        let file = temporaryFile()
        let broken = temporaryFile()
        try write("{ no es json", to: broken)
        try await check.verify(
            makeStore: { JSONFileBreadDataStore(file: file) },
            makeUnreadable: { JSONFileBreadDataStore(file: broken) })
    }

    @Test("un fichero ilegible lanza error al leer y no se toca")
    func unreadableIsNotTouched() async throws {
        let file = temporaryFile()
        try write("{ no es json", to: file)
        let before = try Data(contentsOf: file)
        await #expect(throws: (any Error).self) { try await JSONFileBreadDataStore(file: file).load() }
        #expect(try Data(contentsOf: file) == before)
    }

    @Test("una versión distinta de 1 es un error")
    func unknownVersion() async throws {
        let file = temporaryFile()
        try await JSONFileBreadDataStore(file: file).save(.initial)
        let text = try String(contentsOf: file, encoding: .utf8).replacingOccurrences(of: "\"version\" : 1", with: "\"version\" : 99")
        try write(text, to: file)
        await #expect(throws: StoredFormatError.unsupportedVersion(99)) { try await JSONFileBreadDataStore(file: file).load() }
    }

    @Test("el formato guardado envuelve los datos con su versión y es legible")
    func readableFormat() async throws {
        let file = temporaryFile()
        try await JSONFileBreadDataStore(file: file).save(BreadDataStoreContract.sample)
        let text = try String(contentsOf: file, encoding: .utf8)
        #expect(text.contains("\"version\" : 1"))
        #expect(text.contains("\"data\" :"))
        #expect(text.contains("\"name\" : \"Dormir\""))
    }

    @Test("crea la carpeta si no existe")
    func createsDirectory() async throws {
        let file = temporaryFile()
        try await JSONFileBreadDataStore(file: file).save(.initial)
        #expect(FileManager.default.fileExists(atPath: file.path))
    }
}
