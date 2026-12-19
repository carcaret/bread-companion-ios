/// Las palancas de un plan: lo que el planificador (Task 8) va probando.
public struct PlanOptions: Hashable, Sendable, Codable {
    /// Masa madre y fermento de víspera: peso / harina total; levadura: gramos / harina total.
    public internal(set) var fermentRatio: Double
    /// Inóculo del último refresco de masa madre (1; 0,5; 0,2 o 0,1). `nil` sin masa madre.
    public internal(set) var lastRefreshInoculum: Double?
    public internal(set) var bulkPlace: Place
    public internal(set) var proofPlace: Place
    /// Levadura de apoyo en la masa final (solo al replanificar).
    public internal(set) var yeastBoost: Bool
    /// Minutos de la fermentación final en la nevera, dentro de `rules.fridgeProofHours`; `nil`, el mínimo.
    public internal(set) var fridgeProofMinutes: Int?
    /// Inóculo del refresco de arranque de una masa madre de más de 3 días en la nevera: 0,1
    /// (5 g + 50 g de harina + 30 g de agua), 0,2 (5 + 25 + 25) o 0,5 (5 + 10 + 10). `nil` sin
    /// refresco de arranque; con uno, `nil` vale 0,1.
    public internal(set) var firstRefreshInoculum: Double?
    /// Dónde esperan los refrescos del mismo día (del segundo en adelante): a temperatura ambiente o
    /// en el horno con la luz. El primero, el de víspera, siempre a temperatura ambiente.
    public internal(set) var refreshPlace: Place

    init(fermentRatio: Double, lastRefreshInoculum: Double?, bulkPlace: Place, proofPlace: Place,
                yeastBoost: Bool, fridgeProofMinutes: Int? = nil, firstRefreshInoculum: Double? = nil, refreshPlace: Place = .ambient) {
        self.fermentRatio = fermentRatio
        self.lastRefreshInoculum = lastRefreshInoculum
        self.bulkPlace = bulkPlace
        self.proofPlace = proofPlace
        self.yeastBoost = yeastBoost
        self.fridgeProofMinutes = fridgeProofMinutes
        self.firstRefreshInoculum = firstRefreshInoculum
        self.refreshPlace = refreshPlace
    }

    /// Unas opciones guardadas antes del sitio de los refrescos: a temperatura ambiente.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        fermentRatio = try c.decode(Double.self, forKey: .fermentRatio)
        lastRefreshInoculum = try c.decodeIfPresent(Double.self, forKey: .lastRefreshInoculum)
        bulkPlace = try c.decode(Place.self, forKey: .bulkPlace)
        proofPlace = try c.decode(Place.self, forKey: .proofPlace)
        yeastBoost = try c.decode(Bool.self, forKey: .yeastBoost)
        fridgeProofMinutes = try c.decodeIfPresent(Int.self, forKey: .fridgeProofMinutes)
        firstRefreshInoculum = try c.decodeIfPresent(Double.self, forKey: .firstRefreshInoculum)
        refreshPlace = try c.decodeIfPresent(Place.self, forKey: .refreshPlace) ?? .ambient
    }
}

/// Qué se hace en un paso. El número es el del refresco, el pliegue o la pieza (desde 1); el
/// control lleva el id del paso que controla. `preheat`: sacar la masa del horno con la luz a la
/// encimera y encender el horno (la fermentación final en el horno con la luz).
public enum StepAction: Hashable, Sendable, Codable {
    case refresh(Int), scald, preferment, mix, rest, bulk, fold(Int), shape, proof, moldProof, preheat, bake(piece: Int), cool, control(StepID)
}

/// Las esperas que pueden ir al horno con la luz: los refrescos del mismo día, el bloque y la
/// fermentación final (o en el molde). Con ellas se quita el horno a una espera
/// (`PlanRequest.ovenLightRefused`).
public enum OvenLightUse: String, Codable, Hashable, Sendable, CaseIterable {
    case refresh, bulk, proof

    /// La espera de ese paso; `nil` si el paso no es una de ellas.
    public init?(_ action: StepAction) {
        switch action {
        case .refresh: self = .refresh
        case .bulk: self = .bulk
        case .proof, .moldProof: self = .proof
        default: return nil
        }
    }
}

/// Cómo ocupa un paso al panadero: con las manos, esperando, mirando la masa o con el horno.
public enum StepKind: Sendable, Codable {
    case hands, wait, control, oven
}

/// Un paso del plan con su hora.
///
/// - Los refrescos y el fermento de víspera empiezan con manos (`kind == .hands`,
///   `PlannedStep.mixingMinutes` minutos) y siguen con su espera: `minutes` cuenta las dos cosas,
///   desde que se hace la mezcla hasta el paso siguiente.
/// - En una espera de fermentación (refrescos, fermento de víspera, bloque, fermentación final),
///   `idealMinutes` es lo que pide el modelo; `minutes` puede ser mayor si un hueco retrasa el
///   paso siguiente. `meanCelsius` es la temperatura media de la espera real.
/// - `place`: dónde está la masa durante la espera; en "bake-i", de dónde sale la pieza (la
///   nevera si ha esperado a que quedara libre la olla o el molde).
/// - `process` y `factor`: en una espera de fermentación, qué proceso es y el factor de velocidad
///   con el que se calculó `idealMinutes` (lo que mira la horneada al responder un control).
/// - `vessel`: en "bake-i" y "oven-i", el recipiente; `ovenStages`, en "oven-i", las fases del horno
///   de ese recipiente (`ovenCelsius` lleva la temperatura de cada una). Un plan guardado antes del
///   recipiente no los trae.
public struct PlannedStep: Sendable, Equatable, Codable {
    /// Minutos con manos al principio de un refresco, del fermento de víspera o del escaldado.
    public static let mixingMinutes = 10
    /// Lo que tarda el horno en calentarse: con la fermentación final en el horno con la luz, la masa
    /// sale a la encimera este tiempo antes de hornear.
    public static let preheatMinutes = 45

    public let id: StepID
    public let action: StepAction
    public let kind: StepKind
    public internal(set) var start: Instant
    public internal(set) var minutes: Int
    public internal(set) var place: Place?
    public internal(set) var ingredients: [Ingredient]
    public internal(set) var waterCelsius: Double?
    public internal(set) var ovenCelsius: [Int]
    public internal(set) var signals: [String]
    public internal(set) var idealMinutes: Int?
    public internal(set) var meanCelsius: Double?
    public internal(set) var process: FermentationProcess?
    public internal(set) var factor: Double?
    public internal(set) var vessel: Vessel?
    public internal(set) var ovenStages: [OvenStage]?
    /// En una espera de fermentación entera calculada con el modelo, de qué salen sus
    /// `idealMinutes` (`WaitBreakdown`); `nil` en las demás (la nevera, lo que falta tras un
    /// «Todavía no») y en un plan guardado antes de tenerlo.
    public internal(set) var breakdown: WaitBreakdown?

    init(id: StepID, action: StepAction, kind: StepKind, start: Instant, minutes: Int, place: Place? = nil,
                ingredients: [Ingredient] = [], waterCelsius: Double? = nil, ovenCelsius: [Int] = [],
                signals: [String] = [], idealMinutes: Int? = nil, meanCelsius: Double? = nil,
                process: FermentationProcess? = nil, factor: Double? = nil, vessel: Vessel? = nil, ovenStages: [OvenStage]? = nil) {
        self.id = id
        self.action = action
        self.kind = kind
        self.start = start
        self.minutes = minutes
        self.place = place
        self.ingredients = ingredients
        self.waterCelsius = waterCelsius
        self.ovenCelsius = ovenCelsius
        self.signals = signals
        self.idealMinutes = idealMinutes
        self.meanCelsius = meanCelsius
        self.process = process
        self.factor = factor
        self.vessel = vessel
        self.ovenStages = ovenStages
    }

    /// Minutos desde `start` en los que hace falta estar en casa: las manos de un paso (solo la
    /// mezcla en un refresco o en el fermento de víspera), el horno entero, 0 en un control y en
    /// una espera.
    public var attendedMinutes: Int {
        switch kind {
        case .wait, .control: 0
        case .oven: minutes
        case .hands:
            switch action {
            case .refresh, .preferment: Swift.min(minutes, Self.mixingMinutes)
            default: minutes
            }
        }
    }
}

/// Un plan completo con las opciones que lo generaron.
public struct Plan: Sendable, Equatable, Codable {
    public let options: PlanOptions
    public internal(set) var steps: [PlannedStep]
    /// Temperatura a la que queda la masa final al mezclarla (fricción incluida).
    public internal(set) var doughCelsius: Double

    init(options: PlanOptions, steps: [PlannedStep], doughCelsius: Double) {
        self.options = options
        self.steps = steps
        self.doughCelsius = doughCelsius
    }

    /// El pan listo: el final de "cool" (o del último paso si no hay enfriado). Un plan sin pasos
    /// (que `PlanBuilder` nunca devuelve; solo uno construido o leído a mano) da el instante 0 UTC.
    public var ready: Instant {
        if let cool = steps.last(where: { $0.action == .cool }) { return cool.start.adding(minutes: cool.minutes) }
        let ends = steps.map { $0.start.adding(minutes: $0.minutes) }
        return ends.max { $0.secondsSinceEpoch < $1.secondsSinceEpoch } ?? Instant(secondsSinceEpoch: 0, utcOffsetSeconds: 0)
    }
}

/// Desde dónde se rehace un plan en curso.
struct ResumePoint: Sendable {
    /// Pasos ya hechos: se copian tal cual, con sus horas.
    let done: [PlannedStep]
    /// Ahora: lo que queda empieza aquí.
    let at: Instant
    /// Parte de la espera de fermentación en curso que falta (1 = entera), contada desde `at`; `nil`:
    /// la que diga el modelo con la espera entera desde su inicio (sin nada observado, su final no
    /// cambia). Una espera nueva que empieza en `at` la hace entera.
    let remainingFraction: Double?
    /// Factor de velocidad que sustituye al de ese proceso.
    let factorOverride: [FermentationProcess: Double]
    /// °C que se suman al objetivo de temperatura del primer paso no hecho que calcula agua (un
    /// refresco, el fermento de víspera o la mezcla): −2 tras un «se ha pasado».
    var nextWaterTargetOffset: Double = 0
    /// Las esperas cuya masa salió del horno con la luz, y cuándo (`Bake.ovenLightOut`).
    var ovenLightOut: [StepID: Instant] = [:]
    /// Las esperas cuya masa cambió de sitio con ella dentro, y cuándo (`Bake.placeFrom`).
    var placeFrom: [StepID: Instant] = [:]

    init(done: [PlannedStep], at: Instant, remainingFraction: Double?, factorOverride: [FermentationProcess: Double]) {
        self.done = done
        self.at = at
        self.remainingFraction = remainingFraction
        self.factorOverride = factorOverride
    }
}
