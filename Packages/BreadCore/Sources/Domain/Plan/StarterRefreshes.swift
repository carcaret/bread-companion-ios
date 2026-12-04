/// Un refresco de masa madre: cuánta se toma, de dónde, y cuánta harina y agua lleva.
struct RefreshQuantities {
    /// "Masa madre" (del tarro) o "Refresco N" (del anterior).
    let sourceName: String
    /// Gramos de masa madre que se toman (exactos, para enseñarlos).
    let grams: Double
    let source: Composition
    let flour: Double
    let water: Double
    /// Masa madre / harina añadida.
    let inoculum: Double
    /// La masa madre sale de la nevera (4 °C) en el primer refresco.
    let fromFridge: Bool
    let coldStartDays: Int?

    var result: Composition { source.refreshed(flour: flour, water: water) }
}

/// Los refrescos que llevan la masa madre del tarro al fermento de la masa final.
enum StarterRefreshes {
    /// A partir de cuántos días en la nevera hacen falta dos refrescos.
    static let maxDaysForSingleRefresh = 3
    /// Lo que se guarda además del fermento, y el margen por lo que se queda en el bote.
    static let reserveGrams = 10.0
    static let margin = 1.05
    /// Con menos que esto en el tarro no hay de dónde partir.
    static let minimumJarGrams = 2.0
    /// El refresco de arranque 1:10:6 desde la nevera.
    static let wakeUpStarter = 5.0
    static let wakeUpFlour = 50.0
    static let wakeUpWater = 30.0
    /// El refresco 1:5 al 100 % que va antes cuando el tarro no llega a 5 g.
    static let boostRatio = 5.0

    /// Los refrescos en orden, o `nil` si no hay masa madre bastante. El último deja
    /// `(levain + 10 g) × 1,05` con `lastInoculum` e hidratación 1.
    static func plan(jar: StarterState, daysInFridge: Int, levain: Double, lastInoculum: Double) -> [RefreshQuantities]? {
        guard lastInoculum.isFinite, lastInoculum > 0, levain.isFinite, levain > 0 else { return nil }
        let days = Swift.max(0, daysInFridge)
        var refreshes: [RefreshQuantities] = []
        var available = Composition(weight: jar.grams, hydration: jar.hydration)

        func add(_ grams: Double, flour: Double, water: Double) -> Bool {
            guard grams > 0, grams <= available.weight + 1e-9 else { return false }
            let first = refreshes.isEmpty
            let refresh = RefreshQuantities(
                sourceName: first ? "Masa madre" : "Refresco \(refreshes.count)", grams: grams,
                source: available.portion(grams), flour: flour, water: water, inoculum: grams / flour,
                fromFridge: first, coldStartDays: first ? days : nil)
            refreshes.append(refresh)
            available = refresh.result
            return true
        }

        if days > maxDaysForSingleRefresh {
            guard jar.grams >= minimumJarGrams else { return nil }
            if jar.grams < wakeUpStarter {
                let all = jar.grams
                guard add(all, flour: all * boostRatio, water: all * boostRatio) else { return nil }
            }
            guard add(wakeUpStarter, flour: wakeUpFlour, water: wakeUpWater) else { return nil }
        }

        let total = (levain + reserveGrams) * margin
        let starter = total / (1 + 2 / lastInoculum)
        guard add(starter, flour: starter / lastInoculum, water: starter / lastInoculum) else { return nil }
        return refreshes
    }
}
