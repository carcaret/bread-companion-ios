import Domain

/// Los textos de las masas madre.
public enum StarterText {
    /// «Trigo» o «Centeno»; si hay más de una del mismo tipo en `starters`, la segunda es «Trigo 2».
    public static func name(_ starter: StarterState, among starters: [StarterState]) -> String {
        let base = starter.kind == .ryeStarter ? "Centeno" : "Trigo"
        let sameKind = starters.filter { $0.kind == starter.kind }
        guard let position = sameKind.firstIndex(where: { $0.id == starter.id }), position > 0 else { return base }
        return "\(base) \(position + 1)"
    }

    /// «15 g en la nevera · refrescada el 23 sept».
    public static func line(_ starter: StarterState) -> String {
        "\(Int(starter.grams.rounded())) g en la nevera · refrescada el \(TimeText.day(starter.lastRefreshed))"
    }
}
