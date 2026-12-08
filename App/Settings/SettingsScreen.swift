import Presentation
import SwiftUI
import ViewModels

/// «Ajustes»: los huecos en que no se puede actuar (añadir, tocar para editar, deslizar para borrar),
/// la casa por defecto de cada plan, el horno con la luz, el equipo, la copia en GitHub y Home
/// Assistant (el termómetro del horno con la luz). Cada cambio se guarda al momento.
struct SettingsScreen: View {
    let model: SettingsModel
    let sync: SyncModel
    let homeAssistant: HomeAssistantModel
    @State private var isAddingGap = false
    @State private var isConfirmingDownload = false

    private static let celsiusRange = 10.0...35.0
    private static let ovenLightRange = 15.0...45.0

    var body: some View {
        List {
            Section(SettingsText.gapsSection) {
                ForEach(model.gaps) { gap in
                    NavigationLink(value: gap.id) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(gap.name)
                            Text(gap.detail).font(.footnote).foregroundStyle(.secondary)
                        }
                        .frame(minHeight: TouchTarget.minimum, alignment: .leading)
                    }
                    .accessibilityIdentifier(AccessibilityID.gapRow(gap.id))
                    .swipeActions {
                        Button(SettingsText.delete, systemImage: "trash") {
                            Task { await model.deleteGap(id: gap.id) }
                        }
                        .tint(.red)
                    }
                }
                Button {
                    isAddingGap = true
                } label: {
                    Label(SettingsText.addGap, systemImage: "plus")
                        .frame(minHeight: TouchTarget.minimum)
                }
                .accessibilityIdentifier(AccessibilityID.settingsAddGap)
            }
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
            } header: {
                Text(SettingsText.homeSection)
            } footer: {
                Text(SettingsText.homeFooter)
            }
            Section(SettingsText.equipmentSection) {
                Stepper(value: binding(model.loose) { await model.setLoose($0) }, in: 1...6) {
                    LabeledContent(SettingsText.loose, value: "\(model.loose)")
                }
                Stepper(value: binding(model.pots) { await model.setPots($0) }, in: 0...6) {
                    LabeledContent(SettingsText.pots, value: "\(model.pots)")
                }
                Stepper(value: binding(model.moldCount) { await model.setMolds(count: $0, centimeters: model.moldCentimeters) },
                        in: 0...6) {
                    LabeledContent(SettingsText.molds,
                                   value: SettingsText.molds(count: model.moldCount, centimeters: model.moldCentimeters))
                }
                if model.moldCount > 0 {
                    Stepper(value: binding(model.moldCentimeters) { await model.setMolds(count: model.moldCount, centimeters: $0) },
                            in: 10...40) {
                        LabeledContent(SettingsText.moldSize, value: SettingsText.centimeters(model.moldCentimeters))
                    }
                }
            }
            SyncSection(sync: sync, isConfirmingDownload: $isConfirmingDownload)
            HomeAssistantSection(model: homeAssistant)
        }
        .syncAlerts(sync, isConfirmingDownload: $isConfirmingDownload)
        .navigationTitle(TabText.settings)
        .navigationDestination(for: String.self) { id in
            GapEditor(model: model, gapID: id)
        }
        .navigationDestination(isPresented: $isAddingGap) {
            GapEditor(model: model, gapID: nil)
        }
    }

    private func celsiusStepper(_ title: String, value: Double, in range: ClosedRange<Double>,
                                set: @escaping @MainActor (Double) async -> Void) -> some View {
        Stepper(value: binding(value, set: set), in: range) {
            LabeledContent(title, value: SettingsText.celsius(value))
        }
    }

    /// Un valor del modelo que, al cambiarlo, se guarda.
    private func binding<Value: Sendable>(_ value: Value, set: @escaping @MainActor (Value) async -> Void) -> Binding<Value> {
        Binding(get: { value }, set: { newValue in
            MainActor.assumeIsolated { _ = Task { await set(newValue) } }
        })
    }
}
