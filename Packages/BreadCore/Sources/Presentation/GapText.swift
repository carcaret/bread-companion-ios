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

    private static func clock(_ time: TimeOfDay) -> String {
        (time.hour < 10 ? "0" : "") + "\(time.hour):" + (time.minute < 10 ? "0" : "") + "\(time.minute)"
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
