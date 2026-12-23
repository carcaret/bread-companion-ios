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
    /// Las versiones que se han enviado sin que volviera la confirmación, de la más vieja a la más
    /// nueva: alguna puede haber llegado, y entonces lo que hay en GitHub es de este iPhone.
    public private(set) var sentVersions: [RemoteVersion]

    /// Cuántas se recuerdan: sin red, cada intento apunta otra.
    static let sentVersionsLimit = 100

    public init(location: SyncLocation? = nil, hasPendingUpload: Bool = false, version: RemoteVersion? = nil, hasConflict: Bool = false,
                sentVersions: [RemoteVersion] = []) {
        self.location = location
        self.hasPendingUpload = hasPendingUpload
        self.version = version
        self.hasConflict = hasConflict
        self.sentVersions = sentVersions
    }

    /// Se va a enviar esta versión.
    public mutating func noteSent(_ sent: RemoteVersion) {
        sentVersions = (sentVersions.filter { $0 != sent } + [sent]).suffix(Self.sentVersionsLimit)
    }

    /// Lo que hay en GitHub es esta versión (`nil` = no hay fichero, o aún no se sabe): lo enviado
    /// antes ya no importa.
    public mutating func confirm(_ version: RemoteVersion?) {
        self.version = version
        sentVersions = []
    }

    /// Esa versión es la última conocida o la envió este iPhone: subir encima no pisa nada de otro.
    public func isOwn(_ version: RemoteVersion) -> Bool {
        version == self.version || sentVersions.contains(version)
    }
}

/// Puerto: dónde se guarda la configuración de la sincronización (`sync.json`, al lado de los datos).
public protocol SyncSettingsStore: Sendable {
    /// La guardada, o la vacía si nunca se guardó. Lanza si hay algo que no se puede leer.
    func load() async throws -> SyncSettings
    func save(_ settings: SyncSettings) async throws
}
