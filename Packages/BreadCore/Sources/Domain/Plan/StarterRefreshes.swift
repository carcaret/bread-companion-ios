/// Un refresco de masa madre: cuánta se toma, de dónde, y cuánta harina y agua lleva.
struct RefreshQuantities {
    /// De dónde sale la masa madre: del tarro (`.starter`) o del refresco anterior (`.refresh(n)`).
    let origin: IngredientKind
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
    /// El refresco de arranque desde la nevera parte de 5 g del tarro.
    static let wakeUpStarter = 5.0
    /// Inóculos del refresco de arranque, de más lento a más rápido.
    static let wakeUpInoculums = [0.1, 0.2, 0.5]
    /// Sin elegir, el de arranque es el 1:10:6.
    static let defaultWakeUpInoculum = 0.1

    /// Harina y agua del refresco de arranque con ese inóculo: 1:10:6 (0,1), 1:5:5 (0,2) o 1:2:2
    /// (0,5); `nil` con otro.
    static func wakeUp(inoculum: Double) -> (flour: Double, water: Double)? {
        switch inoculum {
        case 0.1: (50, 30)
        case 0.2: (25, 25)
        case 0.5: (10, 10)
        default: nil
        }
    }
    /// El refresco 1:5 al 100 % que va antes cuando el tarro no llega a 5 g.
    static let boostRatio = 5.0

    /// Si con esos días en la nevera hace falta un refresco de arranque.
    static func needsWakeUp(daysInFridge: Int) -> Bool { daysInFridge > maxDaysForSingleRefresh }

    /// El id del refresco de arranque ("refresh-1", o "refresh-2" si antes va el 1:5 de un tarro
    /// con menos de 5 g), o `nil` si no lo hay.
    static func wakeUpStepID(jar: StarterState, daysInFridge: Int) -> StepID? {
        guard needsWakeUp(daysInFridge: daysInFridge) else { return nil }
        return jar.grams < wakeUpStarter ? .refresh(2) : .refresh(1)
    }

    /// Los refrescos en orden, o `nil` si no hay masa madre bastante (también si el último pide más
    /// de lo que da el de arranque). El de arranque usa `firstInoculum` (`nil`, 0,1); el último deja
    /// `(levain + 10 g) × 1,05` con `lastInoculum` e hidratación 1.
    static func plan(
        jar: StarterState, daysInFridge: Int, levain: Double, lastInoculum: Double, firstInoculum: Double? = nil
    ) -> [RefreshQuantities]? {
        guard lastInoculum.isFinite, lastInoculum > 0, levain.isFinite, levain > 0 else { return nil }
        let days = Swift.max(0, daysInFridge)
        var refreshes: [RefreshQuantities] = []
        var available = Composition(weight: jar.grams, hydration: jar.hydration)

        func add(_ grams: Double, flour: Double, water: Double) -> Bool {
            guard grams > 0, grams <= available.weight + 1e-9 else { return false }
            let first = refreshes.isEmpty
            let refresh = RefreshQuantities(
                origin: first ? .starter : .refresh(refreshes.count), grams: grams,
                source: available.portion(grams), flour: flour, water: water, inoculum: grams / flour,
                fromFridge: first, coldStartDays: first ? days : nil)
            refreshes.append(refresh)
            available = refresh.result
            return true
        }

        if needsWakeUp(daysInFridge: days) {
            guard jar.grams >= minimumJarGrams, let wakeUp = wakeUp(inoculum: firstInoculum ?? defaultWakeUpInoculum) else { return nil }
            if jar.grams < wakeUpStarter {
                let all = jar.grams
                guard add(all, flour: all * boostRatio, water: all * boostRatio) else { return nil }
            }
            guard add(wakeUpStarter, flour: wakeUp.flour, water: wakeUp.water) else { return nil }
        }

        let total = (levain + reserveGrams) * margin
        let starter = total / (1 + 2 / lastInoculum)
        guard add(starter, flour: starter / lastInoculum, water: starter / lastInoculum) else { return nil }
        return refreshes
    }
}
