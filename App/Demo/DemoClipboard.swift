import Application
import Foundation

/// El portapapeles de la demo cuando un test de interfaz lo pide: copia en el del iPhone y escribe
/// lo copiado en un fichero, que el test lee (`LaunchEnvironment.copiedTextFile`). Nunca se usa en
/// el iPhone.
@MainActor
final class DemoClipboard: Clipboard {
    private let system: any Clipboard
    private let file: URL

    init(system: any Clipboard, file: URL) {
        self.system = system
        self.file = file
    }

    func copy(_ text: String) {
        system.copy(text)
        // Si no se puede escribir, el test lo dirá al no encontrar el texto.
        try? Data(text.utf8).write(to: file, options: .atomic)
    }
}
