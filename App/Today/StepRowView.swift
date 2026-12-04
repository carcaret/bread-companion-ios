import Presentation
import SwiftUI
import ViewModels

/// Un paso de «Hoy»: la hora, la marca (✔ hecho, ● ahora, ◐ en marcha, ○ pendiente, ◆ control) y
/// el título. Tocar la cabecera lo despliega con sus líneas, «¿Por qué?» plegado y «Ver en la guía».
/// El paso de ahora lleva su botón a la vista: «Hecho» si es con manos, «Mirar» si es un control.
struct StepRowView: View {
    let row: TodayModel.StepRow
    let isExpanded: Bool
    let toggle: () -> Void
    let markDone: () -> Void
    let look: () -> Void
    /// Abre la entrada de la guía del paso; `nil` si no tiene (o no está en la guía).
    let openGuide: (() -> Void)?
    @State private var showsWhy = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if isExpanded { details.transition(.opacity) }
            if let action = row.action { actionButton(action) }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(row.state == .now ? Color.accentColor.opacity(0.08) : .clear)
    }

    // MARK: - Cabecera

    private var header: some View {
        Button {
            withAnimation(reduceMotion ? nil : .snappy) { toggle() }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(row.time)
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 46, alignment: .leading)
                Text(mark)
                    .foregroundStyle(markColor)
                    .frame(width: 18)
                Text(row.title)
                    .font(row.state == .now ? .body.weight(.semibold) : .body)
                    .strikethrough(isDone)
                    .foregroundStyle(titleColor)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
            }
            .padding(.vertical, 6)
            .frame(minHeight: TouchTarget.minimum)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(TodayText.stepValue(stateLabel, expanded: isExpanded))
        .accessibilityIdentifier(AccessibilityID.todayStep(row.id))
    }

    // MARK: - Desplegado

    private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(row.lines, id: \.self) { line in
                Text(line).font(.subheadline)
            }
            if case .done(let time?) = row.state {
                Text(TodayText.doneAt(time)).font(.subheadline).foregroundStyle(.secondary)
            }
            if let why = row.why {
                DisclosureGroup(TodayText.why, isExpanded: $showsWhy) {
                    Text(why)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                }
                .font(.subheadline)
                .frame(minHeight: TouchTarget.minimum)
            }
            if let openGuide {
                Button(TodayText.seeInGuide, action: openGuide)
                    .font(.subheadline)
                    .frame(minHeight: TouchTarget.minimum)
            }
        }
        // Debajo del título: la hora (46) y la marca (18) con sus separaciones.
        .padding(.leading, 84)
        .padding(.bottom, 6)
    }

    // MARK: - Botón de ahora

    private func actionButton(_ action: TodayModel.Action) -> some View {
        let isDone = action == .markDone
        return Button(isDone ? TodayText.markDone : TodayText.look, action: isDone ? markDone : look)
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(isDone ? Color.accentColor : Theme.control)
            .accessibilityIdentifier(isDone ? AccessibilityID.todayMarkDone : AccessibilityID.todayLook)
            .padding(.leading, 84)
            .padding(.bottom, 8)
    }

    // MARK: - Estado

    private var isDone: Bool {
        if case .done = row.state { true } else { false }
    }

    private var mark: String {
        switch row.state {
        case .done: "✔"
        case .now: "●"
        case .running: "◐"
        case .pending: "○"
        case .control: "◆"
        }
    }

    private var stateLabel: String {
        switch row.state {
        case .done: TodayText.stateDone
        case .now: TodayText.stateNow
        case .running: TodayText.stateRunning
        case .pending: TodayText.statePending
        case .control: TodayText.stateControl
        }
    }

    private var markColor: Color {
        switch row.state {
        case .done: Theme.ok
        case .now, .running: .accentColor
        case .pending: .secondary
        case .control: Theme.control
        }
    }

    private var titleColor: Color {
        switch row.state {
        case .done: .secondary
        case .control: Theme.control
        case .now, .running, .pending: .primary
        }
    }
}

/// Un rato en que no se puede, entre dos pasos: rayado, como en la maqueta.
struct GapRowView: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "moon.zzz")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { Hatching() }
    }
}

/// Rayas en diagonal de 45°.
private struct Hatching: View {
    var body: some View {
        Canvas { context, size in
            var path = Path()
            var x = -size.height
            while x < size.width {
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += 12
            }
            context.stroke(path, with: .color(Color.secondary.opacity(0.12)), lineWidth: 5)
        }
        .accessibilityHidden(true)
    }
}
