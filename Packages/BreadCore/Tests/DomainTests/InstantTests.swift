import Domain
import Testing

@Suite("Instant")
struct InstantTests {
    @Test("sumar y restar minutos")
    func minutes() throws {
        let a = try #require(Instant("2026-10-02", hour: 22, minute: 55, utcOffsetSeconds: 7200))
        #expect(a.adding(minutes: 65).localTime.hour == 0)
        #expect(a.adding(minutes: 65) - a == 65)
    }

    @Test("sumar minutos negativos retrocede, también al día anterior")
    func negativeMinutes() throws {
        let a = try #require(Instant("2026-10-02", hour: 0, minute: 10, utcOffsetSeconds: 7200))
        let before = a.adding(minutes: -30)
        #expect(before.localDate == "2026-10-01")
        #expect(before.localTime.hour == 23)
        #expect(before.localTime.minute == 40)
        #expect(before.utcOffsetSeconds == 7200)
        #expect(before - a == -30)
    }

    @Test("la resta con resultado negativo redondea hacia cero (los segundos sueltos se descartan)")
    func negativeDifferenceTruncatesTowardZero() {
        let a = Instant(secondsSinceEpoch: 1_000_000, utcOffsetSeconds: 0)
        let later = Instant(secondsSinceEpoch: 1_000_090, utcOffsetSeconds: 0)
        #expect(later - a == 1)
        #expect(a - later == -1)
        let muchLater = Instant(secondsSinceEpoch: 1_000_179, utcOffsetSeconds: 0)
        #expect(a - muchLater == -2)
    }
}
