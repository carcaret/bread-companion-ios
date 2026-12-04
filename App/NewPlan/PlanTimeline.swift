import Presentation
import SwiftUI

/// La barra de tiempo de «Tu plan», como la de la maqueta: los huecos rayados de fondo, las esperas
/// y la nevera como una franja fina, el horno como un bloque y una marca en cada paso con manos.
/// Debajo, las horas y la leyenda (solo de lo que sale).
struct PlanTimeline: View {
    let bar: PlanBar

    private static let height: CGFloat = 34
    private static let handWidth: CGFloat = 6

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Canvas { context, size in
                draw(in: &context, size: size)
            }
            .frame(height: Self.height)
            .background(Color(uiColor: .tertiarySystemFill), in: .rect(cornerRadius: 6))
            VStack(spacing: 0) {
                TickRow(fractions: bar.ticks.map(\.fraction)) {
                    ForEach(Array(bar.ticks.enumerated()), id: \.offset) { _, tick in
                        Text(tick.label).fixedSize()
                    }
                }
                // El día, bajo la primera y la última hora (que van pegadas a los bordes).
                HStack {
                    Text(bar.startDay)
                    Spacer(minLength: 0)
                    Text(bar.endDay)
                }
            }
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            legend
                .padding(.top, 2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(NewPlanText.timelineLabel)
        .accessibilityIdentifier(AccessibilityID.newPlanTimeline)
    }

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let width = size.width
        for segment in bar.segments {
            let x = segment.from * width
            let length = max((segment.to - segment.from) * width, 0)
            switch segment.kind {
            case .blocked:
                let rect = CGRect(x: x, y: 0, width: length, height: size.height)
                context.fill(Path(roundedRect: rect, cornerRadius: 4), with: .color(Self.blocked))
                stripes(in: rect, context: &context)
            case .wait, .fridge:
                let rect = CGRect(x: x, y: 13, width: length, height: 8)
                context.fill(Path(roundedRect: rect, cornerRadius: 4), with: .color(Self.color(segment.kind)))
            case .oven:
                let rect = CGRect(x: x, y: 7, width: max(length, 3), height: 20)
                context.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(Self.oven))
            case .hands:
                let center = min(max(x, Self.handWidth / 2), width - Self.handWidth / 2)
                let rect = CGRect(x: center - Self.handWidth / 2, y: 7, width: Self.handWidth, height: 20)
                context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(.accentColor))
            }
        }
    }

    /// Las rayas de un hueco, como en la maqueta.
    private func stripes(in rect: CGRect, context: inout GraphicsContext) {
        var inner = context
        inner.clip(to: Path(roundedRect: rect, cornerRadius: 4))
        var path = Path()
        var x = rect.minX - rect.height
        while x < rect.maxX {
            path.move(to: CGPoint(x: x, y: rect.maxY))
            path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            x += 8
        }
        inner.stroke(path, with: .color(Self.stripe), lineWidth: 3)
    }

    private var legend: some View {
        let kinds: [PlanBar.Kind] = [.hands, .wait, .fridge, .oven, .blocked]
            .filter { kind in bar.segments.contains { $0.kind == kind } }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { ForEach(kinds, id: \.self) { LegendItem(kind: $0) } }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 12) { ForEach(kinds.prefix(3), id: \.self) { LegendItem(kind: $0) } }
                HStack(spacing: 12) { ForEach(kinds.dropFirst(3), id: \.self) { LegendItem(kind: $0) } }
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    static func color(_ kind: PlanBar.Kind) -> Color {
        switch kind {
        case .hands: .accentColor
        case .wait: wait
        case .fridge: fridge
        case .oven: oven
        case .blocked: blocked
        }
    }

    // Los colores de la maqueta.
    private static let wait = Color(red: 0xE6 / 255, green: 0xCD / 255, blue: 0xB8 / 255)
    private static let fridge = Color(red: 0xA9 / 255, green: 0xC8 / 255, blue: 0xE8 / 255)
    private static let oven = Color(red: 0xC0 / 255, green: 0x39 / 255, blue: 0x2B / 255).opacity(0.8)
    private static let blocked = Color(red: 0xDC / 255, green: 0xDC / 255, blue: 0xE3 / 255)
    private static let stripe = Color(red: 0xEC / 255, green: 0xEC / 255, blue: 0xF1 / 255)
}

/// Las horas bajo la barra: cada una centrada en su sitio (`PlanBar.labelOffset`), no repartidas.
private struct TickRow: Layout {
    let fractions: [Double]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
        return CGSize(width: proposal.width ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            let fraction = fractions.indices.contains(index) ? fractions[index] : 0
            let x = PlanBar.labelOffset(fraction: fraction, labelWidth: size.width, barWidth: bounds.width)
            subview.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY), proposal: ProposedViewSize(size))
        }
    }
}

/// Una entrada de la leyenda: su color y qué es.
private struct LegendItem: View {
    let kind: PlanBar.Kind

    var body: some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2)
                .fill(PlanTimeline.color(kind))
                .frame(width: 10, height: 10)
            Text(text)
        }
    }

    private var text: String {
        switch kind {
        case .hands: NewPlanText.legendHands
        case .wait: NewPlanText.legendWait
        case .fridge: NewPlanText.legendFridge
        case .oven: NewPlanText.legendOven
        case .blocked: NewPlanText.legendBlocked
        }
    }
}
