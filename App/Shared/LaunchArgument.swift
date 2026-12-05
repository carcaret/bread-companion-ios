/// Los argumentos de arranque de las capturas y los tests de interfaz. Los comparten la app y sus
/// tests de interfaz (`project.yml`), para que nadie escriba el texto a mano.
enum LaunchArgument: String {
    /// Datos de ejemplo en una carpeta temporal y el reloj parado el vie 2 oct 2026 a las 22:55
    /// (`DemoData`, `DemoSeed`); sin avisos del iPhone (el portapapeles sí; lo copiado, también en el
    /// fichero de `LaunchEnvironment.copiedTextFile`, si el test lo pide).
    case demo = "-demo"
    /// Con `demo`, el fichero de los datos estropeado (la pantalla de error).
    case unreadableData = "-datos-ilegibles"
    /// Con `demo`, sin datos guardados: el primer arranque.
    case emptyData = "-sin-datos"
    /// Con `demo`, ningún cambio se puede guardar (el aviso «No se pudo guardar»).
    case saveFails = "-guardar-falla"
    /// Con `demo`, la copia en GitHub configurada, con cambios sin subir y otros datos en un GitHub
    /// en memoria: al arrancar, la subida ve que GitHub tiene otra cosa (el conflicto). Sin esto, la demo no tiene red.
    case githubConflict = "-github-conflicto"

    func isPresent(in arguments: [String]) -> Bool {
        arguments.contains(rawValue)
    }
}

/// Las variables de entorno con que los tests de interfaz arrancan la demo.
enum LaunchEnvironment {
    /// Con `-demo`, el fichero donde la app escribe también lo que copia («Copiar plan para Claude»).
    /// Los tests no pueden leer el portapapeles: van en segundo plano, y iOS 26.4 se queda esperando
    /// el permiso de pegar (el CI se colgó ahí, 2026-12-04) y iOS 27 lo niega («Operation not
    /// authorized»); un portapapeles con nombre llegaba vacío en iOS 26.4.
    static let copiedTextFile = "PAN_DEMO_COPIADO"
}
