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
    @Environment(\.dynamicTypeSize) private var typeSize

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
                // En fila, los tres del mismo alto aunque «Se ha pasado» lleve su pista debajo. Con
                // letra de accesibilidad no caben a lo ancho: uno debajo de otro.
                answersLayout {
                    ForEach(Self.answers, id: \.self) { option in
                        answerButton(option)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
        }
        // Con letra de accesibilidad, a media altura no se ven las respuestas: la hoja entera.
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .disabled(isAnswering)
    }

    private var answersLayout: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
    }

    /// Relleno morado y letra blanca: con el fondo claro del morado («bordered») se leían pálidas
    /// sobre la hoja, en claro y en oscuro. Esquinas redondeadas y no cápsula, que con dos líneas
    /// se ve como un óvalo.
    private func answerButton(_ option: ControlAnswer) -> some View {
        Button {
            isAnswering = true
            Task { await answer(option) }
        } label: {
            VStack(spacing: 2) {
                Text(ControlText.answerLabel(option)).font(.body.weight(.semibold))
                if let hint = ControlText.answerHint(option) {
                    Text(hint).font(.caption).opacity(0.9)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 56, maxHeight: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: 14))
        .tint(Theme.control)
        .accessibilityIdentifier(AccessibilityID.controlAnswer(option.rawValue))
    }
}
