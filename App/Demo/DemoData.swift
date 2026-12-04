import Application
import Domain

/// La demo (`-demo`): el reloj parado el vie 2 oct 2026 a las 22:55 en Madrid (+2 h) y los datos
/// de ejemplo de `DemoSeed` contados desde ahí. Nunca se usan en el iPhone.
enum DemoData {
    static let now: Instant = {
        guard let date = LocalDate(year: 2026, month: 10, day: 2),
              let now = Instant(date, hour: 22, minute: 55, utcOffsetSeconds: 7200) else {
            preconditionFailure("La hora de la demo es imposible")
        }
        return now
    }()

    static func make(recipes: [Recipe]) -> BreadData {
        DemoSeed.data(recipes: recipes, now: now, utcOffsets: UTCOffsets(fixed: now.utcOffsetSeconds))
    }
}
