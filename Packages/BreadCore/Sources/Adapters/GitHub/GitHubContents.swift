import Foundation

/// Cuerpo del `PUT /repos/{repo}/contents/{path}` de la API de GitHub.
public struct GitHubPutBody: Encodable, Hashable, Sendable {
    public var message: String
    /// El fichero en base64.
    public var content: String
    public var branch: String
    /// La versión que se sustituye; sin ella, GitHub crea el fichero.
    public var sha: String?
}

/// Un fichero leído con `GET /repos/{repo}/contents/{path}`.
public struct GitHubFile: Hashable, Sendable {
    /// El contenido ya decodificado.
    public var content: Data
    public var sha: String?
}

/// El formato de la API de contenidos de GitHub (de gym-companion-ios).
public enum GitHubContents {
    /// El fichero, en base64.
    public static func payload(for content: Data, sha: String?, branch: String, message: String) -> GitHubPutBody {
        GitHubPutBody(message: message, content: content.base64EncodedString(), branch: branch, sha: sha)
    }

    /// `nil` si la respuesta no trae el contenido en base64 con JSON válido.
    public static func parse(_ response: Data) -> GitHubFile? {
        struct Response: Decodable {
            var content: String?
            var sha: String?
            var encoding: String?
        }
        guard let response = try? JSONDecoder().decode(Response.self, from: response),
              let content = response.content,
              response.encoding == nil || response.encoding == "base64",
              let data = Data(base64Encoded: content.replacingOccurrences(of: "\n", with: "")),
              isJSON(data)
        else { return nil }
        return GitHubFile(content: data, sha: response.sha)
    }

    /// El `sha` de un fichero de más de 1 MB: la API de contenidos no da su contenido (`encoding:
    /// "none"`), que hay que pedir a la de blobs. `nil` si la respuesta no es eso.
    static func largeFileSHA(_ response: Data) -> String? {
        struct Response: Decodable {
            var sha: String
            var encoding: String
        }
        guard let response = try? JSONDecoder().decode(Response.self, from: response), response.encoding == "none" else { return nil }
        return response.sha
    }

    static func isJSON(_ data: Data) -> Bool {
        (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])) != nil
    }
}
