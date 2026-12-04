/// Lo que hay que preparar antes de la masa final según el fermento.
enum FermentPreparation {
    case starter(jar: StarterState, refreshes: [RefreshQuantities])
    case preferment(flour: Double, water: Double, yeast: Double)
    case yeast
}

/// Las cantidades de la masa final: harina total, partes, lo que se añade y los ingredientes de la mezcla.
struct DoughFormula {
    /// Fermento de víspera por gramo de harina total: 200 g de harina, 120 g de agua y 1 g de
    /// levadura fresca por 500 g.
    static let prefermentFlour = 0.4
    static let prefermentWater = 0.24
    static let prefermentYeast = 0.002
    /// Levadura / harina del fermento de víspera, para el modelo.
    static let prefermentInoculum = 0.005
    /// Levadura de apoyo: gramos de levadura fresca por gramo de harina total.
    static let boostYeast = 2.5 / 1000

    let totalFlour: Double
    let preparation: FermentPreparation
    let dough: FinalDough
    let mixIngredients: [Ingredient]

    /// `start` fija el día con el que se cuentan los días de la masa madre en la nevera.
    init(_ request: PlanRequest, options: PlanOptions, start: Instant) throws {
        let recipe = request.recipe
        let ratio = options.fermentRatio
        guard request.pieces > 0, request.pieceWeight > 0, ratio.isFinite, ratio > 0,
              recipe.ferments.contains(where: { $0.kind == request.ferment })
        else { throw PlanFailure.invalidOptions }

        // piezas × peso = F × (1 + hidratación + sal + extras)
        let extras = recipe.extras.reduce(0) { $0 + $1.ratio }
        let flour = Double(request.pieces) * request.pieceWeight / (1 + recipe.hydration + recipe.saltRatio + extras)

        var parts: [Composition] = []
        var head: [Ingredient] = []
        var freshYeast = 0.0
        switch request.ferment {
        case .wheatStarter, .ryeStarter:
            guard let jar = request.starters.first(where: { $0.kind == request.ferment }),
                  let inoculum = options.lastRefreshInoculum, inoculum.isFinite, inoculum > 0
            else { throw PlanFailure.invalidOptions }
            let days = jar.lastRefreshed.days(until: start.localDate)
            // Sin refresco de arranque (3 días o menos en la nevera), `firstRefreshInoculum` no cuenta.
            if StarterRefreshes.needsWakeUp(daysInFridge: days), let first = options.firstRefreshInoculum,
               StarterRefreshes.wakeUp(inoculum: first) == nil {
                throw PlanFailure.invalidOptions
            }
            let levain = ratio * flour
            guard let refreshes = StarterRefreshes.plan(
                jar: jar, daysInFridge: days, levain: levain, lastInoculum: inoculum,
                firstInoculum: options.firstRefreshInoculum),
                let last = refreshes.last
            else { throw PlanFailure.notEnoughStarter }
            parts.append(last.result.portion(levain))
            head.append(Ingredient(name: "Masa madre", grams: levain))
            preparation = .starter(jar: jar, refreshes: refreshes)
        case .yeastPreferment:
            let part = Composition(flour: Self.prefermentFlour * flour, water: Self.prefermentWater * flour)
            let yeast = Self.prefermentYeast * flour
            parts.append(part)
            head.append(Ingredient(name: "Fermento", grams: part.weight + yeast))
            preparation = .preferment(flour: part.flour, water: part.water, yeast: yeast)
        case .freshYeast:
            freshYeast = ratio * flour
            preparation = .yeast
        case .dryYeast:
            head.append(Ingredient(name: "Levadura seca", grams: ratio * flour))
            preparation = .yeast
        }

        if let scald = recipe.scald {
            let scaldFlour = scald.flourShare * flour
            let part = Composition(flour: scaldFlour, water: scaldFlour * scald.hydration)
            parts.append(part)
            head.append(Ingredient(name: "Escaldado", grams: part.weight))
        }
        if options.yeastBoost { freshYeast += Self.boostYeast * flour }
        if freshYeast > 0 { head.append(Ingredient(name: "Levadura fresca", grams: freshYeast)) }

        // Las partes no pueden traer más harina ni más agua que la masa entera.
        let partsFlour = parts.reduce(0) { $0 + $1.flour }
        let partsWater = parts.reduce(0) { $0 + $1.water }
        guard partsFlour <= flour, partsWater <= flour * recipe.hydration else { throw PlanFailure.negativeGrams }

        let dough = FinalDough.solve(totalFlour: flour, hydration: recipe.hydration, saltRatio: recipe.saltRatio, parts: parts)
        totalFlour = flour
        self.dough = dough
        mixIngredients = head + [
            Ingredient(name: "Harina", grams: dough.addedFlour),
            Ingredient(name: "Agua", grams: dough.addedWater),
            Ingredient(name: "Sal", grams: dough.salt),
        ] + recipe.extras.map { Ingredient(name: $0.name, grams: $0.ratio * flour) }
    }
}
