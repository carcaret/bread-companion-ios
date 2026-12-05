import Adapters
import Application
import BreadCoreTesting
import Domain
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing

/// El adaptador de GitHub contra un servidor falso (`FakeGitHubServer`): nunca sale a la red, y los
/// tokens son falsos.
@Suite("Copia en GitHub (API de contenidos)")
struct GitHubBreadDataSourceTests {
    private let location = SyncLocation(repository: "u/r", branch: "master", path: "datos/bread-data.json")
    private let day = LocalDate(iso: "2026-10-25")!

    @Test(arguments: RemoteBreadDataSourceContract.allCases)
    func contract(_ check: RemoteBreadDataSourceContract) async throws {
        try await check.verify(makeSource: {
            (GitHubBreadDataSource(transport: FakeGitHubServer()), SyncLocation(repository: "u/r", branch: "master", path: "bread-data.json"),
             "token_falso")
        })
    }

    @Test("el remoto tiene el mismo formato que el fichero del iPhone: el de la versión 1 se lee igual")
    func readsVersion1() async throws {
        let fixture = try #require(Bundle.module.url(forResource: "bread-data", withExtension: "json", subdirectory: "Fixtures/v1"))
        let local = try #require(try await JSONFileBreadDataStore(file: fixture).load())
        let server = FakeGitHubServer()
        await server.store(try Data(contentsOf: fixture), at: "datos/bread-data.json")
        let snapshot = try await GitHubBreadDataSource(transport: server).fetch(location, token: "token_falso")
        #expect(snapshot.data == local)
    }

    @Test("lo que sube es lo mismo que guarda el iPhone: {\"version\": 1, \"data\": …}")
    func pushesLocalFormat() async throws {
        let server = FakeGitHubServer()
        _ = try await GitHubBreadDataSource(transport: server)
            .push(BreadDataStoreContract.sample, to: location, token: "token_falso", replacing: nil, on: day)
        let uploaded = try #require(await server.content(at: "datos/bread-data.json"))
        let header = try #require(try JSONSerialization.jsonObject(with: uploaded) as? [String: Any])
        #expect(header["version"] as? Int == 1)
        #expect(header["data"] != nil)

        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("bread-data.json")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try uploaded.write(to: file)
        #expect(try await JSONFileBreadDataStore(file: file).load() == BreadDataStoreContract.sample)
    }

    @Test("GET a la API de contenidos con la rama, el token y la cabecera de la v3")
    func getRequest() async throws {
        let server = FakeGitHubServer()
        _ = try await GitHubBreadDataSource(transport: server).push(.initial, to: location, token: "token_falso", replacing: nil, on: day)
        _ = try await GitHubBreadDataSource(transport: server).fetch(location, token: "token_falso")
        let request = try #require(await server.requests.last)
        #expect(request.httpMethod == "GET")
        #expect(request.url?.absoluteString == "https://api.github.com/repos/u/r/contents/datos/bread-data.json?ref=master")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token_falso")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/vnd.github.v3+json")
    }

    @Test("PUT con los datos en base64, la rama, el mensaje con el día y el sha")
    func putRequest() async throws {
        let server = FakeGitHubServer()
        let source = GitHubBreadDataSource(transport: server)
        let version = try await source.push(BreadDataStoreContract.sample, to: location, token: "token_falso", replacing: nil, on: day)
        let request = try #require(await server.requests.last)
        #expect(request.httpMethod == "PUT")
        #expect(request.url?.absoluteString == "https://api.github.com/repos/u/r/contents/datos/bread-data.json")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token_falso")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let httpBody = try #require(request.httpBody)
        let body = try #require(try JSONSerialization.jsonObject(with: httpBody) as? [String: Any])
        #expect(body["branch"] as? String == "master")
        #expect(body["message"] as? String == "Copia de la app del pan, 2026-10-25")
        #expect(body["sha"] == nil)

        _ = try await source.push(.initial, to: location, token: "token_falso", replacing: version, on: day)
        let secondBody = try #require(await server.requests.last?.httpBody)
        let second = try #require(try JSONSerialization.jsonObject(with: secondBody) as? [String: Any])
        #expect(second["sha"] as? String == version.rawValue)
    }

    @Test("un fichero de más de 1 MB: la API de contenidos da solo el sha y el contenido sale de su blob, en bruto")
    func largeFile() async throws {
        let server = FakeGitHubServer()
        let source = GitHubBreadDataSource(transport: server)
        _ = try await source.push(RemoteBreadDataSourceContract.large, to: location, token: "token_falso", replacing: nil, on: day)
        let uploaded = try #require(await server.content(at: "datos/bread-data.json"))
        #expect(uploaded.count > FakeGitHubServer.contentsLimit)
        let before = await server.requests.count
        let snapshot = try await source.fetch(location, token: "token_falso")
        #expect(snapshot.data == RemoteBreadDataSourceContract.large)
        let requests = await server.requests.dropFirst(before)
        #expect(requests.map { $0.url?.absoluteString } == [
            "https://api.github.com/repos/u/r/contents/datos/bread-data.json?ref=master",
            "https://api.github.com/repos/u/r/git/blobs/\(snapshot.version.rawValue)",
        ])
        #expect(requests.last?.value(forHTTPHeaderField: "Accept") == "application/vnd.github.raw+json")
        #expect(requests.last?.value(forHTTPHeaderField: "Authorization") == "Bearer token_falso")
    }

    @Test("un fichero grande cuyo blob no es JSON, o que no se puede leer, no se aplica")
    func largeFileErrors() async {
        let contents = #"{"content": "", "sha": "s", "encoding": "none"}"#
        let notJSON = GitHubBreadDataSource(transport: RoutedTransport(contents: contents, blob: (200, "{corrupto")))
        await #expect(throws: RemoteError.invalidContent) { try await notJSON.fetch(location, token: "t") }
        let gone = GitHubBreadDataSource(transport: RoutedTransport(contents: contents, blob: (404, #"{"message":"Not Found"}"#)))
        await #expect(throws: RemoteError.notFound) { try await gone.fetch(location, token: "t") }
    }

    @Test("códigos de error: 409 y 422 son conflicto; 401 y 403, token rechazado; 404, no existe; los demás, su código")
    func statuses() async throws {
        let source = { (status: Int) in GitHubBreadDataSource(transport: CannedTransport(status: status, body: #"{"message":"x"}"#)) }
        for status in [409, 422] {
            await #expect(throws: RemoteError.conflict) {
                try await source(status).push(.initial, to: location, token: "t", replacing: nil, on: day)
            }
        }
        await #expect(throws: RemoteError.unauthorized) { try await source(401).fetch(location, token: "t") }
        await #expect(throws: RemoteError.unauthorized) { try await source(403).fetch(location, token: "t") }
        await #expect(throws: RemoteError.notFound) { try await source(404).fetch(location, token: "t") }
        await #expect(throws: RemoteError.failed(status: 500)) {
            try await source(500).push(.initial, to: location, token: "t", replacing: nil, on: day)
        }
    }

    @Test("sin red, inaccesible")
    func unreachable() async {
        let source = GitHubBreadDataSource(transport: CannedTransport(failure: URLError(.notConnectedToInternet)))
        await #expect(throws: RemoteError.unreachable) { try await source.fetch(location, token: "t") }
        await #expect(throws: RemoteError.unreachable) { try await source.push(.initial, to: location, token: "t", replacing: nil, on: day) }
    }

    @Test("un contenido que no son datos de la app (JSON roto, otra cosa, otra versión) no se aplica")
    func invalidContent() async {
        let contents = ["{corrupto", #"{"exercises": {}}"#, #"{"version": 2, "data": {}}"#].map { Data($0.utf8).base64EncodedString() }
        for content in contents {
            let source = GitHubBreadDataSource(transport: CannedTransport(status: 200, body: #"{"content": "\#(content)", "sha": "s", "encoding": "base64"}"#))
            await #expect(throws: RemoteError.invalidContent) { try await source.fetch(location, token: "t") }
        }
        let html = GitHubBreadDataSource(transport: CannedTransport(status: 200, body: "<html>"))
        await #expect(throws: RemoteError.invalidContent) { try await html.fetch(location, token: "t") }
    }
}

/// Respuesta fija, o un fallo de red.
private struct CannedTransport: HTTPTransport {
    var status = 200
    var body = ""
    var failure: URLError?

    func send(_ request: URLRequest) async throws -> (Data, Int) {
        if let failure { throw failure }
        return (Data(body.utf8), status)
    }
}

/// La API de contenidos da `contents`; la de blobs, `blob`.
private struct RoutedTransport: HTTPTransport {
    var contents: String
    var blob: (status: Int, body: String)

    func send(_ request: URLRequest) async throws -> (Data, Int) {
        if request.url?.path.contains("/git/blobs/") == true { return (Data(blob.body.utf8), blob.status) }
        return (Data(contents.utf8), 200)
    }
}
