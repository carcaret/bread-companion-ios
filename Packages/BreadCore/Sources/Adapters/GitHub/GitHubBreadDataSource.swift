import Application
import Domain
import Foundation

/// La copia de los datos en un fichero de un repositorio de GitHub (el `bread-data.json` de
/// `carcaret/bread-data`), leído y escrito con la API de contenidos, con el mismo formato que el
/// fichero del iPhone (`StoredBreadData`).
public struct GitHubBreadDataSource: RemoteBreadDataSource {
    private let api: GitHubAPI

    public init(transport: any HTTPTransport = URLSessionTransport()) {
        api = GitHubAPI(transport: transport)
    }

    public func fetch(_ location: SyncLocation, token: String) async throws(RemoteError) -> RemoteSnapshot {
        let file = try await api.fetch(location, token: token)
        guard let data = try? StoredBreadData.decode(file.content) else { throw .invalidContent }
        return RemoteSnapshot(data: data, version: file.version)
    }

    public func push(_ data: BreadData, to location: SyncLocation, token: String, replacing version: RemoteVersion?,
                     on day: LocalDate, announcing announce: @Sendable (RemoteVersion) async -> Void)
        async throws(RemoteError) -> RemoteVersion {
        guard let content = try? StoredBreadData.encode(data) else { throw .invalidContent }
        return try await api.push(content, to: location, token: token, replacing: version,
                                  message: "Copia de la app del pan, \(day.iso)", announcing: announce)
    }
}
