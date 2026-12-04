/// Dónde está la masa o el fermento.
public enum Place: String, Codable, Sendable {
    case ambient, ovenLight, fridge
}

/// La temperatura de cada sitio de la casa.
public struct Home: Sendable, Equatable {
    /// Ambiente de día (de 8:00 a 22:00 local).
    public let day: Double
    /// Ambiente de noche (de 22:00 a 8:00 local).
    public let night: Double
    /// Dentro del horno con la luz encendida.
    public let ovenLight: Double
    /// La nevera.
    public let fridge: Double = 4

    public init(day: Double, night: Double, ovenLight: Double) {
        self.day = day
        self.night = night
        self.ovenLight = ovenLight
    }

    /// La temperatura en ese sitio a esa hora; la hora local sale del propio `Instant`.
    public func celsius(at instant: Instant, place: Place) -> Double {
        switch place {
        case .ambient:
            let hour = instant.localTime.hour
            return hour >= 22 || hour < 8 ? night : day
        case .ovenLight: return ovenLight
        case .fridge: return fridge
        }
    }
}

/// Lo que hay en la cocina para hornear.
public struct Equipment: Codable, Sendable, Equatable {
    public let pots: Int
    public let molds: [Int]

    public init(pots: Int, molds: [Int]) {
        self.pots = pots
        self.molds = molds
    }
}

/// Un fermento guardado: cuánto hay, a qué hidratación, desde cuándo y cómo de rápido va.
public struct StarterState: Codable, Sendable, Equatable {
    public let id: String
    public let kind: FermentKind
    public var grams: Double
    public var hydration: Double
    public var lastRefreshed: LocalDate
    public var factor: Double

    public init(id: String, kind: FermentKind, grams: Double, hydration: Double, lastRefreshed: LocalDate, factor: Double) {
        self.id = id
        self.kind = kind
        self.grams = grams
        self.hydration = hydration
        self.lastRefreshed = lastRefreshed
        self.factor = factor
    }
}

extension PlanRequest {
    /// El tarro de masa madre del fermento pedido (`nil` si el fermento no es masa madre o no hay).
    var jar: StarterState? {
        guard ferment == .wheatStarter || ferment == .ryeStarter else { return nil }
        return starters.first { $0.kind == ferment }
    }

    /// El factor de velocidad aprendido que usa un plan sin sustitutos: el de la masa madre con
    /// masa madre; si no, el de la levadura.
    var baseFactor: Double { jar?.factor ?? yeastFactor }
}

/// De qué punto se cuenta el plan: cuándo tiene que estar listo o cuándo se empieza.
public enum Anchor: Sendable {
    case readyBy(Instant)
    case startAt(Instant)
}

/// Lo que recibe el planificador.
public struct PlanRequest: Sendable {
    public let recipe: Recipe
    public let ferment: FermentKind
    public let pieces: Int
    public let pieceWeight: Double
    public let anchor: Anchor
    public let earliestStart: Instant
    public let home: Home
    public let gaps: [Gap]
    public let extraBlocked: [Span]
    public let equipment: Equipment
    public let starters: [StarterState]
    public let yeastFactor: Double
    /// La diferencia con UTC de cada día, en segundos (cambia con el horario de verano).
    public let utcOffset: @Sendable (LocalDate) -> Int

    public init(
        recipe: Recipe,
        ferment: FermentKind,
        pieces: Int,
        pieceWeight: Double,
        anchor: Anchor,
        earliestStart: Instant,
        home: Home,
        gaps: [Gap],
        extraBlocked: [Span],
        equipment: Equipment,
        starters: [StarterState],
        yeastFactor: Double,
        utcOffset: @escaping @Sendable (LocalDate) -> Int
    ) {
        self.recipe = recipe
        self.ferment = ferment
        self.pieces = pieces
        self.pieceWeight = pieceWeight
        self.anchor = anchor
        self.earliestStart = earliestStart
        self.home = home
        self.gaps = gaps
        self.extraBlocked = extraBlocked
        self.equipment = equipment
        self.starters = starters
        self.yeastFactor = yeastFactor
        self.utcOffset = utcOffset
    }
}
