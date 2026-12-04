import Presentation
import SwiftUI
import ViewModels

/// «Qué ha cambiado»: tras una respuesta o un paso marcado tarde que rehace el plan. Una fila por
/// cambio, con lo de antes tachado y lo de ahora; «Vale» la cierra.
struct ChangesSheet: View {
    let changes: TodayModel.ChangeSheet
    let dismiss: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(changes.summary)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(changes.rows.enumerated()), id: \.offset) { _, row in
                        changeRow(row)
                    }
                }
                Button(action: dismiss) {
                    Text(TodayText.ok).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier(AccessibilityID.changesOK)
            }
            .padding(20)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func changeRow(_ row: ChangeText.Row) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(row.step).font(.subheadline.weight(.semibold))
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(row.what).foregroundStyle(.secondary)
                Text(row.old).strikethrough().foregroundStyle(.secondary)
                Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                Text(row.new).fontWeight(.semibold).foregroundStyle(Theme.ok)
            }
            .font(.subheadline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
