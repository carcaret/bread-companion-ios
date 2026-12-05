public enum UploadResult: Hashable, Sendable {
    case uploaded
    case notConfigured
    /// Hay que resolver el conflicto antes de subir.
    case conflict
    /// No se pudo subir (sin red, o GitHub respondió con un error): sigue pendiente.
    case failed(SyncFailure)
}

public enum DownloadResult: Equatable, Sendable {
    case applied(BreadData)
    case notConfigured
    /// Sin red, con error o con un contenido que no es válido: lo local no se toca.
    case failed(SyncFailure)
}

public enum ConfigureResult: Equatable, Sendable {
    /// La app estaba vacía: se han bajado los datos de GitHub.
    case downloaded(BreadData)
    /// La app estaba vacía y no se pudo bajar nada (se queda configurada).
    case downloadFailed(SyncFailure)
    /// Había datos en el iPhone: se suben.
    case uploading
}

public enum SyncOutcome: Equatable, Sendable {
    case nothing
    case uploaded
    /// Lo remoto era distinto y no había nada pendiente: sustituye a lo local.
    case remoteApplied(BreadData)
    case failed
}
