import Presentation
import SwiftUI
import ViewModels

/// «Cuándo no puedo actuar»: los huecos (añadir, tocar para editar, deslizar para borrar).
struct GapsScreen: View {
    let model: SettingsModel
    @State private var isAddingGap = false

    var body: some View {
        List {
            Section {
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
        }
        .navigationTitle(SettingsText.gapsSection)
        .navigationDestination(for: String.self) { id in
            GapEditor(model: model, gapID: id)
        }
        .navigationDestination(isPresented: $isAddingGap) {
            GapEditor(model: model, gapID: nil)
        }
    }
}
