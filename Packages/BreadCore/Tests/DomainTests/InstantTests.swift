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
}
