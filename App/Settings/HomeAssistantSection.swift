import Presentation
import SwiftUI
import ViewModels

/// La pantalla «Home Assistant» de Ajustes.
struct HomeAssistantScreen: View {
    let model: HomeAssistantModel

    var body: some View {
        List {
            HomeAssistantSection(model: model)
        }
        .navigationTitle(HomeAssistantText.section)
    }
}

/// «Home Assistant»: lo que marca el termómetro del horno con la luz (o por qué no se sabe), dónde
/// está Home Assistant, el termómetro y su aviso, y el token (que va al Llavero); una vez
/// configurado, eso va plegado en «Conexión», porque se toca una vez.
struct HomeAssistantSection: View {
    @Bindable var model: HomeAssistantModel
    @State private var showsConnection = false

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
            if model.isConfigured {
                DisclosureGroup(HomeAssistantText.connection, isExpanded: $showsConnection) {
                    connection
                }
                .frame(minHeight: TouchTarget.minimum)
            } else {
                connection
            }
        } footer: {
            Text(HomeAssistantText.footer)
        }
    }

    /// Dónde está Home Assistant, el termómetro, el aviso, el token y «Guardar y probar».
    @ViewBuilder private var connection: some View {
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
