import Presentation
import SwiftUI
import ViewModels

/// «Temperaturas»: la casa de día y de noche que propone cada plan, y el horno con la luz.
struct TemperaturesScreen: View {
    let model: SettingsModel

    private static let celsiusRange = 10.0...35.0
    private static let ovenLightRange = 15.0...45.0

    var body: some View {
        List {
            Section {
                celsiusStepper(SettingsText.homeDay, value: model.home.day, in: Self.celsiusRange) {
                    await model.setHome(day: $0, night: model.home.night)
                }
                celsiusStepper(SettingsText.homeNight, value: model.home.night, in: Self.celsiusRange) {
                    await model.setHome(day: model.home.day, night: $0)
                }
                celsiusStepper(SettingsText.ovenLight, value: model.home.ovenLight, in: Self.ovenLightRange) {
                    await model.setOvenLight($0)
                }
            } footer: {
                Text(SettingsText.homeFooter)
            }
        }
        .navigationTitle(SettingsText.temperaturesRow)
    }

    private func celsiusStepper(_ title: String, value: Double, in range: ClosedRange<Double>,
                                set: @escaping @MainActor (Double) async -> Void) -> some View {
        Stepper(value: savingBinding(value, set: set), in: range) {
            LabeledContent(title, value: SettingsText.celsius(value))
        }
    }
}
