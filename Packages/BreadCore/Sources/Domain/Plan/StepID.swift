/// Qué paso es, dentro de un plan: único en él y estable al rehacerlo (lo que se marca, se responde
/// o cambia se refiere a él). Los números (refresco, pliegue, pieza) empiezan en 1; el control
/// lleva el paso que controla.
///
/// Se guarda como el texto de siempre (`rawValue`: "refresh-1", "fold-2", "bake-1", "oven-1",
/// "control-bulk"…), también como clave de diccionario, así que los ficheros de antes se leen igual.
public indirect enum StepID: Hashable, Sendable {
    case refresh(Int), scald, preferment, mix, rest, bulk, fold(Int), shape, proof, moldProof, preheat
    /// Meter la pieza en el horno (con manos).
    case bake(piece: Int)
    /// La pieza dentro del horno.
    case oven(piece: Int)
    case cool
    case control(of: StepID)

    /// El número del refresco; `nil` si no es un refresco.
    public var refreshNumber: Int? {
        if case .refresh(let number) = self { number } else { nil }
    }

    private static let controlPrefix = "control-"
    private static let simple: [String: StepID] = [
        "scald": .scald, "preferment": .preferment, "mix": .mix, "rest": .rest, "bulk": .bulk, "shape": .shape,
        "proof": .proof, "moldProof": .moldProof, "preheat": .preheat, "cool": .cool,
    ]

    /// Un paso con número: "refresh-1", "fold-2", "bake-1", "oven-1".
    private static func numbered(_ name: Substring, _ number: Int) -> StepID? {
        switch name {
        case "refresh": .refresh(number)
        case "fold": .fold(number)
        case "bake": .bake(piece: number)
        case "oven": .oven(piece: number)
        default: nil
        }
    }
}

extension StepID: RawRepresentable {
    public init?(rawValue: String) {
        if rawValue.hasPrefix(Self.controlPrefix) {
            guard let controlled = StepID(rawValue: String(rawValue.dropFirst(Self.controlPrefix.count))) else { return nil }
            self = .control(of: controlled)
            return
        }
        if let id = Self.simple[rawValue] {
            self = id
            return
        }
        let parts = rawValue.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, let number = Int(parts[1]), number >= 1, String(number) == parts[1],
              let id = Self.numbered(parts[0], number)
        else { return nil }
        self = id
    }

    public var rawValue: String {
        switch self {
        case .refresh(let number): "refresh-\(number)"
        case .scald: "scald"
        case .preferment: "preferment"
        case .mix: "mix"
        case .rest: "rest"
        case .bulk: "bulk"
        case .fold(let number): "fold-\(number)"
        case .shape: "shape"
        case .proof: "proof"
        case .moldProof: "moldProof"
        case .preheat: "preheat"
        case .bake(let piece): "bake-\(piece)"
        case .oven(let piece): "oven-\(piece)"
        case .cool: "cool"
        case .control(let controlled): Self.controlPrefix + controlled.rawValue
        }
    }
}

extension StepID: CustomStringConvertible {
    public var description: String { rawValue }
}

extension StepID: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        guard let id = StepID(rawValue: raw) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "paso desconocido: \(raw)")
        }
        self = id
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Como clave de diccionario se guarda como un objeto (`{"mix": …}`), no como una lista de pares.
extension StepID: CodingKeyRepresentable {
    public var codingKey: any CodingKey { Key(stringValue: rawValue) }

    public init?<T: CodingKey>(codingKey: T) {
        self.init(rawValue: codingKey.stringValue)
    }

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }

        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }
}
