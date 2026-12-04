import Presentation
import SwiftUI
import ViewModels

extension View {
    /// El aviso de que el último cambio no se pudo guardar, con el error y «Vale». Va en la raíz y
    /// también dentro de cada hoja: con una hoja abierta, el de la raíz no se puede enseñar. Solo
    /// «Vale» lo quita: si la hoja que lo enseña se cierra o se cambia por otra (la del control por
    /// «Qué ha cambiado»), SwiftUI pone el `Binding` a `false`, y el aviso tiene que seguir para que
    /// lo enseñe la hoja nueva (en iOS 26.4 desaparecía; CI, 2026-12-04).
    ///
    /// Un solo aviso a la vez: el de la raíz, con `isActive` a `false` mientras hay una hoja abierta.
    /// Con los dos activos, en iOS 26.4 el aviso de la hoja aparecía y desaparecía sin parar (vídeo
    /// del CI, 2026-12-04).
    func saveErrorAlert(_ model: AppModel, isActive: Bool = true) -> some View {
        alert(DataErrorText.saveTitle,
              isPresented: Binding(presentedWhile: { isActive && model.saveError != nil }, onDismiss: {}),
              presenting: model.saveError) { _ in
            Button(DataErrorText.ok) { model.dismissSaveError() }
                .accessibilityIdentifier(AccessibilityID.saveErrorOK)
        } message: { error in
            Text(error)
        }
    }
}
