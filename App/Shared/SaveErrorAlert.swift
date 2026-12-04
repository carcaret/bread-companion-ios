import Presentation
import SwiftUI
import ViewModels

extension View {
    /// El aviso de que el último cambio no se pudo guardar, con el error y «Vale». Va en la raíz y
    /// también dentro de cada hoja: con una hoja abierta, el de la raíz no se puede enseñar.
    func saveErrorAlert(_ model: AppModel) -> some View {
        alert(DataErrorText.saveTitle,
              isPresented: Binding(presentedWhile: { model.saveError != nil }, onDismiss: { model.dismissSaveError() }),
              presenting: model.saveError) { _ in
            Button(DataErrorText.ok) { model.dismissSaveError() }
                .accessibilityIdentifier(AccessibilityID.saveErrorOK)
        } message: { error in
            Text(error)
        }
    }
}
