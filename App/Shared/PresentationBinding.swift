import SwiftUI

extension Binding where Value == Bool {
    /// Una hoja o un aviso que se ve mientras `isPresented` y, al cerrarlo el usuario (deslizar,
    /// un botón del aviso), llama a `dismiss` para que el modelo lo sepa. Copiado de gym.
    init(presentedWhile isPresented: @escaping () -> Bool, onDismiss dismiss: @escaping () -> Void) {
        self.init(get: isPresented, set: { if !$0 { dismiss() } })
    }
}
