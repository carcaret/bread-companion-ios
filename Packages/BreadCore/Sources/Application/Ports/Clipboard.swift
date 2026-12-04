/// Puerto del portapapeles: «Copiar plan para Claude».
@MainActor
public protocol Clipboard: AnyObject {
    func copy(_ text: String)
}
