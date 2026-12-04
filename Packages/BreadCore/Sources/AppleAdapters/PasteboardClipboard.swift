#if canImport(UIKit)
import Application
import UIKit

/// El portapapeles del iPhone: «Copiar plan para Claude».
@MainActor
public final class PasteboardClipboard: Clipboard {
    public init() {}

    public func copy(_ text: String) {
        UIPasteboard.general.string = text
    }
}
#endif
