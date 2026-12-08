import Application
import Testing

/// Lo que cualquier `HomeAssistantSettingsStore` tiene que cumplir (ver `BreadDataStoreContract`).
public enum HomeAssistantSettingsStoreContract: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case emptyLoadsDefaults = "sin nada guardado, sin configurar y sin aviso puesto"
    case savedLoads = "lo guardado se lee igual en otro arranque"
    case lastSaveWins = "lo último guardado gana, también al quitar el aviso"

    public var testDescription: String { rawValue }

    public func verify(makeStores: () throws -> () -> any HomeAssistantSettingsStore) async throws {
        let open = try makeStores()
        let armed = HomeAssistantSettings(
            connection: HomeAssistantConnection(url: "http://casa:8123", thermometer: "sensor.horno", alert: "switch.horno_aviso"),
            armedCelsius: 27.5)
        switch self {
        case .emptyLoadsDefaults:
            #expect(try await open().load() == HomeAssistantSettings())
        case .savedLoads:
            try await open().save(armed)
            #expect(try await open().load() == armed)
        case .lastSaveWins:
            let store = open()
            try await store.save(armed)
            var disarmed = armed
            disarmed.armedCelsius = nil
            try await store.save(disarmed)
            #expect(try await open().load() == disarmed)
        }
    }
}
