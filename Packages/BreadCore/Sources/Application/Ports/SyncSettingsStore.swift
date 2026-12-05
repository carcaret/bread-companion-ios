/// Lo que se recuerda de la sincronización entre arranques (el token no: va al Llavero).
public struct SyncSettings: Hashable, Sendable {
    /// `nil` = sin configurar.
    public var location: SyncLocation?
    /// Hay cambios guardados en el iPhone que aún no se han subido.
    public var hasPendingUpload: Bool

    public init(location: SyncLocation? = nil, hasPendingUpload: Bool = false) {
        self.location = location
        self.hasPendingUpload = hasPendingUpload
    }
}

/// Puerto: dónde se guarda la configuración de la sincronización (`sync.json`, al lado de los datos).
public protocol SyncSettingsStore: Sendable {
    /// La guardada, o la vacía si nunca se guardó. Lanza si hay algo que no se puede leer.
    func load() async throws -> SyncSettings
    func save(_ settings: SyncSettings) async throws
}
