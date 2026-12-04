#if canImport(UIKit)
import Application
import UIKit

/// El portapapeles del iPhone: «Copiar plan para Claude».
@MainActor
public final class PasteboardClipboard: Clipboard {
    private let mirror: String?

    /// `mirror`: el nombre de un portapapeles propio donde copiar también (la demo). Los tests de
    /// interfaz no pueden leer el general: su proceso va en segundo plano y iOS se lo niega
    /// («Operation not authorized»); el de nombre, que es de la app, sí.
    public init(mirror: String? = nil) {
        self.mirror = mirror
    }

    public func copy(_ text: String) {
        UIPasteboard.general.string = text
        if let mirror {
            UIPasteboard(name: UIPasteboard.Name(mirror), create: true)?.string = text
        }
    }
}
#endif
