import Application
import Domain

/// Reloj parado en un instante, con unas diferencias con UTC fijas (por defecto, la de ese instante
/// todos los días).
public struct FixedClock: Clock {
    private let instant: Instant
    private let offsets: UTCOffsets

    public init(now: Instant, offsets: UTCOffsets? = nil) {
        instant = now
        self.offsets = offsets ?? UTCOffsets(fixed: now.utcOffsetSeconds)
    }

    public func now() -> Instant { instant }

    public func utcOffsets(from: LocalDate, days: Int) -> UTCOffsets { offsets }
}
