import Presentation
import SwiftUI
import ViewModels

/// «Qué ha cambiado»: tras una respuesta o un paso marcado tarde que rehace el plan. Los cambios de
/// cada paso juntos bajo su título, con lo de antes tachado y lo de ahora; «Vale», siempre a la
/// vista abajo, la cierra.
struct ChangesSheet: View {
    let changes: TodayModel.ChangeSheet
    let dismiss: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(changes.summary)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(group.step).font(.subheadline.weight(.semibold))
                        ForEach(Array(group.rows.enumerated()), id: \.offset) { _, row in
                            changeLine(row)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(20)
        }
        // Con muchos cambios la lista no cabe: el botón no se va con ella.
        .safeAreaBar(edge: .bottom) {
            Button(action: dismiss) {
                Text(TodayText.ok).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityIdentifier(AccessibilityID.changesOK)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    /// Las filas seguidas del mismo paso, juntas.
    private var groups: [(step: String, rows: [ChangeText.Row])] {
        var groups: [(step: String, rows: [ChangeText.Row])] = []
        for row in changes.rows {
            if let last = groups.indices.last, groups[last].step == row.step {
                groups[last].rows.append(row)
            } else {
                groups.append((row.step, [row]))
            }
        }
        return groups
    }

    private func changeLine(_ row: ChangeText.Row) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(row.what).foregroundStyle(.secondary)
            Text(row.old).strikethrough().foregroundStyle(.secondary)
            Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(row.new).fontWeight(.semibold).foregroundStyle(Theme.ok)
        }
        .font(.subheadline)
    }
}
