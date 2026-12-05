/// Qué es un ingrediente de un paso. El texto de cada uno lo pone `Presentation`.
public enum IngredientKind: Hashable, Sendable, Codable {
    /// La masa madre del tarro (en el primer refresco) o la del último refresco (en la masa final).
    case starter
    /// Lo que dio el refresco con ese número (desde 1), como base del siguiente.
    case refresh(Int)
    case flour, water, salt
    /// El fermento de víspera de levadura.
    case preferment
    case freshYeast, dryYeast
    /// El escaldado de la víspera.
    case scald
    /// Un extra de la receta, con su nombre en ella (el sirope del centeno).
    case extra(String)
}

/// Un ingrediente con sus gramos sin redondear (se redondean al enseñarlos).
public struct Ingredient: Sendable, Equatable {
    public let kind: IngredientKind
    public let grams: Double

    init(_ kind: IngredientKind, grams: Double) {
        self.kind = kind
        self.grams = grams
    }
}

extension Ingredient: Codable {
    private enum CodingKeys: String, CodingKey {
        case kind, grams
        /// Los planes guardados antes de `kind` traen el nombre en español (`legacyKind`).
        case name
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        grams = try container.decode(Double.self, forKey: .grams)
        if let kind = try container.decodeIfPresent(IngredientKind.self, forKey: .kind) {
            self.kind = kind
        } else {
            kind = Self.legacyKind(try container.decode(String.self, forKey: .name))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(grams, forKey: .grams)
    }

    /// El ingrediente de un plan guardado con nombres: los que ponía el planificador y, si no es
    /// ninguno, un extra de la receta (que se guardaba con su nombre).
    private static func legacyKind(_ name: String) -> IngredientKind {
        switch name {
        case "Masa madre": return .starter
        case "Harina": return .flour
        case "Agua": return .water
        case "Sal": return .salt
        case "Fermento": return .preferment
        case "Levadura fresca": return .freshYeast
        case "Levadura seca": return .dryYeast
        case "Escaldado": return .scald
        default:
            let prefix = "Refresco "
            if name.hasPrefix(prefix), let number = Int(name.dropFirst(prefix.count)) { return .refresh(number) }
            return .extra(name)
        }
    }
}
