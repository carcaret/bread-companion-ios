import Application
import Domain
import Testing

/// Lo que cualquier `RemoteBreadDataSource` tiene que cumplir, con las reglas del `sha` de la API
/// de contenidos de GitHub. `makeSource` da un remoto vacío (sin fichero).
public enum RemoteBreadDataSourceContract: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case missingIs404 = "sin fichero, leer dice que no existe"
    case createsAndReads = "subir sin versión crea el fichero y se lee igual"
    case replacesCurrent = "subir encima de la versión actual la sustituye"
    case staleIsConflict = "subir encima de una versión vieja es un conflicto"
    case missingVersionIsConflict = "subir sin versión encima de un fichero que existe es un conflicto"
    case announcesVersion = "antes de subir anuncia la versión que tendrá lo subido, también si acaba en conflicto"
    case largeFile = "un fichero de más de 1 MB se lee igual y se sustituye encima de su versión"

    public var testDescription: String { rawValue }

    public func verify(makeSource: () throws -> (any RemoteBreadDataSource, SyncLocation, String)) async throws {
        let (source, location, token) = try makeSource()
        let sample = BreadDataStoreContract.sample
        let day = try #require(LocalDate(iso: "2026-10-25"))
        switch self {
        case .missingIs404:
            await #expect(throws: RemoteError.notFound) { try await source.fetch(location, token: token) }
        case .createsAndReads:
            let version = try await source.push(sample, to: location, token: token, replacing: nil, on: day)
            #expect(try await source.fetch(location, token: token) == RemoteSnapshot(data: sample, version: version))
        case .replacesCurrent:
            let first = try await source.push(.initial, to: location, token: token, replacing: nil, on: day)
            let second = try await source.push(sample, to: location, token: token, replacing: first, on: day)
            #expect(second != first)
            #expect(try await source.fetch(location, token: token) == RemoteSnapshot(data: sample, version: second))
        case .staleIsConflict:
            let first = try await source.push(.initial, to: location, token: token, replacing: nil, on: day)
            _ = try await source.push(sample, to: location, token: token, replacing: first, on: day)
            await #expect(throws: RemoteError.conflict) {
                try await source.push(.initial, to: location, token: token, replacing: first, on: day)
            }
            #expect(try await source.fetch(location, token: token).data == sample)
        case .missingVersionIsConflict:
            _ = try await source.push(sample, to: location, token: token, replacing: nil, on: day)
            await #expect(throws: RemoteError.conflict) {
                try await source.push(.initial, to: location, token: token, replacing: nil, on: day)
            }
        case .announcesVersion:
            let announced = AnnouncedVersions()
            let first = try await source.push(sample, to: location, token: token, replacing: nil, on: day) { await announced.append($0) }
            #expect(await announced.all == [first])
            await #expect(throws: RemoteError.conflict) {
                try await source.push(.initial, to: location, token: token, replacing: nil, on: day) { await announced.append($0) }
            }
            #expect(await announced.all.count == 2)
        case .largeFile:
            let version = try await source.push(Self.large, to: location, token: token, replacing: nil, on: day)
            #expect(try await source.fetch(location, token: token) == RemoteSnapshot(data: Self.large, version: version))
            let replaced = try await source.push(sample, to: location, token: token, replacing: version, on: day)
            #expect(try await source.fetch(location, token: token) == RemoteSnapshot(data: sample, version: replaced))
        }
    }

    /// Más de 1 MB, como los datos dentro de unos años: el historial de `sample` repetido muchas
    /// veces. Por encima de 1 MB, la API de contenidos de GitHub no da el contenido.
    public static let large: BreadData = {
        var large = BreadDataStoreContract.sample
        let past = large.history + (large.activeBake.map { [$0] } ?? [])
        large.history = (0..<400).flatMap { _ in past }
        return large
    }()
}
