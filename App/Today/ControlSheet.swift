import Domain
import Presentation
import SwiftUI
import ViewModels

/// La hoja de un control: la pregunta, las señales que mirar y las tres respuestas en fila. Al
/// responder, «Hoy» la cierra (o la cambia por «Qué ha cambiado», si el plan cambia).
struct ControlSheet: View {
    let row: TodayModel.StepRow
    let answer: @MainActor (ControlAnswer) async -> Void
    @State private var isAnswering = false

    private static let answers: [ControlAnswer] = [.ready, .notYet, .overdone]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(row.title)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                if !row.lines.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(TodayText.signals)
                            .font(.footnote)
                            .textCase(.uppercase)
                            .foregroundStyle(.secondary)
                        ForEach(row.lines, id: \.self) { signal in
                            Label(signal, systemImage: "eye")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                // Los tres del mismo alto, aunque «Se ha pasado» lleve su pista debajo.
                HStack(spacing: 8) {
                    ForEach(Self.answers, id: \.self) { option in
                        answerButton(option)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .disabled(isAnswering)
    }

    private func answerButton(_ option: ControlAnswer) -> some View {
        Button {
            isAnswering = true
            Task { await answer(option) }
        } label: {
            VStack(spacing: 2) {
                Text(ControlText.answerLabel(option)).font(.body.weight(.semibold))
                if let hint = ControlText.answerHint(option) {
                    Text(hint).font(.caption).foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 56, maxHeight: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(Theme.control)
        .accessibilityIdentifier(AccessibilityID.controlAnswer(option.rawValue))
    }
}
