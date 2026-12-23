import Application
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Leer y escribir un fichero de un repositorio con la API de contenidos de GitHub (de
/// gym-companion-ios). `GitHubBreadDataSource` solo traduce su contenido.
///
/// Por encima de 1 MB la API de contenidos solo da el `sha`, y el contenido se pide a la de blobs
/// (hasta 100 MB) por ese `sha`. No a la ruta en bruto: daría el contenido sin el `sha` y, si el
/// fichero cambiara entre una petición y otra, la app tendría el contenido viejo con el `sha` nuevo,
/// y el `PUT` pisaría el cambio sin dar conflicto. Un blob no cambia: contenido y `sha` siempre cuadran.
struct GitHubAPI: Sendable {
    let transport: any HTTPTransport

    /// El fichero, con su `sha`. `.invalidContent` si no es JSON.
    func fetch(_ location: SyncLocation, token: String) async throws(RemoteError) -> (content: Data, version: RemoteVersion) {
        var components = URLComponents(url: try contentsURL(location), resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "ref", value: location.branch)]
        // Una ruta que no forma una URL no puede existir en el remoto.
        guard let url = components?.url else { throw .notFound }
        let (body, status) = try await send(request(url, token: token))
        guard (200..<300).contains(status) else { throw Self.error(status: status) }
        if let file = GitHubContents.parse(body), let sha = file.sha { return (file.content, RemoteVersion(sha)) }
        guard let sha = GitHubContents.largeFileSHA(body) else { throw .invalidContent }
        let content = try await blob(sha, in: location, token: token)
        guard GitHubContents.isJSON(content) else { throw .invalidContent }
        return (content, RemoteVersion(sha))
    }

    /// El contenido de un `sha`, en bruto, con la API de blobs.
    private func blob(_ sha: String, in location: SyncLocation, token: String) async throws(RemoteError) -> Data {
        guard let url = URL(string: "https://api.github.com/repos/\(location.repository)/git/blobs/\(sha)") else { throw .invalidContent }
        var request = request(url, token: token)
        request.setValue("application/vnd.github.raw+json", forHTTPHeaderField: "Accept")
        let (body, status) = try await send(request)
        guard (200..<300).contains(status) else { throw Self.error(status: status) }
        return body
    }

    /// Sube `content` encima de `version` (`nil` = crearlo) y devuelve la nueva, que se anuncia antes
    /// de enviarlo: es el `sha` de git de esos mismos bytes.
    func push(_ content: Data, to location: SyncLocation, token: String, replacing version: RemoteVersion?,
              message: String, announcing announce: @Sendable (RemoteVersion) async -> Void) async throws(RemoteError) -> RemoteVersion {
        var request = request(try contentsURL(location), token: token)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload = GitHubContents.payload(for: content, sha: version?.rawValue, branch: location.branch, message: message)
        request.httpBody = try? JSONEncoder().encode(payload)
        await announce(RemoteVersion(GitBlob.sha(of: content)))
        let (body, status) = try await send(request)
        guard (200..<300).contains(status) else { throw Self.error(status: status) }
        struct Response: Decodable {
            struct Content: Decodable { var sha: String }
            var content: Content
        }
        guard let response = try? JSONDecoder().decode(Response.self, from: body) else { throw .invalidContent }
        return RemoteVersion(response.content.sha)
    }

    /// `https://api.github.com/repos/{repo}/contents/{path}`; el repo y la ruta llevan "/" y van tal cual.
    /// Si no forma una URL (un repo con espacios), no puede existir en el remoto: `.notFound`.
    private func contentsURL(_ location: SyncLocation) throws(RemoteError) -> URL {
        let path = location.path.split(separator: "/").map { $0.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String($0) }
        guard let url = URL(string: "https://api.github.com/repos/\(location.repository)/contents/\(path.joined(separator: "/"))") else {
            throw .notFound
        }
        return url
    }

    private func request(_ url: URL, token: String) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github.v3+json", forHTTPHeaderField: "Accept")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return request
    }

    private func send(_ request: URLRequest) async throws(RemoteError) -> (Data, Int) {
        do {
            return try await transport.send(request)
        } catch {
            throw .unreachable
        }
    }

    /// Lo que quiere decir cada código de error de la API de GitHub.
    static func error(status: Int) -> RemoteError {
        switch status {
        case 401, 403: .unauthorized
        case 404: .notFound
        case 409, 422: .conflict
        default: .failed(status: status)
        }
    }
}
