/// Dónde está la masa o el fermento.
public enum Place: String, Codable, Sendable {
    case ambient, ovenLight, fridge
}

/// La temperatura de cada sitio de la casa.
public struct Home: Codable, Sendable, Equatable {
    /// Ambiente de día (de 8:00 a 22:00 local).
    public let day: Double
    /// Ambiente de noche (de 22:00 a 8:00 local).
    public let night: Double
    /// Dentro del horno con la luz encendida.
    public let ovenLight: Double
    /// La nevera.
    public var fridge: Double { 4 }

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

/// Lo que hay en la cocina para hornear: cuántas piezas caben a la vez con cada recipiente.
public struct Equipment: Codable, Sendable, Equatable {
    public let pots: Int
    /// Un molde por pieza, con su medida en cm.
    public let molds: [Int]
    /// Panes sueltos que caben a la vez en el horno.
    public let loose: Int

    /// Panes sueltos a la vez si los ajustes no dicen otra cosa.
    public static let defaultLoose = 2

    public init(pots: Int, molds: [Int], loose: Int = Equipment.defaultLoose) {
        self.pots = pots
        self.molds = molds
        self.loose = loose
    }

    /// Unos ajustes guardados antes de los sueltos se leen con `defaultLoose`.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pots = try c.decode(Int.self, forKey: .pots)
        molds = try c.decode([Int].self, forKey: .molds)
        loose = try c.decodeIfPresent(Int.self, forKey: .loose) ?? Self.defaultLoose
    }

    /// Cuántas piezas caben a la vez en el horno con ese recipiente.
    public func capacity(for vessel: Vessel) -> Int {
        switch vessel {
        case .loose: loose
        case .mold: molds.count
        case .pot: pots
        }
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
    public var jar: StarterState? {
        guard ferment.isStarter else { return nil }
        return starters.first { $0.kind == ferment }
    }

    /// El factor de velocidad aprendido que usa un plan sin sustitutos: el de la masa madre con
    /// masa madre; si no, el de la levadura.
    var baseFactor: Double { jar?.factor ?? yeastFactor }
}

/// De qué punto se cuenta el plan: cuándo tiene que estar listo o cuándo se empieza.
public enum Anchor: Codable, Sendable, Equatable {
    case readyBy(Instant)
    case startAt(Instant)
}

/// La diferencia con UTC de cada día (cambia con el horario de verano): una lista de cambios
/// ordenada por fecha. Un día usa el último cambio que ya ha empezado; antes del primero, el
/// primero. La app la rellena desde la zona horaria del iPhone.
public struct UTCOffsets: Codable, Sendable, Equatable {
    /// Desde `from` (incluido), la hora local va `seconds` segundos por delante de UTC.
    public struct Change: Codable, Sendable, Equatable {
        public let from: LocalDate
        public let seconds: Int

        public init(from: LocalDate, seconds: Int) {
            self.from = from
            self.seconds = seconds
        }
    }

    /// Ordenados por `from`.
    public let changes: [Change]

    public init(_ changes: [(from: LocalDate, seconds: Int)]) {
        self.changes = changes.map { Change(from: $0.from, seconds: $0.seconds) }.sorted { $0.from < $1.from }
    }

    /// La misma diferencia todos los días.
    public init(fixed seconds: Int) {
        self.init([(from: LocalDate(daysSinceEpoch: 0), seconds: seconds)])
    }

    /// La diferencia con UTC de ese día (0 si la lista está vacía). No da por hecho el orden: una
    /// lista leída de JSON no pasa por `init`.
    public func seconds(on date: LocalDate) -> Int {
        // Sin arrays intermedios: el planificador lo pide en cada paso de 15 min de cada plan probado.
        var started: Change?
        var first: Change?
        for change in changes {
            if first.map({ change.from < $0.from }) ?? true { first = change }
            if change.from <= date, started.map({ $0.from < change.from }) ?? true { started = change }
        }
        return (started ?? first)?.seconds ?? 0
    }
}

extension UTCOffsets {
    /// El mismo momento con la diferencia con UTC de su día local, en dos pasadas: el día con la
    /// diferencia que trae, la diferencia de ese día y, con ella, otra vez el día. Así la hora local
    /// de un paso, la casa de día o de noche y el «HH:MM» de un cambio cuadran tras el cambio de hora.
    func localize(_ instant: Instant) -> Instant {
        // Una sola diferencia (lo normal fuera de las semanas del cambio de hora): sin buscar el día.
        if changes.count == 1 { return Instant(secondsSinceEpoch: instant.secondsSinceEpoch, utcOffsetSeconds: changes[0].seconds) }
        let first = Instant(secondsSinceEpoch: instant.secondsSinceEpoch, utcOffsetSeconds: seconds(on: instant.localDate))
        return Instant(secondsSinceEpoch: instant.secondsSinceEpoch, utcOffsetSeconds: seconds(on: first.localDate))
    }
}

/// Lo que recibe el planificador. Se guarda con la horneada: los replanes la vuelven a usar.
public struct PlanRequest: Codable, Sendable, Equatable {
    public let recipe: Recipe
    public let ferment: FermentKind
    public let pieces: Int
    public let pieceWeight: Double
    /// Cómo se hornea: uno de los recipientes de la receta.
    public let vessel: Vessel
    public let anchor: Anchor
    public let earliestStart: Instant
    public let home: Home
    public let gaps: [Gap]
    public let extraBlocked: [Span]
    public let equipment: Equipment
    public let starters: [StarterState]
    public let yeastFactor: Double
    /// La diferencia con UTC de cada día.
    public let utcOffsets: UTCOffsets
    /// Si se puede usar el horno apagado con la luz encendida en este plan («Puedo usar el horno con
    /// la luz»). Si no, ningún paso va ahí.
    public let ovenLightAllowed: Bool
    /// Las esperas que no van al horno con la luz aunque se pueda usar: quitadas al hacer el plan o
    /// con el pan en marcha («Sin horno»). Las ya empezadas se quedan donde estaban.
    public internal(set) var ovenLightRefused: Set<OvenLightUse>
    /// Las esperas que el usuario enciende en «Tu plan»: van al horno con la luz aunque la app no las
    /// elija, si el horno calienta (`ovenLightWarms`) y si cabe (el segundo refresco, solo si lo hay).
    /// Una quitada (`ovenLightRefused`) manda sobre una encendida.
    public internal(set) var ovenLightForced: Set<OvenLightUse>
    /// La fermentación final en la nevera porque lo pide el usuario («Tu plan» o «A la nevera»), si la
    /// receta la admite (`rules.fridgeProofHours`). Manda sobre el horno con la luz encendido.
    public internal(set) var fridgeProofForced: Bool
    /// La fermentación final fuera de la nevera porque lo pide el usuario («Tu plan»).
    public internal(set) var fridgeProofRefused: Bool

    public init(
        recipe: Recipe,
        ferment: FermentKind,
        pieces: Int,
        pieceWeight: Double,
        vessel: Vessel,
        anchor: Anchor,
        earliestStart: Instant,
        home: Home,
        gaps: [Gap],
        extraBlocked: [Span],
        equipment: Equipment,
        starters: [StarterState],
        yeastFactor: Double,
        utcOffsets: UTCOffsets,
        ovenLightAllowed: Bool = true,
        ovenLightRefused: Set<OvenLightUse> = [],
        ovenLightForced: Set<OvenLightUse> = [],
        fridgeProofForced: Bool = false,
        fridgeProofRefused: Bool = false
    ) {
        self.recipe = recipe
        self.ferment = ferment
        self.pieces = pieces
        self.pieceWeight = pieceWeight
        self.vessel = vessel
        self.anchor = anchor
        self.earliestStart = earliestStart
        self.home = home
        self.gaps = gaps
        self.extraBlocked = extraBlocked
        self.equipment = equipment
        self.starters = starters
        self.yeastFactor = yeastFactor
        self.utcOffsets = utcOffsets
        self.ovenLightAllowed = ovenLightAllowed
        self.ovenLightRefused = ovenLightRefused
        self.ovenLightForced = ovenLightForced
        self.fridgeProofForced = fridgeProofForced
        self.fridgeProofRefused = fridgeProofRefused
    }

    /// Si la receta admite la fermentación final en la nevera.
    public var allowsFridgeProof: Bool {
        guard let hours = recipe.rules.fridgeProofHours else { return false }
        return Int((hours.lowerBound * 60).rounded(.up)) <= Int((hours.upperBound * 60).rounded(.down))
    }

    /// Si el horno con la luz sirve en este plan: se puede usar y calienta más que la casa de día.
    /// Si no, ninguna espera va ahí, ni encendiéndola.
    public var ovenLightWarms: Bool {
        ovenLightAllowed && home.day < home.ovenLight
    }

    /// Si el usuario ha pedido la fermentación final en el horno con la luz (y calienta): la nevera queda
    /// solo para cuando no cabe.
    var prefersOvenLightProof: Bool {
        ovenLightWarms && ovenLightForced.contains(.proof) && !ovenLightRefused.contains(.proof) && !fridgeProofForced
    }
}

extension PlanRequest {
    /// Una petición guardada antes de poder elegir el recipiente no lo trae: es el de su receta
    /// (la olla del trigo, el molde del centeno). Tampoco trae el interruptor del horno con la luz: se
    /// podía usar; ni las esperas sin horno: ninguna; ni la nevera elegida: la decide la app.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let recipe = try c.decode(Recipe.self, forKey: .recipe)
        self.init(
            recipe: recipe,
            ferment: try c.decode(FermentKind.self, forKey: .ferment),
            pieces: try c.decode(Int.self, forKey: .pieces),
            pieceWeight: try c.decode(Double.self, forKey: .pieceWeight),
            vessel: try c.decodeIfPresent(Vessel.self, forKey: .vessel) ?? recipe.defaultVessel,
            anchor: try c.decode(Anchor.self, forKey: .anchor),
            earliestStart: try c.decode(Instant.self, forKey: .earliestStart),
            home: try c.decode(Home.self, forKey: .home),
            gaps: try c.decode([Gap].self, forKey: .gaps),
            extraBlocked: try c.decode([Span].self, forKey: .extraBlocked),
            equipment: try c.decode(Equipment.self, forKey: .equipment),
            starters: try c.decode([StarterState].self, forKey: .starters),
            yeastFactor: try c.decode(Double.self, forKey: .yeastFactor),
            utcOffsets: try c.decode(UTCOffsets.self, forKey: .utcOffsets),
            ovenLightAllowed: try c.decodeIfPresent(Bool.self, forKey: .ovenLightAllowed) ?? true,
            ovenLightRefused: try c.decodeIfPresent(Set<OvenLightUse>.self, forKey: .ovenLightRefused) ?? [],
            ovenLightForced: try c.decodeIfPresent(Set<OvenLightUse>.self, forKey: .ovenLightForced) ?? [],
            fridgeProofForced: try c.decodeIfPresent(Bool.self, forKey: .fridgeProofForced) ?? false,
            fridgeProofRefused: try c.decodeIfPresent(Bool.self, forKey: .fridgeProofRefused) ?? false)
    }
}
