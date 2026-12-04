import Domain

/// Horas, días y duraciones en español para las pantallas. Sin `DateFormatter`: así los tests
/// corren igual en Linux.
public enum TimeText {
    private static let weekdays = ["lun", "mar", "mié", "jue", "vie", "sáb", "dom"]
    private static let weekdayNames = ["lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo"]
    private static let months = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sept", "oct", "nov", "dic"]

    /// "07:30": la hora local del instante.
    public static func hourMinute(_ instant: Instant) -> String {
        let time = instant.localTime
        return twoDigits(time.hour) + ":" + twoDigits(time.minute)
    }

    /// "vie".
    public static func weekdayShort(_ date: LocalDate) -> String {
        weekdays[date.weekday.rawValue]
    }

    /// "viernes", en minúscula para ir en medio de una frase.
    public static func weekdayName(_ date: LocalDate) -> String {
        weekdayNames[date.weekday.rawValue]
    }

    /// "Viernes 2 oct".
    public static func dayHeader(_ date: LocalDate) -> String {
        let name = weekdayName(date)
        return name.prefix(1).uppercased() + name.dropFirst() + " " + day(date)
    }

    /// "2 oct".
    public static func day(_ date: LocalDate) -> String {
        "\(date.day) \(months[date.month - 1])"
    }

    /// "45 min", "3 h", "3 h 15 min". Un valor negativo cuenta como 0.
    public static func duration(minutes: Int) -> String {
        let total = max(minutes, 0)
        let hours = total / 60
        let rest = total % 60
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }

    /// "ahora", "en 40 min", "en 2 h 10 min", "hace 5 min".
    public static func relative(_ instant: Instant, now: Instant) -> String {
        let minutes = instant - now
        if minutes == 0 { return "ahora" }
        return minutes > 0 ? "en \(duration(minutes: minutes))" : "hace \(duration(minutes: -minutes))"
    }

    private static func twoDigits(_ value: Int) -> String { value < 10 ? "0\(value)" : "\(value)" }
}
