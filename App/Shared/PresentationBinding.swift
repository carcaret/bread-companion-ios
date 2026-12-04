import SwiftUI

extension Binding where Value == Bool {
    /// Una hoja o un aviso que se ve mientras `isPresented` y, al cerrarlo el usuario (deslizar,
    /// un botón del aviso), llama a `dismiss` para que el modelo lo sepa. Como el de gym, pero con
    /// las funciones del hilo principal: SwiftUI lee y escribe el `Binding` desde él, y los modelos
    /// que consultan son `@MainActor`.
    @MainActor
    init(presentedWhile isPresented: @escaping @MainActor () -> Bool, onDismiss dismiss: @escaping @MainActor () -> Void) {
        self.init(
            get: { MainActor.assumeIsolated { isPresented() } },
            set: { newValue in MainActor.assumeIsolated { if !newValue { dismiss() } } }
        )
    }
}
