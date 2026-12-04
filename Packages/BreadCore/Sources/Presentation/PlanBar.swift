import Domain

/// La barra de tiempo de «Tu plan», como la de la maqueta: de una hora redonda antes del primer
/// paso a otra después de que el pan esté listo, con las manos, las esperas, la nevera, el horno y
/// los ratos en que no puedes. Las posiciones van de 0 (el principio de la barra) a 1 (el final).
public struct PlanBar: Equatable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// Un paso con manos (una marca en su hora: `from == to`).
        case hands
        /// Una espera fuera de la nevera.
        case wait
        case fridge
        case oven
        /// Un hueco: de los ajustes o solo de este plan.
        case blocked
    }

    public struct Segment: Equatable, Sendable {
        public let kind: Kind
        public let from: Double
        public let to: Double

        public init(kind: Kind, from: Double, to: Double) {
            self.kind = kind
            self.from = from
            self.to = to
        }
    }

    /// Una hora del eje: «8», «12», «0»… Solo la hora, para que en su sitio no se pisen.
    public struct Tick: Equatable, Sendable {
        public let fraction: Double
        public let label: String
    }

    /// En este orden, para pintarlos unos encima de otros: los huecos, las esperas y el horno (por
    /// orden de los pasos) y, encima, las manos.
    public let segments: [Segment]
    public let ticks: [Tick]
    /// El día del principio y del final de la barra («vie», «sáb»), bajo la primera y la última hora.
    public let startDay: String
    public let endDay: String

    /// Horas entre marcas del eje que se prueban, de menos a más: la primera con la que la barra
    /// tiene `maxIntervals` tramos o menos.
    static let tickHours = [1, 2, 3, 4, 6, 8, 12, 24]
    static let maxIntervals = 8

    public init(plan: Plan, request: PlanRequest) {
        let first = plan.steps.map(\.start).min() ?? plan.ready
        let ready = plan.ready
        let offset = first.utcOffsetSeconds
        // En segundos de la hora local (la del primer paso), donde una hora redonda es múltiplo de 3600.
        let localFirst = first.secondsSinceEpoch + offset
        let localReady = Swift.max(ready.secondsSinceEpoch + offset, localFirst + 1)
        var hours = Self.tickHours.last ?? 24
        var start = 0
        var end = 0
        for candidate in Self.tickHours {
            let step = candidate * 3600
            let from = Self.floor(localFirst, step)
            let to = Self.floor(localReady + step - 1, step)
            hours = candidate
            start = from
            end = to
            if (to - from) / step <= Self.maxIntervals { break }
        }
        let total = Double(end - start)
        let startInstant = Instant(secondsSinceEpoch: start - offset, utcOffsetSeconds: offset)
        let endInstant = Instant(secondsSinceEpoch: end - offset, utcOffsetSeconds: offset)
        func position(_ instant: Instant) -> Double {
            Double(instant.secondsSinceEpoch + offset - start) / total
        }

        let blocked = blockedSpans(request.gaps, extra: request.extraBlocked, from: startInstant, to: endInstant,
                                   utcOffset: request.utcOffsets.seconds(on:))
            .map { Segment(kind: .blocked, from: position($0.start), to: position($0.end)) }
        var spans: [Segment] = []
        var hands: [Segment] = []
        for step in plan.steps {
            let begin = step.start
            let finish = step.start.adding(minutes: step.minutes)
            switch step.kind {
            case .control: continue
            case .oven:
                spans.append(Segment(kind: .oven, from: position(begin), to: position(finish)))
            case .wait:
                guard step.minutes > 0 else { continue }
                spans.append(Segment(kind: step.place == .fridge ? .fridge : .wait, from: position(begin), to: position(finish)))
            case .hands:
                hands.append(Segment(kind: .hands, from: position(begin), to: position(begin)))
                // Un refresco o el fermento de víspera: tras la mezcla, su espera.
                if step.minutes > step.attendedMinutes {
                    let waitStart = begin.adding(minutes: step.attendedMinutes)
                    spans.append(Segment(kind: step.place == .fridge ? .fridge : .wait, from: position(waitStart), to: position(finish)))
                }
            }
        }
        segments = blocked + spans + hands

        let count = (end - start) / (hours * 3600)
        ticks = (0...count).map { index in
            let local = start + index * hours * 3600
            let instant = Instant(secondsSinceEpoch: local - offset, utcOffsetSeconds: offset)
            return Tick(fraction: Double(index) / Double(count), label: "\(instant.localTime.hour)")
        }
        startDay = TimeText.weekdayShort(startInstant.localDate)
        endDay = TimeText.weekdayShort(endInstant.localDate)
    }

    /// Dónde empieza (desde el borde izquierdo) la etiqueta de una hora: centrada en su sitio de la
    /// barra (`fraction × barWidth`) y, en los extremos, pegada al borde sin salirse.
    public static func labelOffset(fraction: Double, labelWidth: Double, barWidth: Double) -> Double {
        let centered = fraction * barWidth - labelWidth / 2
        return Swift.min(Swift.max(centered, 0), Swift.max(barWidth - labelWidth, 0))
    }

    /// `value` redondeado hacia abajo a un múltiplo de `step` (también con negativos).
    private static func floor(_ value: Int, _ step: Int) -> Int {
        value >= 0 ? value / step * step : -((-value + step - 1) / step) * step
    }
}
