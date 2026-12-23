import Adapters
import Application
import BreadCoreTesting
import Foundation
import Testing

@Suite("Configuración de la copia en GitHub en fichero JSON")
struct JSONFileSyncSettingsStoreTests {
    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true).appendingPathComponent("sync.json")
    }

    @Test(arguments: SyncSettingsStoreContract.allCases)
    func contract(_ check: SyncSettingsStoreContract) async throws {
        try await check.verify(makeStores: {
            let file = temporaryFile()
            return { JSONFileSyncSettingsStore(file: file) }
        })
    }

    @Test("el token no se guarda en el fichero")
    func noToken() async throws {
        let file = temporaryFile()
        try await JSONFileSyncSettingsStore(file: file).save(SyncSettings(location: SyncLocation(repository: "u/r"), hasPendingUpload: true))
        let text = try String(contentsOf: file, encoding: .utf8)
        #expect(text.contains("u/r"))
        #expect(!text.lowercased().contains("token"))
    }

    // El formato es del adaptador, no de SyncLocation: renombrar un campo del modelo no puede romper
    // el fichero que ya tiene el iPhone.
    @Test("lee el formato del sync.json, también los de antes de recordar la versión, el conflicto y las versiones enviadas")
    func existingFormat() async throws {
        let file = temporaryFile()
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"hasPendingUpload":true,"location":{"branch":"master","path":"datos/bread-data.json","repository":"u/r"}}"#.utf8).write(to: file)
        let settings = try await JSONFileSyncSettingsStore(file: file).load()
        #expect(settings == SyncSettings(location: SyncLocation(repository: "u/r", branch: "master", path: "datos/bread-data.json"),
                                         hasPendingUpload: true))

        try Data(#"{"hasConflict":true,"hasPendingUpload":true,"location":{"branch":"master","path":"bread-data.json","repository":"u/r"},"version":"abc"}"#.utf8)
            .write(to: file)
        #expect(try await JSONFileSyncSettingsStore(file: file).load()
            == SyncSettings(location: SyncLocation(repository: "u/r"), hasPendingUpload: true, version: RemoteVersion("abc"), hasConflict: true))

        try Data(#"{"hasConflict":false,"hasPendingUpload":true,"location":{"branch":"master","path":"x.json","repository":"u/r"},"sentVersions":["def","ghi"],"version":"abc"}"#.utf8)
            .write(to: file)
        #expect(try await JSONFileSyncSettingsStore(file: file).load()
            == SyncSettings(location: SyncLocation(repository: "u/r", branch: "master", path: "x.json"), hasPendingUpload: true,
                            version: RemoteVersion("abc"), sentVersions: [RemoteVersion("def"), RemoteVersion("ghi")]))
    }

    @Test("un fichero estropeado da error, no una configuración vacía")
    func corrupt() async throws {
        let file = temporaryFile()
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{ no".utf8).write(to: file)
        await #expect(throws: (any Error).self) { try await JSONFileSyncSettingsStore(file: file).load() }
    }
}
