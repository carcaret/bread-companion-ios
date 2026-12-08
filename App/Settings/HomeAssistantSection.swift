import Presentation
import SwiftUI
import ViewModels

/// «Home Assistant», en Ajustes: lo que marca el termómetro del horno con la luz (o por qué no se
/// sabe), dónde está Home Assistant, el termómetro y su aviso, y el token (que va al Llavero).
struct HomeAssistantSection: View {
    @Bindable var model: HomeAssistantModel

    var body: some View {
        Section {
            HStack(alignment: .firstTextBaseline) {
                Text(HomeAssistantText.status)
                Spacer()
                Text(model.status)
                    .foregroundStyle(model.hasProblem ? .orange : .secondary)
                    .multilineTextAlignment(.trailing)
                    .accessibilityIdentifier(AccessibilityID.homeAssistantStatus)
            }
            .frame(minHeight: TouchTarget.minimum)
            field(HomeAssistantText.url, text: $model.url, prompt: HomeAssistantText.urlPrompt, id: AccessibilityID.homeAssistantURL,
                  keyboard: .URL)
            field(HomeAssistantText.thermometer, text: $model.thermometer, prompt: HomeAssistantText.thermometerPrompt,
                  id: AccessibilityID.homeAssistantThermometer)
            field(HomeAssistantText.alert, text: $model.alert, prompt: HomeAssistantText.alertPrompt,
                  id: AccessibilityID.homeAssistantAlert)
            LabeledContent(HomeAssistantText.token) {
                SecureField(HomeAssistantText.token, text: $model.token, prompt: Text(HomeAssistantText.tokenPrompt))
                    .multilineTextAlignment(.trailing)
                    .textContentType(.password)
                    .accessibilityIdentifier(AccessibilityID.homeAssistantToken)
            }
            .frame(minHeight: TouchTarget.minimum)
            Button {
                Task { await model.configure() }
            } label: {
                Label(HomeAssistantText.save, systemImage: "thermometer.medium")
                    .frame(minHeight: TouchTarget.minimum)
            }
            .disabled(!model.canSave || model.isWorking)
            .accessibilityIdentifier(AccessibilityID.homeAssistantSave)
        } header: {
            Text(HomeAssistantText.section)
        } footer: {
            Text(HomeAssistantText.footer)
        }
    }

    /// Un campo de texto con su nombre delante, sin mayúsculas ni correcciones (son una dirección y
    /// nombres de Home Assistant).
    private func field(_ title: String, text: Binding<String>, prompt: String, id: String,
                       keyboard: UIKeyboardType = .default) -> some View {
        LabeledContent(title) {
            TextField(title, text: text, prompt: Text(prompt))
                .keyboardType(keyboard)
                .multilineTextAlignment(.trailing)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier(id)
        }
        .frame(minHeight: TouchTarget.minimum)
    }
}
