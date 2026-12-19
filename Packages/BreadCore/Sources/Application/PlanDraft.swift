import Domain

/// Lo que se va eligiendo en «Nuevo plan» (el pan, el fermento, la cantidad y cómo se hornea, cuándo y la casa)
/// antes de pedir el plan. El resto de la petición sale de los datos: huecos, utensilios, masas
/// madre y lo aprendido de la levadura.
public struct PlanDraft: Sendable, Equatable {
    public var recipeID: String
    public var ferment: FermentKind
    public var pieces: Int
    /// Gramos por pieza: como mucho, el máximo del recipiente (`Vessel.maxPieceWeight`).
    public var pieceWeight: Double
    /// Cómo se hornea: uno de los recipientes de la receta.
    public private(set) var vessel: Vessel
    public var anchor: Anchor
    public var earliestStart: Instant
    /// La casa de día y de noche para esta horneada (por defecto, la de los ajustes).
    public var day: Double
    public var night: Double
    /// El horno apagado con la luz encendida para esta horneada (por defecto, el de los ajustes).
    public var ovenLight: Double
    /// «Horno con luz · Usar»: si no, ningún paso va ahí.
    public var canUseOvenLight: Bool
    /// Las esperas quitadas del horno con luz en «Tu plan» (`PlanRequest.ovenLightRefused`).
    public var ovenLightRefused: Set<OvenLightUse> = []
    /// Las encendidas en «Tu plan» aunque la app no las lleve al horno (`PlanRequest.ovenLightForced`).
    public var ovenLightForced: Set<OvenLightUse> = []
    /// La fermentación final en la nevera, pedida o quitada en «Tu plan» (`PlanRequest.fridgeProofForced`,
    /// `fridgeProofRefused`); sin tocar, la decide la app.
    public var fridgeProofForced = false
    public var fridgeProofRefused = false
    /// Ratos sueltos en que no se puede (además de los huecos de los ajustes).
    public var extraBlocked: [Span]

    public init(recipeID: String, ferment: FermentKind, pieces: Int, pieceWeight: Double, vessel: Vessel, anchor: Anchor,
                earliestStart: Instant, day: Double, night: Double, ovenLight: Double, canUseOvenLight: Bool = true,
                extraBlocked: [Span]) {
        self.recipeID = recipeID
        self.ferment = ferment
        self.pieces = pieces
        self.pieceWeight = vessel.clamped(pieceWeight: pieceWeight)
        self.vessel = vessel
        self.anchor = anchor
        self.earliestStart = earliestStart
        self.day = day
        self.night = night
        self.ovenLight = ovenLight
        self.canUseOvenLight = canUseOvenLight
        self.extraBlocked = extraBlocked
    }

    /// El borrador por defecto de esa receta (ver `choose`): listo mañana (el día local siguiente
    /// al de `now`) a las 14:00, se puede empezar ya (redondeado a los 15 min siguientes) y la casa
    /// y el horno con la luz de los ajustes (que se puede usar). `utcOffsets` da la diferencia con UTC de mañana.
    public init(recipe: Recipe, data: BreadData, now: Instant, utcOffsets: UTCOffsets) {
        let tomorrow = now.localDate.adding(days: 1)
        let offset = utcOffsets.seconds(on: tomorrow)
        let readyBy = Instant(tomorrow, hour: Self.readyHour, minute: 0, utcOffsetSeconds: offset)
            ?? Instant(secondsSinceEpoch: now.secondsSinceEpoch + 86_400, utcOffsetSeconds: offset)
        self.init(recipeID: recipe.id, ferment: recipe.ferments.first?.kind ?? .freshYeast, pieces: 1, pieceWeight: recipe.pieceWeight,
                  vessel: recipe.defaultVessel, anchor: .readyBy(readyBy), earliestStart: Self.roundedUp(now),
                  day: data.settings.home.day, night: data.settings.home.night, ovenLight: data.settings.home.ovenLight,
                  extraBlocked: [])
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
    /// en los datos (si no hay ninguno, el primero de la receta); su recipiente por defecto; tantas
    /// piezas como moldes con molde (al menos 1, aunque no haya ninguno en los ajustes) y 2 suelto o
    /// con olla; el peso por pieza de la receta, como mucho el máximo del recipiente.
    public mutating func choose(_ recipe: Recipe, data: BreadData) {
        recipeID = recipe.id
        let kinds = recipe.ferments.map(\.kind)
        let withJar = kinds.first { kind in kind.isStarter && data.starters.contains { $0.kind == kind } }
        ferment = withJar ?? kinds.first ?? ferment
        vessel = recipe.defaultVessel
        switch vessel {
        case .loose, .pot: pieces = Self.defaultPieces
        case .mold: pieces = Swift.max(1, data.settings.equipment.molds.count)
        }
        pieceWeight = vessel.clamped(pieceWeight: recipe.pieceWeight)
    }

    /// Piezas por defecto, suelto o con olla.
    static let defaultPieces = 2

    /// Elige cómo se hornea, si la receta lo admite (si no, no cambia nada). Las piezas se quedan; el
    /// peso por pieza, si pasa del máximo del recipiente nuevo, baja a ese máximo.
    public mutating func choose(vessel: Vessel, in recipe: Recipe) {
        guard recipe.bake(in: vessel) != nil else { return }
        self.vessel = vessel
        pieceWeight = vessel.clamped(pieceWeight: pieceWeight)
    }

    /// El peso por pieza que admite el recipiente elegido.
    public var maxPieceWeight: Double { vessel.maxPieceWeight }

    /// La petición al planificador, o `nil` si la receta del borrador no está en `recipes`.
    public func request(recipes: [Recipe], data: BreadData, offsets: UTCOffsets) -> PlanRequest? {
        guard let recipe = recipes.first(where: { $0.id == recipeID }) else { return nil }
        let settings = data.settings
        return PlanRequest(
            recipe: recipe, ferment: ferment, pieces: pieces, pieceWeight: vessel.clamped(pieceWeight: pieceWeight), vessel: vessel,
            anchor: anchor, earliestStart: earliestStart,
            home: Home(day: day, night: night, ovenLight: ovenLight), gaps: settings.gaps.map(\.gap),
            extraBlocked: extraBlocked, equipment: settings.equipment, starters: data.starters, yeastFactor: data.yeastFactor,
            utcOffsets: offsets, ovenLightAllowed: canUseOvenLight, ovenLightRefused: ovenLightRefused,
            ovenLightForced: ovenLightForced, fridgeProofForced: fridgeProofForced, fridgeProofRefused: fridgeProofRefused)
    }
}
