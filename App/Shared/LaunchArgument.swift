/// Los argumentos de arranque de las capturas y los tests de interfaz. Los comparten la app y sus
/// tests de interfaz (`project.yml`), para que nadie escriba el texto a mano.
enum LaunchArgument: String {
    /// Datos de ejemplo en una carpeta temporal y el reloj parado el vie 2 oct 2026 a las 22:55
    /// (`DemoData`, `DemoSeed`); sin avisos del iPhone. Lo copiado va también a `DemoPasteboard`,
    /// donde lo miran los tests.
    case demo = "-demo"
    /// Con `demo`, el fichero de los datos estropeado (la pantalla de error).
    case unreadableData = "-datos-ilegibles"
    /// Con `demo`, sin datos guardados: el primer arranque.
    case emptyData = "-sin-datos"

    func isPresent(in arguments: [String]) -> Bool {
        arguments.contains(rawValue)
    }
}
