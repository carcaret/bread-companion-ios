import Domain

/// Lo que se va eligiendo en «Nuevo plan» (el pan, el fermento y la cantidad, cuándo y la casa)
/// antes de pedir el plan. El resto de la petición sale de los datos: huecos, utensilios, masas
/// madre, lo aprendido de la levadura y el horno con luz.
public struct PlanDraft: Sendable, Equatable {
    public var recipeID: String
    public var ferment: FermentKind
    public var pieces: Int
    public var pieceWeight: Double
    public var anchor: Anchor
    public var earliestStart: Instant
    /// La casa de día y de noche para esta horneada (por defecto, la de los ajustes).
    public var day: Double
    public var night: Double
    /// Ratos sueltos en que no se puede (además de los huecos de los ajustes).
    public var extraBlocked: [Span]

    public init(recipeID: String, ferment: FermentKind, pieces: Int, pieceWeight: Double, anchor: Anchor, earliestStart: Instant,
                day: Double, night: Double, extraBlocked: [Span]) {
        self.recipeID = recipeID
        self.ferment = ferment
        self.pieces = pieces
        self.pieceWeight = pieceWeight
        self.anchor = anchor
        self.earliestStart = earliestStart
        self.day = day
        self.night = night
        self.extraBlocked = extraBlocked
    }

    /// El borrador por defecto de esa receta (ver `choose`): listo mañana (el día local siguiente
    /// al de `now`) a las 14:00, se puede empezar ya (redondeado a los 15 min siguientes) y la casa
    /// de los ajustes. `utcOffsets` da la diferencia con UTC de mañana.
    public init(recipe: Recipe, data: BreadData, now: Instant, utcOffsets: UTCOffsets) {
        let tomorrow = now.localDate.adding(days: 1)
        let offset = utcOffsets.seconds(on: tomorrow)
        let readyBy = Instant(tomorrow, hour: Self.readyHour, minute: 0, utcOffsetSeconds: offset)
            ?? Instant(secondsSinceEpoch: now.secondsSinceEpoch + 86_400, utcOffsetSeconds: offset)
        self.init(recipeID: recipe.id, ferment: recipe.ferments.first?.kind ?? .freshYeast, pieces: 1, pieceWeight: recipe.pieceWeight,
                  anchor: .readyBy(readyBy), earliestStart: Self.roundedUp(now),
                  day: data.settings.home.day, night: data.settings.home.night, extraBlocked: [])
        choose(recipe, data: data)
    }

    /// No antes de ahora: si «empezar desde» (o la hora de empezar, si el plan se cuenta desde ahí)
    /// ya ha pasado, pasa a los 15 min siguientes a `now`. Lo demás se queda.
    public mutating func notBefore(_ now: Instant) {
        let earliest = Self.roundedUp(now)
        if earliestStart < now { earliestStart = earliest }
        if case .startAt(let start) = anchor, start < now { anchor = .startAt(earliest) }
    }

    /// `now` redondeado hacia arriba a los `startRoundingMinutes` siguientes (en punto, se queda).
    private static func roundedUp(_ now: Instant) -> Instant {
        let step = startRoundingMinutes * 60
        let earliest = (now.secondsSinceEpoch + step - 1) / step * step
        return Instant(secondsSinceEpoch: earliest, utcOffsetSeconds: now.utcOffsetSeconds)
    }

    /// La hora de listo por defecto, mañana.
    static let readyHour = 14
    /// «Empezar desde» se redondea hacia arriba a estos minutos.
    static let startRoundingMinutes = 15

    /// Elige la receta y pone lo que depende de ella: el primer fermento de la receta con masa madre
    /// en los datos (si no hay ninguno, el primero de la receta); tantas piezas como moldes con
    /// molde (al menos 1, aunque no haya ninguno en los ajustes) y 2 con olla; el peso por pieza de
    /// la receta.
    public mutating func choose(_ recipe: Recipe, data: BreadData) {
        recipeID = recipe.id
        let kinds = recipe.ferments.map(\.kind)
        let withJar = kinds.first { kind in kind.isStarter && data.starters.contains { $0.kind == kind } }
        ferment = withJar ?? kinds.first ?? ferment
        switch recipe.vessel {
        case .pot: pieces = Self.potPieces
        case .mold: pieces = Swift.max(1, data.settings.equipment.molds.count)
        }
        pieceWeight = recipe.pieceWeight
    }

    /// Piezas por defecto con olla.
    static let potPieces = 2

    /// La petición al planificador, o `nil` si la receta del borrador no está en `recipes`.
    public func request(recipes: [Recipe], data: BreadData, offsets: UTCOffsets) -> PlanRequest? {
        guard let recipe = recipes.first(where: { $0.id == recipeID }) else { return nil }
        let settings = data.settings
        return PlanRequest(
            recipe: recipe, ferment: ferment, pieces: pieces, pieceWeight: pieceWeight, anchor: anchor, earliestStart: earliestStart,
            home: Home(day: day, night: night, ovenLight: settings.home.ovenLight), gaps: settings.gaps.map(\.gap),
            extraBlocked: extraBlocked, equipment: settings.equipment, starters: data.starters, yeastFactor: data.yeastFactor,
            utcOffsets: offsets)
    }
}
