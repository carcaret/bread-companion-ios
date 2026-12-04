/// Los identificadores de accesibilidad que buscan los tests de interfaz. Los comparten la app y
/// `UITests` (`project.yml`): cambiar uno aquí cambia los dos lados, y un nombre que ya no existe no
/// compila.
enum AccessibilityID {
    // Los datos no se pueden leer
    static let dataRetry = "data-retry"
}
