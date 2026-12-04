/// El portapapeles con nombre donde la demo copia también «Copiar plan para Claude»: los tests de
/// interfaz no pueden leer el general (van en segundo plano). Lo comparten la app y `UITests`.
enum DemoPasteboard {
    static let name = "com.carcaret.breadcompanion.demo"
}
