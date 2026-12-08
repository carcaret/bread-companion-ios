/// Los textos de la copia en GitHub (la sección de Ajustes y su conflicto). Salen de los de
/// gym-companion-ios, con los cambios que anota cada uno.
public enum SyncText {
    // La sección
    public static let section = "Copia en GitHub"
    public static let footer = "Los datos se copian en un fichero de un repositorio privado de GitHub cada vez que cambian. "
        + "El token se guarda en el Llavero del iPhone."
    public static let status = "Estado"
    public static let repository = "Repositorio"
    public static let branch = "Rama"
    public static let path = "Fichero"
    public static let token = "Token de acceso"
    /// Lo que se ve en los campos vacíos: la rama y el fichero por defecto (`SyncLocation`).
    public static let branchPrompt = "master"
    public static let pathPrompt = "bread-data.json"
    public static let tokenPrompt = "Pégalo aquí"
    public static let save = "Guardar y conectar"
    public static let syncNow = "Sincronizar ahora"
    public static let resolveConflict = "Resolver conflicto…"
    public static let download = "Sustituir por los datos de GitHub…"
    /// El plegable con los campos, una vez configurada.
    public static let connection = "Conexión"

    // El estado, en palabras llanas
    public static let notConfigured = "Sin configurar"
    /// Configurada, pero sin haber podido comparar con GitHub (falló la bajada al configurar).
    public static let unverified = "Sin comprobar"
    public static let upToDate = "Al día"
    public static let uploading = "Subiendo…"
    public static let pending = "Hay cambios sin subir"

    // Por qué falló, debajo del estado o en el resultado de un botón: qué pasa y qué revisar, con
    // los nombres de los campos, sin códigos ni jerga (como en gym, repaso de la HIG, 2026-10-28)
    public static let offline = "Sin conexión con GitHub."
    public static let tokenRejected = "GitHub no acepta el token. Revisa el token y el repositorio."
    public static let remoteNotFound = "GitHub no encuentra el repositorio, la rama o el fichero. Revísalos."
    public static let invalidRemoteContent = "Lo que hay en GitHub no son datos de esta app."
    public static let remoteFailed = "GitHub ha respondido con un error. Prueba más tarde."
    /// «Usar los de este iPhone» vuelve a chocar con la versión recién leída: no es otra versión, es
    /// que GitHub no deja escribir ahí (una rama protegida). Se sale cambiando la rama o el repositorio.
    public static let writeRejected = "GitHub no deja guardar en esa rama. Revisa que no esté protegida o elige otra. "
        + "Los datos de este iPhone no se pierden."

    // El resultado de lo que se pide
    /// Los datos del iPhone han cambiado: al sincronizar, al bajar o al resolver un conflicto.
    public static let remoteApplied = "Datos actualizados desde GitHub."
    public static let uploaded = "Subido a GitHub."
    public static let synced = "Este iPhone y GitHub tienen lo mismo."
    public static let configureFailed = "No se pudo guardar la configuración."

    /// «No se pudo subir a GitHub. Sin conexión con GitHub.»
    public static func uploadFailed(_ reason: String) -> String {
        "No se pudo subir a GitHub. \(reason)"
    }

    /// «No se pudo bajar de GitHub. Sin conexión con GitHub.»
    public static func downloadFailed(_ reason: String) -> String {
        "No se pudo bajar de GitHub. \(reason)"
    }

    // «Sustituir por los datos de GitHub»
    public static let downloadTitle = "Sustituir por los datos de GitHub"
    public static let downloadMessage = "Los datos de este iPhone se sustituirán por los de GitHub. Lo que no se haya subido se perderá."
    public static let downloadConfirm = "Sustituir"

    // Conflicto: qué datos se quedan, sin flechas ni nombres de fichero (como en gym, 2026-10-27)
    public static let conflictTitle = "Conflicto con GitHub"
    public static let conflictMessage = "GitHub tiene datos distintos de los de este iPhone. ¿Cuáles quieres conservar?"
    public static let keepLocal = "Usar los de este iPhone"
    public static let keepRemote = "Usar los de GitHub"
    public static let cancel = "Cancelar"
}
