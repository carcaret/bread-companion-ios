/// Una receta de pan: fórmula, fermentos admitidos, pasos, recipientes admitidos (cada uno con su
/// horneado), reglas de calidad y puntos de control.
public struct Recipe: Sendable, Equatable {
    public let id: String
    public let name: String
    /// Agua / harina total, sin contar los extras.
    public let hydration: Double
    public let saltRatio: Double
    public let extras: [Extra]
    public let scald: Scald?
    public let ferments: [FermentOption]
    public let steps: [StepTemplate]
    /// Gramos por pieza.
    public let pieceWeight: Double
    /// Los recipientes que admite, cada uno con su horneado, en el orden en que se enseñan.
    public let vessels: [VesselBake]
    /// El que propone por defecto: uno de `vessels`.
    public let defaultVessel: Vessel
    public let rules: QualityRules
    public let controls: [ControlPoint]

    public init(id: String, name: String, hydration: Double, saltRatio: Double, extras: [Extra], scald: Scald?,
                ferments: [FermentOption], steps: [StepTemplate], pieceWeight: Double, vessels: [VesselBake], defaultVessel: Vessel,
                rules: QualityRules, controls: [ControlPoint]) {
        self.id = id
        self.name = name
        self.hydration = hydration
        self.saltRatio = saltRatio
        self.extras = extras
        self.scald = scald
        self.ferments = ferments
        self.steps = steps
        self.pieceWeight = pieceWeight
        self.vessels = vessels
        self.defaultVessel = defaultVessel
        self.rules = rules
        self.controls = controls
    }

    /// El horneado de ese recipiente, o `nil` si la receta no lo admite.
    public func bake(in vessel: Vessel) -> VesselBake? {
        vessels.first { $0.vessel == vessel }
    }
}

extension Recipe: Codable {
    private enum Key: String, CodingKey {
        case id, name, hydration, saltRatio, extras, scald, ferments, steps, pieceWeight, vessels, defaultVessel, rules, controls
    }

    /// Lo que se guardaba antes de poder elegir el recipiente: uno fijo y el horno en el paso `bake`.
    private enum LegacyKey: String, CodingKey { case vessel, steps }

    /// El paso `bake` de antes: `{"step": "bake", "minutes": 45, "ovenCelsius": [250, 230]}`.
    private struct LegacyStep: Decodable {
        let step: String
        let minutes: Int?
        let ovenCelsius: [Int]?
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        hydration = try c.decode(Double.self, forKey: .hydration)
        saltRatio = try c.decode(Double.self, forKey: .saltRatio)
        extras = try c.decode([Extra].self, forKey: .extras)
        scald = try c.decodeIfPresent(Scald.self, forKey: .scald)
        ferments = try c.decode([FermentOption].self, forKey: .ferments)
        steps = try c.decode([StepTemplate].self, forKey: .steps)
        pieceWeight = try c.decode(Double.self, forKey: .pieceWeight)
        rules = try c.decode(QualityRules.self, forKey: .rules)
        controls = try c.decode([ControlPoint].self, forKey: .controls)
        if c.contains(.vessels) {
            vessels = try c.decode([VesselBake].self, forKey: .vessels)
            defaultVessel = try c.decode(Vessel.self, forKey: .defaultVessel)
        } else {
            // Una receta guardada con una horneada antes del recipiente: el suyo es el único y el
            // de por defecto, con el horno de su paso `bake` (sin fases con minutos).
            let legacy = try decoder.container(keyedBy: LegacyKey.self)
            let vessel = try legacy.decode(Vessel.self, forKey: .vessel)
            let bake = try legacy.decode([LegacyStep].self, forKey: .steps).first { $0.step == "bake" }
            let stages = (bake?.ovenCelsius ?? []).map { OvenStage(minutes: nil, celsius: $0...$0, cover: nil) }
            vessels = [VesselBake(vessel: vessel, minutes: bake?.minutes ?? 0, stages: stages)]
            defaultVessel = vessel
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(hydration, forKey: .hydration)
        try c.encode(saltRatio, forKey: .saltRatio)
        try c.encode(extras, forKey: .extras)
        try c.encodeIfPresent(scald, forKey: .scald)
        try c.encode(ferments, forKey: .ferments)
        try c.encode(steps, forKey: .steps)
        try c.encode(pieceWeight, forKey: .pieceWeight)
        try c.encode(vessels, forKey: .vessels)
        try c.encode(defaultVessel, forKey: .defaultVessel)
        try c.encode(rules, forKey: .rules)
        try c.encode(controls, forKey: .controls)
    }
}

/// Ingrediente extra (sirope...), como proporción de la harina total. No cuenta en la hidratación.
public struct Extra: Codable, Sendable, Equatable {
    public let name: String
    public let ratio: Double

    public init(name: String, ratio: Double) {
        self.name = name
        self.ratio = ratio
    }
}

/// Escaldado de víspera.
public struct Scald: Codable, Sendable, Equatable {
    /// Parte de la harina total que se escalda.
    public let flourShare: Double
    public let hydration: Double
    public let waterCelsius: Double
    /// Minutos mínimos entre el escaldado y la mezcla.
    public let minLeadMinutes: Int

    public init(flourShare: Double, hydration: Double, waterCelsius: Double, minLeadMinutes: Int) {
        self.flourShare = flourShare
        self.hydration = hydration
        self.waterCelsius = waterCelsius
        self.minLeadMinutes = minLeadMinutes
    }
}

/// Un fermento admitido por la receta. Masa madre y fermento de víspera: peso / harina total;
/// levadura: gramos / harina total. Los rangos se escriben en JSON como `[mínimo, máximo]`.
public struct FermentOption: Codable, Sendable, Equatable {
    public let kind: FermentKind
    public let hydration: Double
    public let allowed: ClosedRange<Double>
    public let preferred: ClosedRange<Double>

    public init(kind: FermentKind, hydration: Double, allowed: ClosedRange<Double>, preferred: ClosedRange<Double>) {
        self.kind = kind
        self.hydration = hydration
        self.allowed = allowed
        self.preferred = preferred
    }
}

/// Plantilla de un paso. En JSON: `{"step": "bulk", "folds": 4, "foldEvery": 30}`. El horno
/// (`{"step": "bake"}`) sale del recipiente elegido: ver `VesselBake`.
public enum StepTemplate: Sendable, Equatable, Codable {
    case scald
    case mix(minutes: Int)
    case rest(minutes: Int)
    case bulk(folds: Int, foldEvery: Int)
    case shape(minutes: Int)
    case proof
    case moldProof
    case bake
    case cool(minutes: Int)

    private enum Key: String, CodingKey { case step, minutes, folds, foldEvery }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        let name = try c.decode(String.self, forKey: .step)
        switch name {
        case "scald": self = .scald
        case "mix": self = .mix(minutes: try c.decode(Int.self, forKey: .minutes))
        case "rest": self = .rest(minutes: try c.decode(Int.self, forKey: .minutes))
        case "bulk": self = .bulk(folds: try c.decode(Int.self, forKey: .folds), foldEvery: try c.decode(Int.self, forKey: .foldEvery))
        case "shape": self = .shape(minutes: try c.decode(Int.self, forKey: .minutes))
        case "proof": self = .proof
        case "moldProof": self = .moldProof
        // Las recetas de antes traían aquí los minutos y las temperaturas: las lee `Recipe`.
        case "bake": self = .bake
        case "cool": self = .cool(minutes: try c.decode(Int.self, forKey: .minutes))
        default:
            throw DecodingError.dataCorruptedError(forKey: .step, in: c, debugDescription: "paso desconocido: \(name)")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        switch self {
        case .scald: try c.encode("scald", forKey: .step)
        case .mix(let m): try c.encode("mix", forKey: .step); try c.encode(m, forKey: .minutes)
        case .rest(let m): try c.encode("rest", forKey: .step); try c.encode(m, forKey: .minutes)
        case .bulk(let folds, let every):
            try c.encode("bulk", forKey: .step); try c.encode(folds, forKey: .folds); try c.encode(every, forKey: .foldEvery)
        case .shape(let m): try c.encode("shape", forKey: .step); try c.encode(m, forKey: .minutes)
        case .proof: try c.encode("proof", forKey: .step)
        case .moldProof: try c.encode("moldProof", forKey: .step)
        case .bake: try c.encode("bake", forKey: .step)
        case .cool(let m): try c.encode("cool", forKey: .step); try c.encode(m, forKey: .minutes)
        }
    }
}

/// Dónde se hornea. En JSON: `{"type": "loose"}`, `{"type": "mold", "cm": 20}` o `{"type": "pot"}`.
public enum Vessel: Sendable, Hashable, Codable {
    /// Suelto, sobre la bandeja o la piedra, con vapor.
    case loose
    case mold(cm: Int)
    /// Olla de hierro con tapa.
    case pot

    /// Gramos por pieza que admite como mucho (decisión del usuario): suelto 1 kg, molde 700 g,
    /// olla 2 kg. Se puede poner menos, nunca más.
    public var maxPieceWeight: Double {
        switch self {
        case .loose: 1000
        case .mold: 700
        case .pot: 2000
        }
    }

    /// El peso por pieza dentro del máximo: si lo pasa, el máximo.
    public func clamped(pieceWeight: Double) -> Double {
        Swift.min(pieceWeight, maxPieceWeight)
    }

    private enum Key: String, CodingKey { case type, cm }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        let type = try c.decode(String.self, forKey: .type)
        switch type {
        case "loose": self = .loose
        case "pot": self = .pot
        case "mold": self = .mold(cm: try c.decode(Int.self, forKey: .cm))
        default:
            throw DecodingError.dataCorruptedError(forKey: .type, in: c, debugDescription: "recipiente desconocido: \(type)")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        switch self {
        case .loose: try c.encode("loose", forKey: .type)
        case .pot: try c.encode("pot", forKey: .type)
        case .mold(let cm): try c.encode("mold", forKey: .type); try c.encode(cm, forKey: .cm)
        }
    }
}

/// Un recipiente que admite la receta, con su horneado: los minutos de horno en total y sus fases.
/// En JSON: `{"vessel": {"type": "pot"}, "minutes": 45, "stages": [...]}`; `signals`, si las hay, son
/// las del control de después del horno con este recipiente («¿Está hecho?»).
public struct VesselBake: Codable, Sendable, Equatable {
    public let vessel: Vessel
    /// Minutos de horno, de meter la pieza a sacarla.
    public let minutes: Int
    /// Las fases, por orden. La última suele ir sin minutos: dura hasta `minutes`.
    public let stages: [OvenStage]
    /// Las señales del control tras el horno con este recipiente; sin ellas, el de la receta (si tiene).
    public let signals: [String]?

    public init(vessel: Vessel, minutes: Int, stages: [OvenStage], signals: [String]? = nil) {
        self.vessel = vessel
        self.minutes = minutes
        self.stages = stages
        self.signals = signals
    }

    /// La temperatura de cada fase (la más alta si es un rango): `[250, 230]`.
    public var ovenCelsius: [Int] { stages.map(\.celsius.upperBound) }
}

/// Una fase del horno: cuánto dura (`nil`: hasta el final), a qué temperatura (un rango, en JSON
/// `[220, 230]`; una sola, `[250, 250]`) y si va con tapa o con vapor.
public struct OvenStage: Codable, Sendable, Equatable {
    public let minutes: Int?
    public let celsius: ClosedRange<Int>
    public let cover: OvenCover?

    public init(minutes: Int?, celsius: ClosedRange<Int>, cover: OvenCover?) {
        self.minutes = minutes
        self.celsius = celsius
        self.cover = cover
    }
}

/// Con tapa o sin ella (olla), con vapor o sin él (suelto).
public enum OvenCover: String, Codable, Sendable {
    case lid, noLid, steam, noSteam
}

/// Límites de calidad de la receta (temperaturas en °C, tiempos en horas).
public struct QualityRules: Codable, Sendable, Equatable {
    public let doughCelsius: ClosedRange<Double>
    public let refreshCelsius: ClosedRange<Double>?
    public let maxWaterCelsius: Double
    /// Temperatura de la casa a partir de la cual la fermentación final va a la nevera.
    public let fridgeProofAbove: Double?
    public let fridgeProofHours: ClosedRange<Double>?

    public init(doughCelsius: ClosedRange<Double>, refreshCelsius: ClosedRange<Double>?, maxWaterCelsius: Double,
                fridgeProofAbove: Double?, fridgeProofHours: ClosedRange<Double>?) {
        self.doughCelsius = doughCelsius
        self.refreshCelsius = refreshCelsius
        self.maxWaterCelsius = maxWaterCelsius
        self.fridgeProofAbove = fridgeProofAbove
        self.fridgeProofHours = fridgeProofHours
    }
}

/// Punto de control: tras el paso `after` la app pregunta «¿Está lista?».
public struct ControlPoint: Codable, Sendable, Equatable {
    /// Tras qué paso de la receta: cada refresco, el fermento de víspera, el bloque, la
    /// fermentación final (o en molde) o el horno (la última pieza).
    public enum After: String, Codable, Sendable {
        case refresh, preferment, bulk, proof, moldProof, bake
    }

    public let after: After
    public let signals: [String]

    public init(after: After, signals: [String]) {
        self.after = after
        self.signals = signals
    }
}
