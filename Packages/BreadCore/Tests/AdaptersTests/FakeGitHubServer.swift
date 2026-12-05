import Adapters
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Imita la API de contenidos de GitHub con los ficheros en memoria: GET da el fichero en base64
/// (en líneas, como GitHub) con su `sha` o, si pasa de 1 MB, solo el `sha` (`encoding: "none"`);
/// PUT lo crea o sustituye si el `sha` es el actual, y si no, da 409 (o 422 si falta). La API de
/// blobs da el contenido de cada `sha` que ha habido, en bruto si se pide así o en base64. Guarda
/// las peticiones para comprobarlas. Nunca sale a la red.
actor FakeGitHubServer: HTTPTransport {
    /// Por encima, la API de contenidos no da el contenido.
    static let contentsLimit = 1_048_576

    private var files: [String: (content: Data, sha: String)] = [:]
    private var blobs: [String: Data] = [:]
    private var counter = 0
    private(set) var requests: [URLRequest] = []

    func store(_ content: Data, at path: String) {
        counter += 1
        files[path] = (content, "sha\(counter)")
        blobs["sha\(counter)"] = content
    }

    func content(at path: String) -> Data? {
        files[path]?.content
    }

    func send(_ request: URLRequest) async throws -> (Data, Int) {
        requests.append(request)
        guard let url = request.url else { return (Data(), 404) }
        if let range = url.path.range(of: "/git/blobs/") {
            return blob(String(url.path[range.upperBound...]), accept: request.value(forHTTPHeaderField: "Accept"))
        }
        guard let range = url.path.range(of: "/contents/") else { return (Data(), 404) }
        let path = String(url.path[range.upperBound...])
        switch request.httpMethod ?? "GET" {
        case "GET":
            guard let file = files[path] else { return (Self.json(["message": "Not Found"]), 404) }
            if file.content.count > Self.contentsLimit {
                return (Self.json(["content": "", "sha": file.sha, "encoding": "none"]), 200)
            }
            let base64 = file.content.base64EncodedString(options: [.lineLength64Characters, .endLineWithLineFeed])
            return (Self.json(["content": base64, "sha": file.sha, "encoding": "base64"]), 200)
        case "PUT":
            guard let body = request.httpBody.flatMap({ try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }),
                  let content = body["content"] as? String, let data = Data(base64Encoded: content)
            else { return (Data(), 400) }
            let sha = body["sha"] as? String
            switch (files[path], sha) {
            case (nil, nil): break
            case (let existing?, let given?) where existing.sha == given: break
            case (_?, nil): return (Self.json(["message": "sha wasn't supplied"]), 422)
            default: return (Self.json(["message": "conflict"]), 409)
            }
            store(data, at: path)
            return (Self.json(["content": ["sha": files[path]?.sha ?? ""]]), 200)
        default:
            return (Data(), 405)
        }
    }

    private func blob(_ sha: String, accept: String?) -> (Data, Int) {
        guard let content = blobs[sha] else { return (Self.json(["message": "Not Found"]), 404) }
        if accept == "application/vnd.github.raw+json" { return (content, 200) }
        return (Self.json(["content": content.base64EncodedString(), "sha": sha, "encoding": "base64"]), 200)
    }

    private static func json(_ object: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
    }
}
