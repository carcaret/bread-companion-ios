import Domain
import SwiftUI

/// Una entrada de la guía: su texto. Se abre desde la guía y desde «Ver en la guía» de un paso de «Hoy».
struct GuideEntryView: View {
    let entry: GuideEntry

    var body: some View {
        ScrollView {
            Text(entry.body)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 12))
                .padding(16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(entry.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
