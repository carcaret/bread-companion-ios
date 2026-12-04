import Domain
import Presentation
import Testing

@Suite("Textos de los huecos")
struct GapTextTests {
    @Test("un rato del plan: «Dormir · 23:30 → 07:30»")
    func span() {
        let span = Span(start: friday(23, 30), end: friday(7, 30, plusDays: 1))
        #expect(GapText.span(span, name: "Dormir") == "Dormir · 23:30 → 07:30")
    }

    @Test("un hueco de los ajustes: días y horas")
    func line() {
        let sleep = Gap(weekdays: [1, 2, 3, 4, 5, 6, 7], start: TimeOfDay(hour: 23, minute: 30), end: TimeOfDay(hour: 7, minute: 30))
        #expect(GapText.line(sleep) == "Todos los días · 23:30 → 07:30")
        let work = Gap(weekdays: [1, 2, 3, 4, 5], start: TimeOfDay(hour: 9, minute: 0), end: TimeOfDay(hour: 17, minute: 5))
        #expect(GapText.line(work) == "L–V · 09:00 → 17:05")
    }

    @Test("los días: todos, de lunes a viernes, fines de semana o sueltos en orden")
    func days() {
        #expect(GapText.days([6, 7]) == "Fines de semana")
        #expect(GapText.days([5, 1, 3]) == "L, X, V")
        #expect(GapText.days([7]) == "D")
        #expect(GapText.days([]) == "")
    }
}

@Suite("Textos del editor de huecos")
struct GapEditorTextTests {
    @Test("cada día, su inicial y su nombre (1 = lunes … 7 = domingo)")
    func weekdays() {
        #expect((1...7).map(GapText.weekdayInitial) == ["L", "M", "X", "J", "V", "S", "D"])
        #expect(GapText.weekdayName(1) == "lunes")
        #expect(GapText.weekdayName(7) == "domingo")
    }
}
