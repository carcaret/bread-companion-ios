/// Lo que se recuerda de la sincronización entre arranques (el token no: va al Llavero).
public struct SyncSettings: Hashable, Sendable {
    /// `nil` = sin configurar.
    public var location: SyncLocation?
    /// Hay cambios guardados en el iPhone que aún no se han subido.
    public var hasPendingUpload: Bool
    /// La última versión de GitHub que se conoce (el `sha`), para subir encima solo de esa: sin ella
    /// no se sube encima de nada (revisión de la PR #7: tras reiniciar, la app pedía el `sha` actual
    /// y pisaba lo que hubiera).
    public var version: RemoteVersion?
    /// Hay un conflicto abierto: no se sube nada hasta que el usuario elija, aunque la app se cierre.
    public var hasConflict: Bool

    public init(location: SyncLocation? = nil, hasPendingUpload: Bool = false, version: RemoteVersion? = nil, hasConflict: Bool = false) {
        self.location = location
        self.hasPendingUpload = hasPendingUpload
        self.version = version
        self.hasConflict = hasConflict
    }
}

/// Puerto: dónde se guarda la configuración de la sincronización (`sync.json`, al lado de los datos).
public protocol SyncSettingsStore: Sendable {
    /// La guardada, o la vacía si nunca se guardó. Lanza si hay algo que no se puede leer.
    func load() async throws -> SyncSettings
    func save(_ settings: SyncSettings) async throws
}
