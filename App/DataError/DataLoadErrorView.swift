import Presentation
import SwiftUI
import ViewModels

/// Los datos del iPhone no se pueden leer: en lugar de las pestañas, lo dice y ofrece reintentar.
/// Mientras tanto no se guarda nada (`AppModel`): el fichero estropeado no se machaca.
struct DataLoadErrorView: View {
    let model: AppModel
    @State private var isWorking = false

    var body: some View {
        ContentUnavailableView {
            Label(DataErrorText.loadTitle, systemImage: "exclamationmark.triangle")
        } description: {
            Text(DataErrorText.loadMessage)
        } actions: {
            Button(DataErrorText.retry) {
                isWorking = true
                Task {
                    await model.start()
                    isWorking = false
                }
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(AccessibilityID.dataRetry)
            if isWorking { ProgressView() }
        }
        .disabled(isWorking)
    }
}
