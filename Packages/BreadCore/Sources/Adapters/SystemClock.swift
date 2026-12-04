import Application
import Domain
import Foundation

/// El reloj del iPhone: la hora del sistema con la diferencia con UTC de su zona horaria.
public struct SystemClock: Clock {
    private let timeZone: TimeZone
    private let currentDate: @Sendable () -> Date

    public init(timeZone: TimeZone, now: @escaping @Sendable () -> Date = Date.init) {
        self.timeZone = timeZone
        currentDate = now
    }

    public func now() -> Instant {
        let date = currentDate()
        return Instant(secondsSinceEpoch: Int(date.timeIntervalSince1970.rounded(.down)),
                       utcOffsetSeconds: timeZone.secondsFromGMT(for: date))
    }

    /// Un cambio por cada día en que la diferencia con UTC a mediodía local no es la del día
    /// anterior; el primero, siempre (aunque `days` sea 0). A mediodía, para no caer en la hora que
    /// se salta o se repite al cambiar la hora (de madrugada).
    public func utcOffsets(from: LocalDate, days: Int) -> UTCOffsets {
        var changes: [(from: LocalDate, seconds: Int)] = []
        for index in 0..<max(1, days) {
            let date = from.adding(days: index)
            let seconds = timeZone.secondsFromGMT(for: noon(date))
            if changes.last?.seconds != seconds { changes.append((from: date, seconds: seconds)) }
        }
        return UTCOffsets(changes)
    }

    /// Las 12:00 de ese día en la zona del reloj.
    private func noon(_ date: LocalDate) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let components = DateComponents(year: date.year, month: date.month, day: date.day, hour: 12)
        guard let noon = calendar.date(from: components) else {
            preconditionFailure("El calendario gregoriano no da el mediodía de \(date.iso)")
        }
        return noon
    }
}
