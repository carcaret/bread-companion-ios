import Application
import Testing

/// Lo que cualquier `SyncSettingsStore` tiene que cumplir (ver `BreadDataStoreContract`).
public enum SyncSettingsStoreContract: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case emptyLoadsDefaults = "sin nada guardado, sin configurar y sin pendientes"
    case savedLoads = "lo guardado se lee igual en otro arranque"
    case lastSaveWins = "lo último guardado gana"
    case clearsLocation = "se puede quitar la configuración"
    case remembersVersionAndConflict = "recuerda la versión de GitHub, las enviadas sin confirmar y el conflicto abierto"

    public var testDescription: String { rawValue }

    public func verify(makeStores: () throws -> () -> any SyncSettingsStore) async throws {
        let open = try makeStores()
        let configured = SyncSettings(location: SyncLocation(repository: "u/r", branch: "master", path: "datos/bread-data.json"),
                                      hasPendingUpload: true)
        switch self {
        case .emptyLoadsDefaults:
            #expect(try await open().load() == SyncSettings())
        case .savedLoads:
            try await open().save(configured)
            #expect(try await open().load() == configured)
        case .lastSaveWins:
            let store = open()
            try await store.save(configured)
            try await store.save(SyncSettings(location: SyncLocation(repository: "otro/repo"), hasPendingUpload: false))
            #expect(try await open().load() == SyncSettings(location: SyncLocation(repository: "otro/repo"), hasPendingUpload: false))
        case .clearsLocation:
            try await open().save(configured)
            try await open().save(SyncSettings(location: nil, hasPendingUpload: true))
            #expect(try await open().load() == SyncSettings(location: nil, hasPendingUpload: true))
        case .remembersVersionAndConflict:
            let conflicted = SyncSettings(location: SyncLocation(repository: "u/r"), hasPendingUpload: true,
                                          version: RemoteVersion("sha_conocido"), hasConflict: true,
                                          sentVersions: [RemoteVersion("sha_enviado_1"), RemoteVersion("sha_enviado_2")])
            try await open().save(conflicted)
            #expect(try await open().load() == conflicted)
        }
    }
}
