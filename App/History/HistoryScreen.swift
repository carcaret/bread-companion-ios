import Presentation
import SwiftUI
import ViewModels

/// «Historial»: las horneadas pasadas, la más reciente primero, con la primera línea de su nota.
struct HistoryScreen: View {
    let model: HistoryModel

    var body: some View {
        List {
            ForEach(model.rows) { row in
                NavigationLink(value: row.id) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(row.recipe)
                        Text([row.date, row.note].compactMap(\.self).joined(separator: " · "))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    .frame(minHeight: TouchTarget.minimum, alignment: .leading)
                }
                .accessibilityIdentifier(AccessibilityID.historyRow(row.id))
            }
        }
        .overlay {
            if model.rows.isEmpty {
                ContentUnavailableView(HistoryText.empty, systemImage: "book.closed", description: Text(HistoryText.emptyHint))
            }
        }
        .navigationTitle(TabText.history)
        .navigationDestination(for: String.self) { id in
            if let detail = model.detail(id: id) {
                BakeDetail(detail: detail)
            }
        }
    }
}
