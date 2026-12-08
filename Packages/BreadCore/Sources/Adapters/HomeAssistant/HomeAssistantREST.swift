import Application
import Domain
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Home Assistant por su API REST, con un token de acceso de larga duración: el estado del
/// termómetro (`/api/states`), su historial (`/api/history/period`) y el aviso de temperatura
/// (`aviso_temperatura.poner` y `switch.turn_off`). Lo que dicen sus respuestas lo lee
/// `HomeAssistantJSON`.
public struct HomeAssistantREST: HomeAssistant {
    /// Home Assistant está en casa: si no contesta en este rato, no está a tiro (fuera de casa sin la
    /// VPN), y la app no se queda esperando.
    static let timeoutSeconds: TimeInterval = 10

    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport = URLSessionTransport()) {
        self.transport = transport
    }

    public func temperature(_ connection: HomeAssistantConnection, token: String) async throws(RemoteError) -> Double {
        let body = try await send(try request(connection, path: "/api/states/\(connection.thermometer)", token: token))
        guard let celsius = HomeAssistantJSON.celsius(state: body) else { throw .invalidContent }
        return celsius
    }

    public func readings(_ connection: HomeAssistantConnection, token: String, from: Instant, to: Instant)
        async throws(RemoteError) -> [TemperatureReading] {
        let query = [URLQueryItem(name: "filter_entity_id", value: connection.thermometer),
                     URLQueryItem(name: "end_time", value: HomeAssistantJSON.timestamp(to)),
                     URLQueryItem(name: "minimal_response", value: nil), URLQueryItem(name: "no_attributes", value: nil)]
        let path = "/api/history/period/\(HomeAssistantJSON.timestamp(from))"
        let body = try await send(try request(connection, path: path, query: query, token: token))
        guard let readings = HomeAssistantJSON.readings(history: body) else { throw .invalidContent }
        return readings
    }

    public func setAlert(_ connection: HomeAssistantConnection, token: String, celsius: Double) async throws(RemoteError) {
        // La acción solo responde con datos (la frase para Siri): sin `return_response`, Home
        // Assistant la rechaza.
        var request = try request(connection, path: "/api/services/aviso_temperatura/poner",
                                  query: [URLQueryItem(name: "return_response", value: nil)], token: token)
        request.httpMethod = "POST"
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["entity_id": connection.alert, "temperatura": celsius])
        _ = try await send(request)
    }

    public func clearAlert(_ connection: HomeAssistantConnection, token: String) async throws(RemoteError) {
        var request = try request(connection, path: "/api/services/switch/turn_off", token: token)
        request.httpMethod = "POST"
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["entity_id": connection.alert])
        _ = try await send(request)
    }

    // MARK: - Privado

    /// La dirección de Home Assistant (sin la barra del final, si la lleva) con esa ruta. Si no forma
    /// una URL, no hay a dónde llamar: `.unreachable`.
    private func request(_ connection: HomeAssistantConnection, path: String, query: [URLQueryItem] = [],
                         token: String) throws(RemoteError) -> URLRequest {
        var base = connection.url.trimmingCharacters(in: .whitespaces)
        while base.hasSuffix("/") { base.removeLast() }
        guard var components = URLComponents(string: base + path) else { throw .unreachable }
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url, url.scheme != nil, url.host != nil else { throw .unreachable }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: Self.timeoutSeconds)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return request
    }

    /// El cuerpo de una respuesta buena; si no, el error de lo que quiere decir su código.
    private func send(_ request: URLRequest) async throws(RemoteError) -> Data {
        let response: (Data, Int)
        do {
            response = try await transport.send(request)
        } catch {
            throw .unreachable
        }
        let (body, status) = response
        guard (200..<300).contains(status) else { throw Self.error(status: status) }
        return body
    }

    /// Lo que quiere decir cada código de error de Home Assistant.
    static func error(status: Int) -> RemoteError {
        switch status {
        case 401, 403: .unauthorized
        // Una entidad que no existe (o una acción que no está: la integración del aviso no instalada).
        case 404: .notFound
        // Una acción con datos que no acepta (una entidad que no es un aviso de temperatura).
        case 400: .invalidContent
        default: .failed(status: status)
        }
    }
}
