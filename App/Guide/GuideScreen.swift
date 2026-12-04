import Presentation
import SwiftUI
import ViewModels

/// «Guía»: las entradas por secciones («Términos», «Ideas», «Después del horno»).
struct GuideScreen: View {
    let model: GuideModel

    var body: some View {
        List {
            ForEach(model.sections) { section in
                Section(section.title) {
                    ForEach(section.entries) { entry in
                        NavigationLink(value: entry.id) {
                            Text(entry.title).frame(minHeight: TouchTarget.minimum, alignment: .leading)
                        }
                        .accessibilityIdentifier(AccessibilityID.guideEntry(entry.id))
                    }
                }
            }
        }
        .navigationTitle(TabText.guide)
        .navigationDestination(for: String.self) { id in
            if let entry = model.entry(id: id) {
                GuideEntryView(entry: entry)
            }
        }
    }
}
