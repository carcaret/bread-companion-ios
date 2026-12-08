import Application
import Foundation

/// La configuración de Home Assistant en un JSON junto a los datos
/// (`Application Support/BreadCompanion/home-assistant.json`). El token no va aquí: va al Llavero.
public struct JSONFileHomeAssistantSettingsStore: HomeAssistantSettingsStore {
    /// El formato del fichero, propio del adaptador: así cambiar el modelo no rompe lo que ya está
    /// guardado.
    private struct Stored: Codable {
        struct Connection: Codable {
            var url: String
            var thermometer: String
            var alert: String
        }

        var connection: Connection?
        var armedCelsius: Double?
    }

    private let file: URL

    public init(file: URL) {
        self.file = file
    }

    /// `Application Support/BreadCompanion/home-assistant.json` del usuario.
    public static func applicationSupport() throws -> JSONFileHomeAssistantSettingsStore {
        JSONFileHomeAssistantSettingsStore(file: try JSONFile.applicationSupport("home-assistant.json"))
    }

    public func load() async throws -> HomeAssistantSettings {
        guard let contents = try JSONFile.read(file) else { return HomeAssistantSettings() }
        let stored = try JSONDecoder().decode(Stored.self, from: contents)
        let connection = stored.connection.map { HomeAssistantConnection(url: $0.url, thermometer: $0.thermometer, alert: $0.alert) }
        return HomeAssistantSettings(connection: connection, armedCelsius: stored.armedCelsius)
    }

    public func save(_ settings: HomeAssistantSettings) async throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let connection = settings.connection.map { Stored.Connection(url: $0.url, thermometer: $0.thermometer, alert: $0.alert) }
        try JSONFile.write(encoder.encode(Stored(connection: connection, armedCelsius: settings.armedCelsius)), to: file)
    }
}
