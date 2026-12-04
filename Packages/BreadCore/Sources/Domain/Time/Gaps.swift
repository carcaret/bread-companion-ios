/// Una hora del reloj de pared, sin día ni zona.
public struct TimeOfDay: Codable, Sendable, Hashable, Comparable {
    public let hour: Int
    public let minute: Int

    public init(hour: Int, minute: Int) {
        self.hour = hour
        self.minute = minute
    }

    public static func < (lhs: TimeOfDay, rhs: TimeOfDay) -> Bool {
        (lhs.hour, lhs.minute) < (rhs.hour, rhs.minute)
    }
}

/// Un hueco recurrente en el que el usuario no puede actuar (dormir, trabajar).
///
/// `weekdays` usa 1 = lunes … 7 = domingo. Si `end < start` el hueco cruza la medianoche y
/// pertenece al día en que empieza: dormir del viernes va del viernes 23:30 al sábado 7:30 y
/// cuenta para el viernes.
public struct Gap: Codable, Sendable, Equatable {
    public let weekdays: Set<Int>
    public let start: TimeOfDay
    public let end: TimeOfDay

    public init(weekdays: Set<Int>, start: TimeOfDay, end: TimeOfDay) {
        self.weekdays = weekdays
        self.start = start
        self.end = end
    }
}

/// Un tramo de tiempo `[start, end)`.
public struct Span: Codable, Sendable, Equatable {
    public let start: Instant
    public let end: Instant

    public init(start: Instant, end: Instant) {
        self.start = start
        self.end = end
    }

    /// Comparten tiempo; dos tramos que solo se tocan no se solapan. Se compara el instante
    /// (`secondsSinceEpoch`), no el offset con el que se escribió.
    public func overlaps(_ other: Span) -> Bool {
        start.secondsSinceEpoch < other.end.secondsSinceEpoch && other.start.secondsSinceEpoch < end.secondsSinceEpoch
    }
}

/// Los tramos bloqueados entre `from` y `to` por los huecos y por `extra`, recortados a esa
/// ventana, ordenados y sin solapes (los que se tocan se unen).
///
/// La hora local de cada día se convierte a `Instant` con el `utcOffset` de ese día; el final de
/// un hueco que cruza la medianoche usa el offset del día siguiente, así que la noche del cambio
/// de hora sigue siendo 23:30–7:30 en hora local.
///
/// Pública para que las pantallas dibujen los huecos del plan; solo lee.
public func blockedSpans(
    _ gaps: [Gap],
    extra: [Span],
    from: Instant,
    to: Instant,
    utcOffset: (LocalDate) -> Int
) -> [Span] {
    guard from.secondsSinceEpoch < to.secondsSinceEpoch else { return [] }
    var spans = extra
    // Un hueco que empezó el día anterior puede llegar a la ventana.
    var day = from.localDate.adding(days: -1)
    let lastDay = to.localDate
    while day <= lastDay {
        let weekday = day.weekday.rawValue + 1
        for gap in gaps where gap.weekdays.contains(weekday) && gap.start != gap.end {
            let crossesMidnight = gap.end < gap.start
            let endDay = crossesMidnight ? day.adding(days: 1) : day
            if let start = Instant(day, hour: gap.start.hour, minute: gap.start.minute, utcOffsetSeconds: utcOffset(day)),
               let end = Instant(endDay, hour: gap.end.hour, minute: gap.end.minute, utcOffsetSeconds: utcOffset(endDay)) {
                spans.append(Span(start: start, end: end))
            }
        }
        day = day.adding(days: 1)
    }

    let clipped: [Span] = spans.compactMap { span in
        let start = span.start.secondsSinceEpoch >= from.secondsSinceEpoch ? span.start : from
        let end = span.end.secondsSinceEpoch <= to.secondsSinceEpoch ? span.end : to
        return start.secondsSinceEpoch < end.secondsSinceEpoch ? Span(start: start, end: end) : nil
    }
    var merged: [Span] = []
    for span in clipped.sorted(by: { $0.start.secondsSinceEpoch < $1.start.secondsSinceEpoch }) {
        if let last = merged.last, span.start.secondsSinceEpoch <= last.end.secondsSinceEpoch {
            if span.end.secondsSinceEpoch > last.end.secondsSinceEpoch { merged[merged.count - 1] = Span(start: last.start, end: span.end) }
        } else {
            merged.append(span)
        }
    }
    return merged
}
