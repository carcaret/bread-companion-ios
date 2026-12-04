/// Un momento concreto y la diferencia con UTC que tenía el iPhone entonces. La hora local importa
/// (la masa no fermenta igual de noche que de día) y en España cambia con el horario de verano,
/// así que cada `Instant` lleva la diferencia con UTC con la que se creó.
public struct Instant: Hashable, Comparable, Sendable, Codable {
    /// Segundos desde el 1970-01-01 00:00:00 UTC.
    public let secondsSinceEpoch: Int
    /// Lo que la hora local va por delante de UTC, en segundos (+3600 en invierno en España).
    public let utcOffsetSeconds: Int

    public init(secondsSinceEpoch: Int, utcOffsetSeconds: Int) {
        self.secondsSinceEpoch = secondsSinceEpoch
        self.utcOffsetSeconds = utcOffsetSeconds
    }

    /// El momento de ese día a esa hora local. `nil` si la hora no existe.
    public init?(_ date: LocalDate, hour: Int, minute: Int, second: Int = 0, utcOffsetSeconds: Int) {
        guard (0..<24).contains(hour), (0..<60).contains(minute), (0..<60).contains(second) else { return nil }
        let local = date.daysSinceEpoch * Self.secondsPerDay + hour * 3600 + minute * 60 + second
        self.init(secondsSinceEpoch: local - utcOffsetSeconds, utcOffsetSeconds: utcOffsetSeconds)
    }

    /// El día en la hora local.
    public var localDate: LocalDate {
        LocalDate(daysSinceEpoch: Self.floorDivision(localSeconds, Self.secondsPerDay))
    }

    /// La hora local: horas, minutos y segundos.
    public var localTime: (hour: Int, minute: Int, second: Int) {
        let seconds = localSeconds - localDate.daysSinceEpoch * Self.secondsPerDay
        return (seconds / 3600, seconds % 3600 / 60, seconds % 60)
    }

    /// El mismo momento, `minutes` minutos después (antes, si es negativo), con la misma diferencia
    /// con UTC.
    public func adding(minutes: Int) -> Instant {
        Instant(secondsSinceEpoch: secondsSinceEpoch + minutes * 60, utcOffsetSeconds: utcOffsetSeconds)
    }

    /// Minutos desde `rhs` hasta `lhs` (negativo si `lhs` es anterior); los segundos sueltos se
    /// descartan.
    public static func - (lhs: Instant, rhs: Instant) -> Int {
        (lhs.secondsSinceEpoch - rhs.secondsSinceEpoch) / 60
    }

    /// Por el momento; el mismo momento con otra diferencia con UTC va detrás.
    public static func < (lhs: Instant, rhs: Instant) -> Bool {
        (lhs.secondsSinceEpoch, lhs.utcOffsetSeconds) < (rhs.secondsSinceEpoch, rhs.utcOffsetSeconds)
    }

    private var localSeconds: Int { secondsSinceEpoch + utcOffsetSeconds }

    private static let secondsPerDay = 86_400

    private static func floorDivision(_ value: Int, _ divisor: Int) -> Int {
        let quotient = value / divisor
        return value % divisor < 0 ? quotient - 1 : quotient
    }
}
