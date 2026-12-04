/// Una receta de pan: fórmula, fermentos admitidos, pasos, reglas de calidad y puntos de control.
public struct Recipe: Codable, Sendable, Equatable {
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
    public let vessel: Vessel
    public let rules: QualityRules
    public let controls: [ControlPoint]

    public init(id: String, name: String, hydration: Double, saltRatio: Double, extras: [Extra], scald: Scald?,
                ferments: [FermentOption], steps: [StepTemplate], pieceWeight: Double, vessel: Vessel,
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
        self.vessel = vessel
        self.rules = rules
        self.controls = controls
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

/// Plantilla de un paso. En JSON: `{"step": "bulk", "folds": 4, "foldEvery": 30}`.
public enum StepTemplate: Sendable, Equatable, Codable {
    case scald
    case mix(minutes: Int)
    case rest(minutes: Int)
    case bulk(folds: Int, foldEvery: Int)
    case shape(minutes: Int)
    case proof
    case moldProof
    case bake(minutes: Int, ovenCelsius: [Int])
    case cool(minutes: Int)

    private enum Key: String, CodingKey { case step, minutes, folds, foldEvery, ovenCelsius }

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
        case "bake": self = .bake(minutes: try c.decode(Int.self, forKey: .minutes), ovenCelsius: try c.decode([Int].self, forKey: .ovenCelsius))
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
        case .bake(let m, let oven):
            try c.encode("bake", forKey: .step); try c.encode(m, forKey: .minutes); try c.encode(oven, forKey: .ovenCelsius)
        case .cool(let m): try c.encode("cool", forKey: .step); try c.encode(m, forKey: .minutes)
        }
    }
}

/// Dónde se hornea. En JSON: `{"type": "pot"}` o `{"type": "mold", "cm": 20}`.
public enum Vessel: Sendable, Equatable, Codable {
    case pot
    case mold(cm: Int)

    private enum Key: String, CodingKey { case type, cm }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        let type = try c.decode(String.self, forKey: .type)
        switch type {
        case "pot": self = .pot
        case "mold": self = .mold(cm: try c.decode(Int.self, forKey: .cm))
        default:
            throw DecodingError.dataCorruptedError(forKey: .type, in: c, debugDescription: "recipiente desconocido: \(type)")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        switch self {
        case .pot: try c.encode("pot", forKey: .type)
        case .mold(let cm): try c.encode("mold", forKey: .type); try c.encode(cm, forKey: .cm)
        }
    }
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

/// Punto de control: tras el paso `after` (`refresh`, `bulk`, `proof`, `moldProof`, `bake`) la app pregunta «¿Está lista?».
public struct ControlPoint: Codable, Sendable, Equatable {
    public let after: String
    public let signals: [String]

    public init(after: String, signals: [String]) {
        self.after = after
        self.signals = signals
    }
}
