/// El fermento que levanta la masa.
public enum FermentKind: String, Codable, Sendable {
    case freshYeast, dryYeast, yeastPreferment, wheatStarter, ryeStarter

    /// Masa madre (de trigo o de centeno): tiene tarro, refrescos y factor propio.
    public var isStarter: Bool { self == .wheatStarter || self == .ryeStarter }
}

/// Cada fermentación que el modelo sabe medir.
public enum FermentationProcess: Hashable, Sendable, Codable {
    /// Refresco de un fermento.
    case refresh(FermentKind)
    /// Fermento de levadura de víspera.
    case yeastPreferment
    /// Fermentación en bloque con ese fermento.
    case bulk(FermentKind)
    /// Fermentación final con ese fermento.
    case finalProof(FermentKind)
    /// Fermentación en molde (centeno).
    case moldProof(FermentKind)
}
