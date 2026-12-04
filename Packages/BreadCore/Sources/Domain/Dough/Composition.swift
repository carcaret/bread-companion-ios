/// Harina y agua de una masa o fermento, en gramos. El peso y la hidratación se derivan.
public struct Composition: Equatable, Sendable, Codable {
    public var flour: Double
    public var water: Double

    public init(flour: Double, water: Double) {
        self.flour = flour
        self.water = water
    }

    /// Composición de `weight` gramos con la hidratación dada (agua / harina).
    public init(weight: Double, hydration: Double) {
        let flour = weight / (1 + hydration)
        self.init(flour: flour, water: weight - flour)
    }

    public var weight: Double { flour + water }

    /// Agua / harina; 0 si no hay harina.
    public var hydration: Double { flour > 0 ? water / flour : 0 }

    public static func + (lhs: Composition, rhs: Composition) -> Composition {
        Composition(flour: lhs.flour + rhs.flour, water: lhs.water + rhs.water)
    }

    /// Porción de `grams` gramos con la misma hidratación; vacía si la composición no pesa nada.
    public func portion(_ grams: Double) -> Composition {
        guard weight > 0 else { return Composition(flour: 0, water: 0) }
        let factor = grams / weight
        return Composition(flour: flour * factor, water: water * factor)
    }

    /// Resultado de añadir harina y agua frescas (un refresco).
    public func refreshed(flour addedFlour: Double, water addedWater: Double) -> Composition {
        Composition(flour: flour + addedFlour, water: water + addedWater)
    }
}
