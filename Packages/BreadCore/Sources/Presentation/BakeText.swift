import Domain

/// Cómo se nombra una horneada: qué pan y cuánto.
public enum BakeText {
    /// «Pan de trigo con masa madre de trigo».
    public static func title(_ request: PlanRequest) -> String {
        "\(request.recipe.name) \(fermentName(request.ferment))"
    }

    /// «2 × 960 g · olla» o «2 × 740 g · molde de 20 cm».
    public static func amount(_ request: PlanRequest) -> String {
        let vessel: String
        switch request.recipe.vessel {
        case .pot: vessel = "olla"
        case .mold(let cm): vessel = "molde de \(cm) cm"
        }
        return "\(request.pieces) × \(ClaudeText.grams(request.pieceWeight)) · \(vessel)"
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
