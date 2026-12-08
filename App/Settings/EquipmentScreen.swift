import Presentation
import SwiftUI
import ViewModels

/// «Equipo»: los panes sueltos que caben a la vez en el horno, las ollas y los moldes (cuántos y de
/// qué tamaño).
struct EquipmentScreen: View {
    let model: SettingsModel

    var body: some View {
        List {
            Section {
                Stepper(value: savingBinding(model.loose) { await model.setLoose($0) }, in: 1...6) {
                    LabeledContent(SettingsText.loose, value: "\(model.loose)")
                }
                Stepper(value: savingBinding(model.pots) { await model.setPots($0) }, in: 0...6) {
                    LabeledContent(SettingsText.pots, value: "\(model.pots)")
                }
                Stepper(value: savingBinding(model.moldCount) { await model.setMolds(count: $0, centimeters: model.moldCentimeters) },
                        in: 0...6) {
                    LabeledContent(SettingsText.molds,
                                   value: SettingsText.molds(count: model.moldCount, centimeters: model.moldCentimeters))
                }
                if model.moldCount > 0 {
                    Stepper(value: savingBinding(model.moldCentimeters) { await model.setMolds(count: model.moldCount, centimeters: $0) },
                            in: 10...40) {
                        LabeledContent(SettingsText.moldSize, value: SettingsText.centimeters(model.moldCentimeters))
                    }
                }
            }
        }
        .navigationTitle(SettingsText.equipmentSection)
    }
}
