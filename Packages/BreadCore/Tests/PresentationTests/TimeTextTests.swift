import Domain
import Presentation
import Testing

@Suite("Horas y días")
struct TimeTextTests {
    @Test("la hora local con dos cifras")
    func hourMinute() {
        #expect(TimeText.hourMinute(friday(7, 30)) == "07:30")
        #expect(TimeText.hourMinute(friday(0, 5)) == "00:05")
        #expect(TimeText.hourMinute(friday(23, 59)) == "23:59")
    }

    @Test("los días de la semana, cortos, largos y con mayúscula en la cabecera")
    func weekdays() {
        let week: [LocalDate] = ["2026-10-05", "2026-10-06", "2026-10-07", "2026-10-08", "2026-10-09", "2026-10-10", "2026-10-11"]
        #expect(week.map(TimeText.weekdayShort) == ["lun", "mar", "mié", "jue", "vie", "sáb", "dom"])
        #expect(week.map(TimeText.weekdayName) == ["lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo"])
        #expect(TimeText.dayHeader("2026-10-02") == "Viernes 2 oct")
        #expect(TimeText.dayHeader("2026-10-07") == "Miércoles 7 oct")
    }

    @Test("el día y el mes abreviado, con todos los meses")
    func day() {
        #expect(TimeText.day("2026-10-02") == "2 oct")
        let months = (1...12).map { TimeText.day(LocalDate(year: 2026, month: $0, day: 1)!) }
        #expect(months == ["1 ene", "1 feb", "1 mar", "1 abr", "1 may", "1 jun", "1 jul", "1 ago", "1 sept", "1 oct", "1 nov", "1 dic"])
    }

    @Test("la duración en horas y minutos, con los bordes")
    func duration() {
        #expect(TimeText.duration(minutes: 0) == "0 min")
        #expect(TimeText.duration(minutes: 45) == "45 min")
        #expect(TimeText.duration(minutes: 59) == "59 min")
        #expect(TimeText.duration(minutes: 60) == "1 h")
        #expect(TimeText.duration(minutes: 61) == "1 h 1 min")
        #expect(TimeText.duration(minutes: 180) == "3 h")
        #expect(TimeText.duration(minutes: 195) == "3 h 15 min")
        #expect(TimeText.duration(minutes: 1440) == "24 h")
        #expect(TimeText.duration(minutes: -5) == "0 min")
    }

    @Test("lo relativo: ahora, en y hace")
    func relative() {
        let now = friday(10, 0)
        #expect(TimeText.relative(now, now: now) == "ahora")
        #expect(TimeText.relative(now.adding(minutes: 40), now: now) == "en 40 min")
        #expect(TimeText.relative(now.adding(minutes: 59), now: now) == "en 59 min")
        #expect(TimeText.relative(now.adding(minutes: 60), now: now) == "en 1 h")
        #expect(TimeText.relative(now.adding(minutes: 130), now: now) == "en 2 h 10 min")
        #expect(TimeText.relative(now.adding(minutes: 1440), now: now) == "en 24 h")
        #expect(TimeText.relative(now.adding(minutes: -5), now: now) == "hace 5 min")
        #expect(TimeText.relative(now.adding(minutes: -61), now: now) == "hace 1 h 1 min")
    }
}
