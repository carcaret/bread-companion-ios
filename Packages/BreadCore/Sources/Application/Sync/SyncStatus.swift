/// En qué punto está la copia en GitHub.
public enum SyncState: Hashable, Sendable {
    /// GitHub sin configurar.
    case disabled
    /// Configurada, pero aún no se ha podido comparar con GitHub (la bajada al configurar falló).
    case unverified
    /// Todo subido.
    case ok
    /// Subiendo ahora mismo.
    case uploading
    /// Hay cambios sin subir.
    case pending
}

/// Por qué no salió la última subida o bajada, en lo que le importa al usuario.
public enum SyncFailure: Hashable, Sendable {
    /// Sin red, o GitHub no responde.
    case unreachable
    /// GitHub no acepta el token.
    case unauthorized
    /// GitHub no encuentra el repositorio, la rama o el fichero.
    case notFound
    /// Lo que hay en GitHub no son datos de la app.
    case invalidContent
    /// Otro error de GitHub.
    case failed

    public init(_ error: RemoteError) {
        switch error {
        case .unreachable: self = .unreachable
        case .unauthorized: self = .unauthorized
        case .notFound: self = .notFound
        case .invalidContent: self = .invalidContent
        case .failed, .conflict: self = .failed
        }
    }
}

public struct SyncStatus: Hashable, Sendable {
    public var state: SyncState
    /// La última subida chocó con una versión remota que no era la conocida: hay que elegir.
    public var conflict: Bool
    /// Por qué falló la última subida, mientras siga pendiente.
    public var failure: SyncFailure?

    public init(state: SyncState, conflict: Bool = false, failure: SyncFailure? = nil) {
        self.state = state
        self.conflict = conflict
        self.failure = failure
    }
}

/// Lo que pasa sin que nadie lo pida y la interfaz tiene que saber.
public enum SyncEvent: Hashable, Sendable {
    case status(SyncStatus)
    /// Terminó bien una subida diferida. La app no avisa: lo esperan los tests (`nextAutoSave`).
    case autoSaved
}
