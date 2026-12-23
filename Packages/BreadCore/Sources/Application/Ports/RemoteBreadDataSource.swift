import Domain

/// La versión del fichero remoto que se conoce (en GitHub, el `sha`). Subir encima de otra
/// versión que no es la actual es un conflicto.
public struct RemoteVersion: Hashable, Sendable, CustomStringConvertible {
    public let rawValue: String

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public var description: String { rawValue }
}

/// Los datos remotos y su versión.
public struct RemoteSnapshot: Equatable, Sendable {
    public var data: BreadData
    public var version: RemoteVersion

    public init(data: BreadData, version: RemoteVersion) {
        self.data = data
        self.version = version
    }
}

/// Por qué falló una operación con el remoto.
public enum RemoteError: Error, Hashable, Sendable {
    /// Sin red, o el servidor no responde.
    case unreachable
    /// No acepta las credenciales (en GitHub, 401 o 403).
    case unauthorized
    /// No existe el repositorio, la rama o el fichero (en GitHub, 404).
    case notFound
    /// Otro error del remoto; el código, para el diagnóstico.
    case failed(status: Int)
    /// La versión remota no es la que se creía (alguien la cambió): el 409/422 de GitHub.
    case conflict
    /// Lo que hay en el remoto no se puede leer como datos de la app.
    case invalidContent
}

/// Puerto: la copia remota de los datos (el `bread-data.json` de un repositorio de GitHub), con el
/// mismo formato que el fichero del iPhone.
public protocol RemoteBreadDataSource: Sendable {
    func fetch(_ location: SyncLocation, token: String) async throws(RemoteError) -> RemoteSnapshot

    /// Sube los datos encima de `version` (`nil` = el fichero aún no existe) y devuelve la nueva.
    /// `day`: cuándo se sube (en GitHub, va en el mensaje del commit). `announce`: la versión que
    /// tendrá lo subido, antes de enviarlo: si la respuesta se pierde, se sabe reconocer después.
    func push(_ data: BreadData, to location: SyncLocation, token: String, replacing version: RemoteVersion?,
              on day: LocalDate, announcing announce: @Sendable (RemoteVersion) async -> Void) async throws(RemoteError) -> RemoteVersion
}
