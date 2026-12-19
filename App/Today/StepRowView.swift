import Domain
import Presentation
import SwiftUI
import ViewModels

/// Un paso de «Hoy»: la hora, la marca (✔ hecho, ● ahora, ◐ en marcha, ○ pendiente, ◆ control) y
/// el título. Tocar la cabecera lo despliega con sus líneas, «¿Por qué?» plegado y «Ver en la guía».
/// El paso de ahora lleva su botón a la vista: «Hecho» si es con manos, «Mirar» si es un control.
/// Si es con manos y aún no toca, en vez de «Hecho» dice a qué hora toca. Una espera en el horno con
/// luz que no ha acabado lleva además «Sin horno»; una a temperatura ambiente que puede ir al horno,
/// «Al horno con luz»; la fermentación final que puede ir a la nevera, «A la nevera».
struct StepRowView: View {
    let row: TodayModel.StepRow
    let isExpanded: Bool
    let toggle: () -> Void
    let markDone: () -> Void
    let look: () -> Void
    let withoutOvenLight: () -> Void
    let toOvenLight: () -> Void
    let toFridge: () -> Void
    /// Abre la entrada de la guía del paso; `nil` si no tiene (o no está en la guía).
    let openGuide: (() -> Void)?
    @State private var showsWhy = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// La columna de la hora y la de la marca crecen con la letra: con anchos fijos, la marca se
    /// cortaba con letra grande.
    @ScaledMetric(relativeTo: .subheadline) private var timeWidth: CGFloat = 46
    @ScaledMetric(relativeTo: .body) private var markWidth: CGFloat = 18
    private static let columnSpacing: CGFloat = 10

    /// Lo de debajo del título empieza donde él: tras la hora y la marca con sus separaciones.
    private var titleInset: CGFloat { timeWidth + markWidth + 2 * Self.columnSpacing }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if isExpanded { details.transition(.opacity) }
            if let action = row.action { actionButton(action) }
            if let due = row.due { dueLabel(due) }
            if row.canGoWithoutOvenLight { withoutOvenLightButton }
            if row.canGoToOvenLight {
                placeButton(TodayText.toOvenLight, systemImage: "oven", identifier: AccessibilityID.todayToOvenLight(row.id.rawValue),
                            action: toOvenLight)
            }
            if row.canGoToFridge {
                placeButton(TodayText.toFridge, systemImage: "refrigerator", identifier: AccessibilityID.todayToFridge(row.id.rawValue),
                            action: toFridge)
            }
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
            HStack(alignment: .firstTextBaseline, spacing: Self.columnSpacing) {
                Text(row.time)
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(minWidth: timeWidth, alignment: .leading)
                // El estado ya lo dice el valor de accesibilidad: VoiceOver no lee el glifo.
                Text(mark)
                    .foregroundStyle(markColor)
                    .frame(width: markWidth)
                    .accessibilityHidden(true)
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
        .accessibilityIdentifier(AccessibilityID.todayStep(row.id.rawValue))
    }

    // MARK: - Desplegado

    private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Por posición: un paso puede repetir una línea.
            ForEach(Array(row.lines.enumerated()), id: \.offset) { _, line in
                Text(line).font(.subheadline)
            }
            if case .done(let time?) = row.state {
                Text(TodayText.doneAt(time)).font(.subheadline).foregroundStyle(.secondary)
            }
            if let why = row.why {
                whyButton
                if showsWhy {
                    Text(why)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .transition(.opacity)
                }
            }
            if let openGuide {
                // La zona de toque (44 pt) va en la etiqueta: fuera del botón solo agranda el hueco.
                Button(action: openGuide) {
                    Text(TodayText.seeInGuide)
                        .font(.subheadline)
                        .frame(maxWidth: .infinity, minHeight: TouchTarget.minimum, alignment: .leading)
                        .contentShape(.rect)
                }
                .accessibilityIdentifier(AccessibilityID.todayGuide(row.id.rawValue))
            }
        }
        .padding(.leading, titleInset)
        .padding(.bottom, 6)
    }

    /// «¿Por qué?», plegado: como la cabecera del paso, la fila entera se toca (44 pt) y la flecha gira.
    private var whyButton: some View {
        Button {
            withAnimation(reduceMotion ? nil : .snappy) { showsWhy.toggle() }
        } label: {
            HStack(spacing: 6) {
                Text(TodayText.why).font(.subheadline)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .rotationEffect(.degrees(showsWhy ? 90 : 0))
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
            }
            .frame(minHeight: TouchTarget.minimum)
            .contentShape(.rect)
        }
        .accessibilityValue(TodayText.expansion(showsWhy))
        .accessibilityIdentifier(AccessibilityID.todayWhy(row.id.rawValue))
    }

    // MARK: - Botón de ahora

    private func actionButton(_ action: TodayModel.Action) -> some View {
        let isDone = action == .markDone
        return Button(isDone ? TodayText.markDone : TodayText.look, action: isDone ? markDone : look)
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(isDone ? Color.accentColor : Theme.control)
            .accessibilityIdentifier(isDone ? AccessibilityID.todayMarkDone : AccessibilityID.todayLook)
            .padding(.leading, titleInset)
            .padding(.bottom, 8)
    }

    /// «Sin horno»: pregunta si solo esta espera o todo el pan (`TodayScreen`).
    private var withoutOvenLightButton: some View {
        Button(TodayText.withoutOvenLight, systemImage: "oven", action: withoutOvenLight)
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityIdentifier(AccessibilityID.todayWithoutOvenLight(row.id.rawValue))
            .padding(.leading, titleInset)
            .padding(.bottom, 8)
    }

    /// «Al horno con luz» o «A la nevera»: la espera va ahí desde ahora (sin preguntar: es lo que se toca).
    private func placeButton(_ title: String, systemImage: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: systemImage, action: action)
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityIdentifier(identifier)
            .padding(.leading, titleInset)
            .padding(.bottom, 8)
    }

    /// «Toca a las 07:30», donde iría «Hecho».
    private func dueLabel(_ due: String) -> some View {
        Text(due)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier(AccessibilityID.todayDue)
            .padding(.leading, titleInset)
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
