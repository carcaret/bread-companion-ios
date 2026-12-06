import Domain

/// Los nombres de los ingredientes de un paso.
public enum IngredientText {
    /// «Harina», «Refresco 1»… Un extra, con el nombre que tiene en la receta («sirope»).
    public static func name(_ kind: IngredientKind) -> String {
        switch kind {
        case .starter: "Masa madre"
        case .refresh(let number): "Refresco \(number)"
        case .flour: "Harina"
        case .water: "Agua"
        case .salt: "Sal"
        case .preferment: "Fermento"
        case .freshYeast: "Levadura fresca"
        case .dryYeast: "Levadura seca"
        case .scald: "Escaldado"
        case .extra(let name): name
        }
    }
}
