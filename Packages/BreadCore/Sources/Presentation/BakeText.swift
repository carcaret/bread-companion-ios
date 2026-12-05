import Domain

/// Cómo se nombra una horneada: qué pan y cuánto.
public enum BakeText {
    /// «Pan de trigo con masa madre de trigo».
    public static func title(_ request: PlanRequest) -> String {
        "\(request.recipe.name) \(fermentName(request.ferment))"
    }

    /// «2 × 960 g · suelto», «2 × 960 g · olla» o «2 × 700 g · molde de 20 cm»: el recipiente elegido.
    public static func amount(_ request: PlanRequest) -> String {
        "\(request.pieces) × \(ClaudeText.grams(request.pieceWeight)) · \(vessel(request.vessel))"
    }

    /// «suelto», «molde de 20 cm» u «olla».
    public static func vessel(_ vessel: Vessel) -> String {
        switch vessel {
        case .loose: "suelto"
        case .mold(let cm): "molde de \(cm) cm"
        case .pot: "olla"
        }
    }

    private static func fermentName(_ kind: FermentKind) -> String {
        switch kind {
        case .freshYeast: "con levadura fresca"
        case .dryYeast: "con levadura seca"
        case .yeastPreferment: "con fermento de víspera"
        case .wheatStarter: "con masa madre de trigo"
        case .ryeStarter: "con masa madre de centeno"
        }
    }
}
