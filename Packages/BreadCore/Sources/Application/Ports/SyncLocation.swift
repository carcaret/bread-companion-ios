/// Dónde está la copia de los datos: un fichero de una rama de un repositorio de GitHub.
public struct SyncLocation: Hashable, Sendable {
    /// "usuario/repositorio".
    public var repository: String
    public var branch: String
    public var path: String

    /// Lo que proponen los ajustes: el repositorio privado de los datos del pan, su rama y el
    /// fichero, en la raíz.
    public static let defaultRepository = "carcaret/bread-data"
    public static let defaultBranch = "master"
    public static let defaultPath = "bread-data.json"

    public init(repository: String = defaultRepository, branch: String = defaultBranch, path: String = defaultPath) {
        self.repository = repository
        self.branch = branch
        self.path = path
    }
}
