import SwiftUI

/// Los colores de la maqueta que no da el sistema (el marrón es el color de acento, `AccentColor`).
enum Theme {
    /// Los controles: morado.
    static let control = Color(red: 0x6A / 255, green: 0x4F / 255, blue: 0xB3 / 255)
    /// Lo que va bien: «en hora», lo hecho, lo nuevo de un cambio.
    static let ok = Color(red: 0x2E / 255, green: 0x8B / 255, blue: 0x57 / 255)
    /// Un retraso.
    static let warn = Color(red: 0xC7 / 255, green: 0x77 / 255, blue: 0x00 / 255)
}

/// Las zonas de toque de 44 × 44 pt que pide Apple, como en gym.
enum TouchTarget {
    static let minimum: CGFloat = 44
}
