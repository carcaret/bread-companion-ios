@testable import Adapters
import Application
import BreadCoreTesting
import Domain
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing

/// Imita la API REST de Home Assistant: a cada ruta, la respuesta que se le haya dado (por defecto
/// 404, como una entidad que no existe). Guarda las peticiones para comprobarlas. Nunca sale a la red.
private actor FakeHomeAssistantServer: HTTPTransport {
    private var responses: [String: (String, Int)] = [:]
    private(set) var requests: [URLRequest] = []
    private var unreachable = false

    func respond(to path: String, with body: String, status: Int = 200) {
        responses[path] = (body, status)
    }

    func goOffline() {
        unreachable = true
    }

    func send(_ request: URLRequest) async throws -> (Data, Int) {
        requests.append(request)
        if unreachable { throw URLError(.timedOut) }
        guard let path = request.url?.path, let (body, status) = responses[path] else { return (Data(#"{"message":"Entity not found."}"#.utf8), 404) }
        return (Data(body.utf8), status)
    }
}

@Suite("Home Assistant por su API REST")
struct HomeAssistantRESTTests {
    private let connection = HomeAssistantConnection(url: "http://casa:8123/")

    /// El 2026-10-02 a esa hora en UTC.
    private func at(_ hour: Int, _ minute: Int, _ second: Int = 0) -> Instant {
        Instant(secondsSinceEpoch: 1_790_899_200 + hour * 3600 + minute * 60 + second, utcOffsetSeconds: 0)
    }

    @Test("lee el termómetro, con el token, aunque la dirección lleve la barra del final")
    func temperature() async throws {
        let server = FakeHomeAssistantServer()
        await server.respond(to: "/api/states/sensor.cocina_temperatura",
                             with: #"{"entity_id":"sensor.cocina_temperatura","state":"18.8","attributes":{"unit_of_measurement":"°C"}}"#)
        #expect(try await HomeAssistantREST(transport: server).temperature(connection, token: "secreto") == 18.8)
        let request = try #require(await server.requests.first)
        #expect(request.url?.absoluteString == "http://casa:8123/api/states/sensor.cocina_temperatura")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer secreto")
        #expect(request.timeoutInterval == HomeAssistantREST.timeoutSeconds)
    }

    @Test("un termómetro sin lectura, una entidad que no existe, un token rechazado o sin red: cada uno su error")
    func errors() async throws {
        let server = FakeHomeAssistantServer()
        let home = HomeAssistantREST(transport: server)
        await server.respond(to: "/api/states/sensor.cocina_temperatura", with: #"{"state":"unavailable"}"#)
        await #expect(throws: RemoteError.invalidContent) { try await home.temperature(connection, token: "t") }
        await #expect(throws: RemoteError.notFound) {
            try await home.temperature(HomeAssistantConnection(url: "http://casa:8123", thermometer: "sensor.otro"), token: "t")
        }
        await server.respond(to: "/api/states/sensor.cocina_temperatura", with: #"{"message":"Unauthorized"}"#, status: 401)
        await #expect(throws: RemoteError.unauthorized) { try await home.temperature(connection, token: "t") }
        await #expect(throws: RemoteError.unreachable) {
            try await home.temperature(HomeAssistantConnection(url: "sin dirección"), token: "t")
        }
        await server.goOffline()
        await #expect(throws: RemoteError.unreachable) { try await home.clearAlert(connection, token: "t") }
    }

    @Test("el historial: pide ese rato en UTC y lee cada lectura (la primera, lo que marcaba al empezar)")
    func readings() async throws {
        let server = FakeHomeAssistantServer()
        // Como responde Home Assistant: la primera con todo, las demás mínimas; una sin pilas en medio.
        await server.respond(to: "/api/history/period/2026-10-02T09:30:00Z", with: """
            [[{"entity_id":"sensor.cocina_temperatura","state":"26.5","attributes":{},"last_changed":"2026-10-02T09:30:00+00:00"},\
            {"state":"unavailable","last_changed":"2026-10-02T09:45:10.123456+00:00"},\
            {"state":"27.1","last_changed":"2026-10-02T10:02:30.664626+00:00"}]]
            """)
        let readings = try await HomeAssistantREST(transport: server).readings(connection, token: "t", from: at(9, 30), to: at(11, 0))
        #expect(readings == [TemperatureReading(at: at(9, 30), celsius: 26.5), TemperatureReading(at: at(10, 2, 30), celsius: 27.1)])
        let url = try #require(await server.requests.first?.url)
        let query = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(query.contains(URLQueryItem(name: "filter_entity_id", value: "sensor.cocina_temperatura")))
        #expect(query.contains(URLQueryItem(name: "end_time", value: "2026-10-02T11:00:00Z")))
        #expect(query.contains { $0.name == "minimal_response" } && query.contains { $0.name == "no_attributes" })

        // Sin lecturas en ese rato, Home Assistant da una lista vacía.
        await server.respond(to: "/api/history/period/2026-10-02T09:30:00Z", with: "[]")
        #expect(try await HomeAssistantREST(transport: server).readings(connection, token: "t", from: at(9, 30), to: at(11, 0)).isEmpty)
    }

    @Test("pone el aviso con su acción (pidiendo la respuesta, que es lo único que da) y lo quita apagando su interruptor")
    func alert() async throws {
        let server = FakeHomeAssistantServer()
        await server.respond(to: "/api/services/aviso_temperatura/poner", with: #"{"service_response":{"aviso":"Te aviso al llegar a 27 grados."}}"#)
        await server.respond(to: "/api/services/switch/turn_off", with: "[]")
        let home = HomeAssistantREST(transport: server)
        try await home.setAlert(connection, token: "t", celsius: 27)
        try await home.clearAlert(connection, token: "t")
        let requests = await server.requests
        #expect(requests.map(\.httpMethod) == ["POST", "POST"])
        #expect(requests.first?.url?.absoluteString == "http://casa:8123/api/services/aviso_temperatura/poner?return_response")
        let bodies = requests.map { $0.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:] }
        #expect(bodies.first?["entity_id"] as? String == "switch.cocina_temperatura_aviso")
        #expect(bodies.first?["temperatura"] as? Double == 27)
        #expect(bodies.last?["entity_id"] as? String == "switch.cocina_temperatura_aviso")

        // Una entidad que no es un aviso: la acción la rechaza con un 400.
        await server.respond(to: "/api/services/aviso_temperatura/poner", with: #"{"message":"no es un aviso"}"#, status: 400)
        await #expect(throws: RemoteError.invalidContent) { try await home.setAlert(connection, token: "t", celsius: 27) }
    }

    @Test("las horas de Home Assistant, con o sin fracción de segundo, y las que le pide la app, en UTC")
    func timestamps() {
        #expect(HomeAssistantJSON.instant("2026-10-02T09:30:00+00:00") == at(9, 30))
        #expect(HomeAssistantJSON.instant("2026-10-02T09:30:00.846883+00:00") == at(9, 30))
        #expect(HomeAssistantJSON.instant("2026-10-02T11:30:00.5+02:00") == at(9, 30))
        #expect(HomeAssistantJSON.instant("ayer") == nil)
        #expect(HomeAssistantJSON.timestamp(Instant(secondsSinceEpoch: at(9, 30).secondsSinceEpoch, utcOffsetSeconds: 7200))
            == "2026-10-02T09:30:00Z")
    }
}

@Suite("Configuración de Home Assistant en fichero JSON")
struct JSONFileHomeAssistantSettingsStoreTests {
    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("home-assistant.json")
    }

    @Test(arguments: HomeAssistantSettingsStoreContract.allCases)
    func contract(_ check: HomeAssistantSettingsStoreContract) async throws {
        try await check.verify(makeStores: {
            let file = temporaryFile()
            return { JSONFileHomeAssistantSettingsStore(file: file) }
        })
    }

    @Test("el token no se guarda en el fichero")
    func noToken() async throws {
        let file = temporaryFile()
        try await JSONFileHomeAssistantSettingsStore(file: file)
            .save(HomeAssistantSettings(connection: HomeAssistantConnection(url: "http://casa:8123"), armedCelsius: 27))
        let text = try String(contentsOf: file, encoding: .utf8)
        #expect(text.contains("http://casa:8123"))
        #expect(!text.lowercased().contains("token"))
    }

    // El formato es del adaptador: renombrar un campo del modelo no puede romper el fichero del iPhone.
    @Test("lee el formato del home-assistant.json")
    func existingFormat() async throws {
        let file = temporaryFile()
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"armedCelsius":27,"connection":{"alert":"switch.a","thermometer":"sensor.t","url":"http://casa:8123"}}"#.utf8)
            .write(to: file)
        #expect(try await JSONFileHomeAssistantSettingsStore(file: file).load()
            == HomeAssistantSettings(connection: HomeAssistantConnection(url: "http://casa:8123", thermometer: "sensor.t", alert: "switch.a"),
                                     armedCelsius: 27))
    }
}
