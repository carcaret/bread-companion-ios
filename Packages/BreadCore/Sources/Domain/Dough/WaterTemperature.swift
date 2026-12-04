/// A qué temperatura echar el agua para que la masa quede en la temperatura que busca la receta.
public struct WaterTemperature: Sendable {
    public struct Result: Equatable, Sendable {
        /// Temperatura del agua, ya limitada a 4 °C–`maxWater`.
        public let celsius: Double
        /// Temperatura de masa que se alcanza con esa agua (fricción incluida).
        public let reachedDough: Double
    }

    /// Calor específico (aproximado) de la harina y del agua.
    static let flourHeat = 1.7
    static let waterHeat = 4.18
    /// Límite inferior del agua, en °C.
    static let minWater = 4.0

    /// Media ponderada por masa × calor específico; la fricción se suma a esa media.
    /// - Parameters:
    ///   - target: temperatura de masa buscada.
    ///   - flour: harina añadida (gramos y temperatura).
    ///   - parts: fermentos u otras partes (composición y temperatura).
    ///   - water: agua añadida, en gramos.
    ///   - friction: °C que sube la masa al amasar.
    ///   - maxWater: temperatura máxima del agua.
    public static func forDough(
        target: Double,
        flour: (grams: Double, celsius: Double),
        parts: [(Composition, celsius: Double)],
        water: Double,
        friction: Double,
        maxWater: Double = 35
    ) -> Result {
        var capacity = flour.grams * flourHeat
        var heat = capacity * flour.celsius
        for (composition, celsius) in parts {
            let partCapacity = composition.flour * flourHeat + composition.water * waterHeat
            capacity += partCapacity
            heat += partCapacity * celsius
        }
        let waterCapacity = water * waterHeat
        let total = capacity + waterCapacity
        guard waterCapacity > 0, total > 0 else {
            // Sin agua no hay nada que regular: la masa sale como la media de lo que hay.
            let reached = (total > 0 ? heat / total : target) + friction
            return Result(celsius: min(max(target, minWater), maxWater), reachedDough: reached)
        }
        let needed = ((target - friction) * total - heat) / waterCapacity
        let celsius = min(max(needed, minWater), maxWater)
        let reached = (heat + waterCapacity * celsius) / total + friction
        return Result(celsius: celsius, reachedDough: reached)
    }
}
