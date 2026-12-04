import Domain

/// Los textos de los huecos: en el plan («Dormir · 23:30 → 07:30») y en los ajustes («Todos los
/// días · 23:30 → 07:30»).
public enum GapText {
    /// El nombre de un rato bloqueado que no sale de ningún hueco con nombre.
    public static let unnamed = "No puedes"

    /// Un tramo bloqueado del plan: «Dormir · 23:30 → 07:30».
    public static func span(_ span: Span, name: String) -> String {
        "\(name) · \(TimeText.hourMinute(span.start)) → \(TimeText.hourMinute(span.end))"
    }

    /// Un hueco de los ajustes: «Todos los días · 23:30 → 07:30».
    public static func line(_ gap: Gap) -> String {
        "\(days(gap.weekdays)) · \(clock(gap.start)) → \(clock(gap.end))"
    }

    /// «Todos los días», «L–V», «Fines de semana» o los días sueltos: «L, X, V» (1 = lunes … 7 = domingo).
    public static func days(_ weekdays: Set<Int>) -> String {
        switch weekdays {
        case Set(1...7): return "Todos los días"
        case Set(1...5): return "L–V"
        case [6, 7]: return "Fines de semana"
        default: return weekdays.sorted().compactMap { initials[safe: $0 - 1] }.joined(separator: ", ")
        }
    }

    private static let initials = ["L", "M", "X", "J", "V", "S", "D"]
    private static let names = ["lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo"]

    /// La inicial de un día (1 = lunes … 7 = domingo): «L», «M», «X»…
    public static func weekdayInitial(_ weekday: Int) -> String {
        initials[safe: weekday - 1] ?? ""
    }

    /// El nombre de un día, para VoiceOver: «lunes».
    public static func weekdayName(_ weekday: Int) -> String {
        names[safe: weekday - 1] ?? ""
    }

    // MARK: - El editor de huecos

    public static let newGap = "Nuevo hueco"
    public static let nameLabel = "Nombre"
    public static let namePlaceholder = "Dormir, trabajo…"
    public static let daysLabel = "Días"
    public static let startLabel = "Empieza"
    public static let endLabel = "Termina"
    /// Debajo de las horas: un hueco que acaba antes de empezar sigue al día siguiente.
    public static let overnightHint = "Si termina antes de empezar, sigue hasta el día siguiente."
    public static let save = "Guardar"

    private static func clock(_ time: TimeOfDay) -> String {
        (time.hour < 10 ? "0" : "") + "\(time.hour):" + (time.minute < 10 ? "0" : "") + "\(time.minute)"
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
