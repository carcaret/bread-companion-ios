import Domain

/// Los textos de las masas madre.
public enum StarterText {
    /// «Trigo» o «Centeno»; si hay más de una del mismo tipo en `starters`, la segunda es «Trigo 2».
    public static func name(_ starter: StarterState, among starters: [StarterState]) -> String {
        let base = kind(starter.kind)
        let sameKind = starters.filter { $0.kind == starter.kind }
        guard let position = sameKind.firstIndex(where: { $0.id == starter.id }), position > 0 else { return base }
        return "\(base) \(position + 1)"
    }

    /// «15 g en la nevera · refrescada el 23 sept».
    public static func line(_ starter: StarterState) -> String {
        "\(Int(starter.grams.rounded())) g en la nevera · refrescada el \(TimeText.day(starter.lastRefreshed))"
    }

    /// El tipo: «Trigo» o «Centeno».
    public static func kind(_ kind: FermentKind) -> String {
        kind == .ryeStarter ? "Centeno" : "Trigo"
    }

    /// «15 g», al gramo.
    public static func grams(_ value: Double) -> String {
        "\(Int(value.rounded())) g"
    }

    // MARK: - La pantalla

    public static let add = "Nueva masa madre"
    public static let empty = "Todavía no tienes masa madre"
    public static let emptyHint = "Añade con + la que tengas en la nevera."
    public static let kindLabel = "Tipo"
    public static let gramsLabel = "Tienes"
    public static let refreshedLabel = "Refrescada el"
    public static let save = "Guardar"
    public static let delete = "Borrar"
    /// Al borrar la masa madre del pan en marcha.
    public static let inUseTitle = "No se puede borrar"
    public static let inUseMessage = "La usa el pan que tienes en marcha. Bórrala cuando lo termines."
    public static let ok = "Vale"
}
