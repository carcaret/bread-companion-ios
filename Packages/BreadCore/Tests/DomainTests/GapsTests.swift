@testable import Domain
import Testing

@Suite("Huecos y temperatura de casa")
struct GapsTests {
    private let sleep = Gap(weekdays: [1, 2, 3, 4, 5, 6, 7], start: TimeOfDay(hour: 23, minute: 30), end: TimeOfDay(hour: 7, minute: 30))

    private func at(_ date: LocalDate, _ hour: Int, _ minute: Int = 0, offset: Int = 3600) throws -> Instant {
        try #require(Instant(date, hour: hour, minute: minute, utcOffsetSeconds: offset))
    }

    @Test("dormir 23:30–7:30 bloquea la noche del viernes al sábado")
    func fridayNight() throws {
        // El 2026-12-04 es viernes; el hueco cuenta para el día en que empieza.
        let friday = Gap(weekdays: [5], start: TimeOfDay(hour: 23, minute: 30), end: TimeOfDay(hour: 7, minute: 30))
        let spans = blockedSpans([friday], extra: [], from: try at("2026-12-04", 12), to: try at("2026-12-05", 12), utcOffset: { _ in 3600 })
        #expect(spans == [Span(start: try at("2026-12-04", 23, 30), end: try at("2026-12-05", 7, 30))])
    }

    @Test("el hueco de trabajo L–V no bloquea el sábado")
    func workDoesNotBlockSaturday() throws {
        let work = Gap(weekdays: [1, 2, 3, 4, 5], start: TimeOfDay(hour: 9, minute: 0), end: TimeOfDay(hour: 18, minute: 0))
        let saturday = try blockedSpans([work], extra: [], from: at("2026-12-05", 0), to: at("2026-12-06", 0), utcOffset: { _ in 3600 })
        #expect(saturday.isEmpty)
        let friday = try blockedSpans([work], extra: [], from: at("2026-12-04", 0), to: at("2026-12-05", 0), utcOffset: { _ in 3600 })
        #expect(friday == [Span(start: try at("2026-12-04", 9), end: try at("2026-12-04", 18))])
    }

    @Test("la noche del cambio de hora (25 oct 2026) sigue siendo 23:30–7:30 en hora local")
    func daylightSavingNight() throws {
        let offset: @Sendable (LocalDate) -> Int = { $0 < "2026-10-25" ? 7200 : 3600 }
        let from = try at("2026-10-24", 12, offset: 7200)
        let to = try at("2026-10-25", 12, offset: 3600)
        let spans = blockedSpans([sleep], extra: [], from: from, to: to, utcOffset: offset)
        let start = try at("2026-10-24", 23, 30, offset: 7200)
        let end = try at("2026-10-25", 7, 30, offset: 3600)
        #expect(spans == [Span(start: start, end: end)])
        // Esa noche dura una hora más de reloj: 9 h en lugar de 8.
        #expect(end - start == 9 * 60)
    }

    @Test("se recortan a la ventana, se unen los que se tocan o solapan y entran los extra")
    func clipAndMerge() throws {
        let work = Gap(weekdays: [5], start: TimeOfDay(hour: 9, minute: 0), end: TimeOfDay(hour: 12, minute: 0))
        let extra = [
            Span(start: try at("2026-12-04", 12), end: try at("2026-12-04", 13)),
            Span(start: try at("2026-12-04", 12, 30), end: try at("2026-12-04", 14)),
            Span(start: try at("2026-12-03", 22), end: try at("2026-12-04", 10)),
        ]
        let spans = blockedSpans([work], extra: extra, from: try at("2026-12-04", 8), to: try at("2026-12-04", 13, 30), utcOffset: { _ in 3600 })
        #expect(spans == [Span(start: try at("2026-12-04", 8), end: try at("2026-12-04", 13, 30))])
    }

    @Test("los tramos fuera de la ventana desaparecen y los de dos huecos salen ordenados")
    func sortedAndOutside() throws {
        let morning = Gap(weekdays: [5], start: TimeOfDay(hour: 8, minute: 0), end: TimeOfDay(hour: 9, minute: 0))
        let evening = Gap(weekdays: [5], start: TimeOfDay(hour: 20, minute: 0), end: TimeOfDay(hour: 21, minute: 0))
        let spans = blockedSpans([evening, morning], extra: [], from: try at("2026-12-04", 0), to: try at("2026-12-04", 23), utcOffset: { _ in 3600 })
        #expect(spans == [
            Span(start: try at("2026-12-04", 8), end: try at("2026-12-04", 9)),
            Span(start: try at("2026-12-04", 20), end: try at("2026-12-04", 21)),
        ])
        #expect(blockedSpans([morning], extra: [], from: try at("2026-12-04", 9), to: try at("2026-12-04", 20), utcOffset: { _ in 3600 }).isEmpty)
    }

    @Test("la diferencia con UTC de cada día sale del último cambio que ya ha empezado; antes del primero, la del primero")
    func utcOffsetsByDay() {
        let offsets = UTCOffsets([(from: "2026-10-25", seconds: 3600), (from: "2026-03-29", seconds: 7200)])
        #expect(offsets.seconds(on: "2026-03-28") == 7200)
        #expect(offsets.seconds(on: "2026-03-29") == 7200)
        #expect(offsets.seconds(on: "2026-10-24") == 7200)
        #expect(offsets.seconds(on: "2026-10-25") == 3600)
        #expect(offsets.seconds(on: "2027-01-01") == 3600)
        #expect(UTCOffsets(fixed: 3600).seconds(on: "1999-01-01") == 3600)
    }

    @Test("dos tramos se solapan solo si comparten tiempo; si se tocan, no")
    func overlaps() throws {
        let a = Span(start: try at("2026-12-04", 8), end: try at("2026-12-04", 10))
        #expect(a.overlaps(Span(start: try at("2026-12-04", 9), end: try at("2026-12-04", 11))))
        #expect(!a.overlaps(Span(start: try at("2026-12-04", 10), end: try at("2026-12-04", 11))))
    }

    @Test("de 22:00 a 8:00 la casa está a la temperatura de noche")
    func nightTemperature() throws {
        let home = Home(day: 22, night: 18, ovenLight: 27)
        #expect(home.celsius(at: try at("2026-12-04", 21, 59), place: .ambient) == 22)
        #expect(home.celsius(at: try at("2026-12-04", 22, 0), place: .ambient) == 18)
        #expect(home.celsius(at: try at("2026-12-05", 7, 59), place: .ambient) == 18)
        #expect(home.celsius(at: try at("2026-12-05", 8, 0), place: .ambient) == 22)
        // La hora local sale del propio instante, no de un offset aparte.
        #expect(home.celsius(at: try at("2026-07-01", 23, offset: 7200), place: .ambient) == 18)
    }

    @Test("la luz del horno y la nevera no dependen de la hora")
    func otherPlaces() throws {
        let home = Home(day: 22, night: 18, ovenLight: 27)
        for hour in [3, 12] {
            #expect(home.celsius(at: try at("2026-12-04", hour), place: .ovenLight) == 27)
            #expect(home.celsius(at: try at("2026-12-04", hour), place: .fridge) == 4)
        }
    }

    @Test("dos tramos que se tocan en el mismo instante con offsets distintos no se solapan")
    func touchingWithDifferentOffsets() throws {
        // 2026-10-25 02:30 con +2 h y 01:30 con +1 h son el mismo instante (00:30 UTC).
        let a = Span(start: try at("2026-10-25", 0, offset: 7200), end: try at("2026-10-25", 2, 30, offset: 7200))
        let b = Span(start: try at("2026-10-25", 1, 30, offset: 3600), end: try at("2026-10-25", 3, offset: 3600))
        #expect(a.end.secondsSinceEpoch == b.start.secondsSinceEpoch)
        #expect(!a.overlaps(b))
        #expect(!b.overlaps(a))
        let merged = blockedSpans([], extra: [b, a], from: try at("2026-10-24", 12, offset: 7200), to: try at("2026-10-25", 12), utcOffset: { _ in 3600 })
        #expect(merged == [Span(start: a.start, end: b.end)])
    }

    @Test("un tramo de duración cero con offsets distintos desaparece al recortar")
    func zeroLengthWithDifferentOffsets() throws {
        let zero = Span(start: try at("2026-10-25", 1, 30, offset: 3600), end: try at("2026-10-25", 2, 30, offset: 7200))
        #expect(zero.start.secondsSinceEpoch == zero.end.secondsSinceEpoch)
        let spans = blockedSpans([], extra: [zero], from: try at("2026-10-25", 0, offset: 3600), to: try at("2026-10-25", 12), utcOffset: { _ in 3600 })
        #expect(spans.isEmpty)
    }
}
