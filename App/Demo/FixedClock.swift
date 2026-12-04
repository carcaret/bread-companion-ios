import Application
import Domain

/// El reloj de la demo: parado en un instante, con su diferencia con UTC todos los días.
struct FixedClock: Clock {
    let instant: Instant

    func now() -> Instant { instant }

    func utcOffsets(from: LocalDate, days: Int) -> UTCOffsets {
        UTCOffsets(fixed: instant.utcOffsetSeconds)
    }
}
