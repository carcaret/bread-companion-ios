/// Construye un plan con unas opciones: simula hacia delante desde `start` y devuelve los pasos
/// con hora, cantidades y temperaturas. Determinista: las mismas entradas dan el mismo plan.
public enum PlanBuilder {
    /// `nil` si es imposible: gramos negativos, una fermentación que pasa de 48 h (o con entrada
    /// inválida), masa madre insuficiente, o unas opciones que la receta no admite.
    public static func build(_ request: PlanRequest, options: PlanOptions, start: Instant, resume: ResumePoint?) -> Plan? {
        guard let builder = try? Builder(request, options: options, start: start, resume: resume) else { return nil }
        return try? builder.run()
    }
}

/// Recorre las plantillas de la receta y coloca cada paso en el reloj.
private final class Builder {
    /// Manos al hacer un pliegue y al meter una pieza en el horno.
    static let foldMinutes = 5
    static let loadOvenMinutes = 5
    /// El bloque sigue al menos esto tras el último pliegue.
    static let restAfterLastFold = 30
    /// Para recalentar la olla o el horno entre tandas.
    static let reheatMinutes = 10
    /// Objetivo del agua de los refrescos si la receta no lo dice.
    static let defaultRefreshCelsius = 26.5
    /// Con levadura de apoyo, el bloque y la fermentación final duran esto.
    static let boostScale = 0.75

    let request: PlanRequest
    let options: PlanOptions
    let resume: ResumePoint?
    let recipe: Recipe
    let formula: DoughFormula
    var timeline: Timeline
    /// La mezcla no puede empezar antes (escaldado).
    var mixNotBefore: Instant?
    var doughCelsius: Double?
    var scalded = false

    init(_ request: PlanRequest, options: PlanOptions, start: Instant, resume: ResumePoint?) throws {
        self.request = request
        self.options = options
        self.resume = resume
        recipe = request.recipe
        formula = try DoughFormula(request, options: options, start: start)
        timeline = Timeline(request: request, start: start, resume: resume)
    }

    func run() throws -> Plan {
        for template in recipe.steps {
            switch template {
            case .scald: try scald()
            case .mix(let minutes):
                try prepareFerment()
                try mix(minutes: minutes)
            case .rest(let minutes):
                try timeline.wait("rest", action: .rest, place: .ambient, fermentation: nil, minutes: minutes)
            case .bulk(let folds, let every): try bulk(folds: folds, every: every)
            case .shape(let minutes):
                try timeline.hands("shape", attended: minutes) { start in
                    PlannedStep(id: "shape", action: .shape, kind: .hands, start: start, minutes: minutes)
                }
            case .proof: try proof(id: "proof", action: .proof)
            case .moldProof: try proof(id: "moldProof", action: .moldProof)
            case .bake(let minutes, let ovenCelsius): try bake(minutes: minutes, ovenCelsius: ovenCelsius)
            case .cool(let minutes):
                try timeline.wait("cool", action: .cool, place: .ambient, fermentation: nil, minutes: minutes)
            }
        }
        guard let doughCelsius, scalded == (recipe.scald != nil) else { throw Impossible() }
        return Plan(options: options, steps: timeline.steps, doughCelsius: doughCelsius)
    }

    // MARK: - Pasos

    private func scald() throws {
        guard let scald = recipe.scald else { throw Impossible() }
        let flour = scald.flourShare * formula.totalFlour
        let minutes = PlannedStep.mixingMinutes
        let step = try timeline.hands("scald", attended: minutes) { start in
            PlannedStep(id: "scald", action: .scald, kind: .hands, start: start, minutes: minutes,
                        ingredients: [Ingredient(name: "Harina", grams: flour), Ingredient(name: "Agua", grams: flour * scald.hydration)],
                        waterCelsius: scald.waterCelsius)
        }
        mixNotBefore = step.start.adding(minutes: step.minutes + scald.minLeadMinutes)
        scalded = true
    }

    private func prepareFerment() throws {
        switch formula.preparation {
        case .starter(let jar, let refreshes):
            let process = FermentationProcess.refresh(jar.kind)
            let target = recipe.rules.refreshCelsius.map(center) ?? Self.defaultRefreshCelsius
            for (index, refresh) in refreshes.enumerated() {
                let number = index + 1
                let id = "refresh-\(number)"
                try timeline.mixAndWait(id) { start in
                    let ambient = request.home.celsius(at: start, place: .ambient)
                    let water = WaterTemperature.forDough(
                        target: target, flour: (refresh.flour, ambient),
                        parts: [(refresh.source, celsius: refresh.fromFridge ? request.home.fridge : ambient)],
                        water: refresh.water, friction: 0, maxWater: recipe.rules.maxWaterCelsius)
                    let step = PlannedStep(
                        id: id, action: .refresh(number), kind: .hands, start: start, minutes: 0, place: .ambient,
                        ingredients: [
                            Ingredient(name: refresh.sourceName, grams: refresh.grams),
                            Ingredient(name: "Harina", grams: refresh.flour),
                            Ingredient(name: "Agua", grams: refresh.water),
                        ],
                        waterCelsius: water.celsius)
                    let fermentation = Fermentation(
                        process: process, inoculum: refresh.inoculum, hydration: refresh.result.hydration, place: .ambient,
                        mixCelsius: water.reachedDough, factor: factor(process), coldStartDays: refresh.coldStartDays)
                    return (step, fermentation)
                }
                try controlIfDefined(after: "refresh", controlled: id)
            }
        case .preferment(let flour, let water, let yeast):
            let process = FermentationProcess.yeastPreferment
            try timeline.mixAndWait("preferment") { start in
                let ambient = request.home.celsius(at: start, place: .ambient)
                let temperature = WaterTemperature.forDough(
                    target: center(recipe.rules.doughCelsius), flour: (flour, ambient), parts: [], water: water,
                    friction: 0, maxWater: recipe.rules.maxWaterCelsius)
                let step = PlannedStep(
                    id: "preferment", action: .preferment, kind: .hands, start: start, minutes: 0, place: .ambient,
                    ingredients: [
                        Ingredient(name: "Harina", grams: flour),
                        Ingredient(name: "Agua", grams: water),
                        Ingredient(name: "Levadura fresca", grams: yeast),
                    ],
                    waterCelsius: temperature.celsius)
                let fermentation = Fermentation(
                    process: process, inoculum: DoughFormula.prefermentInoculum, hydration: water / flour, place: .ambient,
                    mixCelsius: temperature.reachedDough, factor: factor(process), coldStartDays: nil)
                return (step, fermentation)
            }
            try controlIfDefined(after: "preferment", controlled: "preferment")
        case .yeast:
            break
        }
    }

    private func mix(minutes: Int) throws {
        let ingredients = formula.mixIngredients
        let step = try timeline.hands("mix", attended: minutes, notBefore: mixNotBefore) { start in
            PlannedStep(id: "mix", action: .mix, kind: .hands, start: start, minutes: minutes,
                        ingredients: ingredients, waterCelsius: doughWater(at: start).celsius)
        }
        doughCelsius = doughWater(at: step.start).reachedDough
    }

    private func bulk(folds: Int, every: Int) throws {
        let process = FermentationProcess.bulk(request.ferment)
        let bulk = try timeline.wait("bulk", action: .bulk, place: options.bulkPlace, fermentation: try doughFermentation(process, place: options.bulkPlace))
        var previous = bulk.start
        for number in stride(from: 1, through: folds, by: 1) {
            let id = "fold-\(number)"
            let fold = try timeline.inside(id, minutes: Self.foldMinutes, notBefore: previous.adding(minutes: every)) { start in
                PlannedStep(id: id, action: .fold(number), kind: .hands, start: start, minutes: Self.foldMinutes)
            }
            previous = fold.start
            timeline.extendOpenWait(to: fold.start.adding(minutes: fold.minutes + Self.restAfterLastFold))
        }
        try controlIfDefined(after: "bulk", controlled: "bulk")
    }

    private func proof(id: String, action: StepAction) throws {
        let process: FermentationProcess = action == .moldProof ? .moldProof(request.ferment) : .finalProof(request.ferment)
        var fermentation = try doughFermentation(process, place: options.proofPlace)
        if options.proofPlace == .fridge {
            guard let hours = recipe.rules.fridgeProofHours else { throw Impossible() }
            let minutes = options.fridgeProofMinutes ?? Int((hours.lowerBound * 60).rounded(.up))
            guard (hours.lowerBound * 60...hours.upperBound * 60).contains(Double(minutes)) else { throw Impossible() }
            fermentation.fixedMinutes = minutes
        }
        try timeline.wait(id, action: action, place: options.proofPlace, fermentation: fermentation)
        try controlIfDefined(after: id, controlled: id)
    }

    /// Las piezas van al horno por tandas de tantas como ollas (o moldes); entre tandas se
    /// recalienta y las que esperan lo hacen en la nevera.
    private func bake(minutes: Int, ovenCelsius: [Int]) throws {
        let capacity: Int
        switch recipe.vessel {
        case .pot: capacity = request.equipment.pots
        case .mold: capacity = request.equipment.molds.count
        }
        guard capacity > 0, minutes > 0 else { throw Impossible() }

        var notBefore: Instant?
        var first = 1
        while first <= request.pieces {
            let batch = first...Swift.min(request.pieces, first + capacity - 1)
            // Hay que estar desde que se mete la primera pieza hasta que sale el pan.
            let attended = Self.loadOvenMinutes * batch.count + minutes
            for piece in batch {
                let id = "bake-\(piece)"
                let origin: Place = piece <= capacity ? options.proofPlace : .fridge
                try timeline.hands(
                    id, attended: piece == first ? attended : Self.loadOvenMinutes, inclusiveEnd: piece == first,
                    notBefore: piece == first ? notBefore : nil
                ) { start in
                    PlannedStep(id: id, action: .bake(piece: piece), kind: .hands, start: start, minutes: Self.loadOvenMinutes, place: origin)
                }
            }
            var ovenEnd = timeline.cursor
            for piece in batch {
                let id = "oven-\(piece)"
                let oven = try timeline.atCursor(id) { start in
                    PlannedStep(id: id, action: .bake(piece: piece), kind: .oven, start: start, minutes: minutes, ovenCelsius: ovenCelsius)
                }
                let end = oven.start.adding(minutes: oven.minutes)
                if end.secondsSinceEpoch > ovenEnd.secondsSinceEpoch { ovenEnd = end }
            }
            timeline.advance(to: ovenEnd)
            notBefore = ovenEnd.adding(minutes: Self.reheatMinutes)
            first = batch.upperBound + 1
        }
        try controlIfDefined(after: "bake", controlled: "oven-\(request.pieces)")
    }

    // MARK: - Ayudas

    private func controlIfDefined(after key: String, controlled id: String) throws {
        guard let point = recipe.controls.first(where: { $0.after == key }) else { return }
        try timeline.control(of: id, signals: point.signals)
    }

    /// Una fermentación de la masa final (bloque, fermentación final o en molde).
    private func doughFermentation(_ process: FermentationProcess, place: Place) throws -> Fermentation {
        guard let doughCelsius else { throw Impossible() }
        return Fermentation(
            process: process, inoculum: options.fermentRatio, hydration: recipe.hydration, place: place,
            mixCelsius: doughCelsius, factor: factor(process), coldStartDays: nil,
            scale: options.yeastBoost ? Self.boostScale : 1)
    }

    /// El agua de la masa final para mezclar a esa hora: harina y partes a temperatura ambiente.
    private func doughWater(at start: Instant) -> WaterTemperature.Result {
        let ambient = request.home.celsius(at: start, place: .ambient)
        let dough = formula.dough
        return WaterTemperature.forDough(
            target: center(recipe.rules.doughCelsius), flour: (dough.addedFlour, ambient),
            parts: dough.parts.map { ($0, celsius: ambient) }, water: dough.addedWater, friction: 1,
            maxWater: recipe.rules.maxWaterCelsius)
    }

    /// El aprendido de la masa madre o de la levadura, salvo que la reanudación lo sustituya.
    private func factor(_ process: FermentationProcess) -> Double {
        if let override = resume?.factorOverride[process] { return override }
        if case .starter(let jar, _) = formula.preparation { return jar.factor }
        return request.yeastFactor
    }

    private func center(_ range: ClosedRange<Double>) -> Double { (range.lowerBound + range.upperBound) / 2 }
}
