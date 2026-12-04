import Adapters
import Domain
import Foundation
import Testing

@Suite("Reloj del sistema")
struct SystemClockTests {
    private let madrid = TimeZone(identifier: "Europe/Madrid")!

    private func date(_ year: Int, _ month: Int, _ day: Int) -> LocalDate {
        LocalDate(year: year, month: month, day: day)!
    }

    @Test("ahora lleva la diferencia con UTC de la zona en ese momento")
    func nowCarriesOffset() {
        // 2026-10-02 20:55 UTC: las 22:55 en Madrid (horario de verano).
        let clock = SystemClock(timeZone: madrid, now: { Date(timeIntervalSince1970: 1_790_974_500) })
        let now = clock.now()
        #expect(now.secondsSinceEpoch == 1_790_974_500)
        #expect(now.utcOffsetSeconds == 7200)
        #expect(now.localDate == date(2026, 10, 2))
        #expect(now.localTime.hour == 22 && now.localTime.minute == 55)
    }

    @Test("el cambio de hora del 25 de octubre da dos diferencias: 7200 y luego 3600")
    func offsetsAcrossDaylightSavingChange() {
        let clock = SystemClock(timeZone: madrid)
        let offsets = clock.utcOffsets(from: date(2026, 10, 22), days: 7)
        #expect(offsets.changes == [
            UTCOffsets.Change(from: date(2026, 10, 22), seconds: 7200),
            UTCOffsets.Change(from: date(2026, 10, 25), seconds: 3600),
        ])
        #expect(offsets.seconds(on: date(2026, 10, 24)) == 7200)
        #expect(offsets.seconds(on: date(2026, 10, 28)) == 3600)
    }

    @Test("sin cambio de hora, una sola diferencia")
    func offsetsWithoutChange() {
        let clock = SystemClock(timeZone: madrid)
        let offsets = clock.utcOffsets(from: date(2026, 10, 1), days: 5)
        #expect(offsets.changes == [UTCOffsets.Change(from: date(2026, 10, 1), seconds: 7200)])
    }

    @Test("cero días: la diferencia del primero igualmente")
    func zeroDays() {
        let clock = SystemClock(timeZone: madrid)
        let offsets = clock.utcOffsets(from: date(2026, 12, 4), days: 0)
        #expect(offsets.changes == [UTCOffsets.Change(from: date(2026, 12, 4), seconds: 3600)])
    }
}
