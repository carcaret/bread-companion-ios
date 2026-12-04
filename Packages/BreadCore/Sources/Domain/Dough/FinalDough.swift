/// La masa final: las partes ya preparadas (fermento, escaldado), más la harina y el agua que se añaden y la sal.
struct FinalDough: Equatable, Sendable {
    let parts: [Composition]
    let addedFlour: Double
    let addedWater: Double
    let salt: Double

    var totalFlour: Double { parts.reduce(addedFlour) { $0 + $1.flour } }
    var totalWater: Double { parts.reduce(addedWater) { $0 + $1.water } }
    var weight: Double { totalFlour + totalWater + salt }

    /// Resuelve a partir de la harina añadida: la harina total es esa más la de las partes.
    static func solve(parts: [Composition], addedFlour: Double, hydration: Double, saltRatio: Double) -> FinalDough {
        let totalFlour = addedFlour + parts.reduce(0) { $0 + $1.flour }
        return solve(totalFlour: totalFlour, hydration: hydration, saltRatio: saltRatio, parts: parts)
    }

    /// Resuelve a partir de la harina total (partes incluidas). Si las partes ya aportan más harina
    /// o agua de la objetivo, lo añadido queda en 0 y el exceso queda en los totales.
    static func solve(totalFlour: Double, hydration: Double, saltRatio: Double, parts: [Composition]) -> FinalDough {
        let partsFlour = parts.reduce(0) { $0 + $1.flour }
        let partsWater = parts.reduce(0) { $0 + $1.water }
        return FinalDough(
            parts: parts,
            addedFlour: max(0, totalFlour - partsFlour),
            addedWater: max(0, totalFlour * hydration - partsWater),
            salt: totalFlour * saltRatio
        )
    }
}
