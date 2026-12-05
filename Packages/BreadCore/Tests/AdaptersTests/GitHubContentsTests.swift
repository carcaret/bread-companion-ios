import Adapters
import Foundation
import Testing

// De gym-companion-ios (`GitHubContentsTests`, que viene de `github.test.js` de su PWA): el cuerpo
// del PUT y la lectura del GET de la API de contenidos de GitHub.

private let sample = Data(#"{"version":1,"data":{"nombre":"Pan de centeno — España"}}"#.utf8)

private func object(_ data: Data) throws -> [String: Any] {
    try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
}

@Suite("Cuerpo del PUT de GitHub")
struct GitHubPutBodyTests {
    @Test("el contenido va en base64 y se decodifica igual")
    func base64() throws {
        let payload = GitHubContents.payload(for: sample, sha: nil, branch: "master", message: "m")
        #expect(Data(base64Encoded: payload.content) == sample)
    }

    @Test("con sha (sustituir), lo lleva; sin sha (crear), no lleva el campo")
    func sha() throws {
        #expect(GitHubContents.payload(for: sample, sha: "abc123sha", branch: "master", message: "m").sha == "abc123sha")
        let body = try object(JSONEncoder().encode(GitHubContents.payload(for: sample, sha: nil, branch: "master", message: "m")))
        #expect(body["sha"] == nil)
        #expect(body["content"] != nil)
    }

    @Test("lleva el mensaje y la rama")
    func messageAndBranch() {
        let payload = GitHubContents.payload(for: sample, sha: nil, branch: "dev", message: "test commit")
        #expect(payload.message == "test commit")
        #expect(payload.branch == "dev")
    }

    @Test("tildes y eñes se codifican bien (UTF-8)")
    func utf8() throws {
        let payload = GitHubContents.payload(for: sample, sha: nil, branch: "master", message: "m")
        let decoded = try #require(Data(base64Encoded: payload.content))
        #expect(String(decoding: decoded, as: UTF8.self).contains("Pan de centeno — España"))
    }
}

@Suite("Respuesta del GET de GitHub")
struct GitHubFileResponseTests {
    private func response(_ body: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: body)
    }

    @Test("saca el contenido (base64) y el sha")
    func extracts() throws {
        let file = try #require(GitHubContents.parse(try response(["content": sample.base64EncodedString(), "sha": "sha123", "encoding": "base64"])))
        #expect(file.content == sample)
        #expect(file.sha == "sha123")
    }

    @Test("el base64 con saltos de línea (como lo da GitHub) se limpia y se decodifica")
    func lineBreaks() throws {
        let raw = sample.base64EncodedString()
        var withBreaks = ""
        for (index, character) in raw.enumerated() {
            if index > 0, index.isMultiple(of: 40) { withBreaks.append("\n") }
            withBreaks.append(character)
        }
        let file = try #require(GitHubContents.parse(try response(["content": withBreaks, "sha": "sha456", "encoding": "base64"])))
        #expect(file.content == sample)
    }

    @Test("sin contenido, nada")
    func noContent() throws {
        #expect(GitHubContents.parse(try response([:])) == nil)
        #expect(GitHubContents.parse(try response(["sha": "abc"])) == nil)
    }

    @Test("con otra codificación que no es base64, nada")
    func otherEncoding() throws {
        #expect(GitHubContents.parse(try response(["content": "algo", "sha": "abc", "encoding": "utf-8"])) == nil)
    }

    @Test("una respuesta que no es un objeto, o un contenido que no es JSON, nada")
    func notJSON() throws {
        #expect(GitHubContents.parse(Data("null".utf8)) == nil)
        let notJSON = Data("{corrupto".utf8).base64EncodedString()
        #expect(GitHubContents.parse(try response(["content": notJSON, "sha": "abc", "encoding": "base64"])) == nil)
    }

    @Test("sin el campo de la codificación pero con contenido válido, vale (es opcional)")
    func optionalEncoding() throws {
        let file = try #require(GitHubContents.parse(try response(["content": sample.base64EncodedString(), "sha": "sha000"])))
        #expect(file.content == sample)
    }
}
