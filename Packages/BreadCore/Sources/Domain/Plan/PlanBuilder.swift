/// Construye un plan con unas opciones: simula hacia delante desde `start` y devuelve los pasos
/// con hora, cantidades y temperaturas. Determinista: las mismas entradas dan el mismo plan.
enum PlanBuilder {
    /// `nil` si es imposible: gramos negativos, una fermentación que pasa de 48 h (o con entrada
    /// inválida), masa madre insuficiente, o unas opciones que la receta no admite.
    static func build(_ request: PlanRequest, options: PlanOptions, start: Instant, resume: ResumePoint?) -> Plan? {
        try? attempt(request, options: options, start: start, resume: resume).get()
    }

    /// Como `build`, pero dice por qué no hay plan. `spans`: los tramos bloqueados ya calculados (el
    /// planificador los calcula una vez para todos los planes que prueba); tienen que cubrir desde
    /// el inicio (o la reanudación) hasta `Timeline.windowMinutes` después.
    static func attempt(_ request: PlanRequest, options: PlanOptions, start: Instant, resume: ResumePoint?,
                        spans: [Span]? = nil) -> Result<Plan, PlanFailure> {
        do {
            return .success(try Builder(request, options: options, start: start, resume: resume, spans: spans).run())
        } catch let failure as PlanFailure {
            return .failure(failure)
        } catch {
            return .failure(.invalidOptions)
        }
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
    /// Para precalentar el horno: con la fermentación final en el horno con la luz, la masa sale a la
    /// encimera este tiempo antes de hornear (el horno no puede tener nada dentro mientras se calienta).
    static let preheatMinutes = PlannedStep.preheatMinutes
    /// Manos al sacar la masa a la encimera y encender el horno.
    static let takeOutMinutes = 5
    /// La fermentación final en el horno con la luz tiene que pasar al menos esto dentro (antes de
    /// salir para precalentar); si no, no vale la pena y la opción no se admite.
    static let minimumOvenLightMinutes = 30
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
    /// Cuándo se mezcló la masa final y a qué temperatura quedó.
    var mixedAt: Instant?
    var doughCelsius: Double?
    /// El bloque, si lo hay: la fermentación final empieza a la temperatura con que acaba.
    var bulkFermentation: Fermentation?
    /// Dónde fermenta de verdad la masa final (`place(_:chosen:id:)`); las piezas salen de ahí.
    var proofPlace: Place?
    var scalded = false
    /// Cuándo está caliente el horno, si hubo que sacar la masa del horno con la luz para encenderlo.
    var ovenHotAt: Instant?
    /// El primer paso no hecho que calcula agua: el que recibe `ResumePoint.nextWaterTargetOffset`.
    let waterOffsetStepID: StepID?

    init(_ request: PlanRequest, options: PlanOptions, start: Instant, resume: ResumePoint?, spans: [Span]?) throws {
        let start = request.utcOffsets.localize(start)
        self.request = request
        self.options = options
        self.resume = resume
        recipe = request.recipe
        formula = try DoughFormula(request, options: options, start: start)
        timeline = Timeline(request: request, start: start, resume: resume, spans: spans)
        var waterSteps: [StepID]
        switch formula.preparation {
        case .starter(_, let refreshes): waterSteps = refreshes.indices.map { .refresh($0 + 1) }
        case .preferment: waterSteps = [.preferment]
        case .yeast: waterSteps = []
        }
        // Solo los refrescos del mismo día van al horno con la luz: el primero (de víspera) nunca.
        if options.refreshPlace != .ambient {
            guard options.refreshPlace == .ovenLight, case .starter(_, let refreshes) = formula.preparation, refreshes.count >= 2
            else { throw PlanFailure.invalidOptions }
        }
        waterSteps.append(.mix)
        let done = Set(resume?.done.map(\.id) ?? [])
        waterOffsetStepID = waterSteps.first { !done.contains($0) }
    }

    func run() throws -> Plan {
        for template in recipe.steps {
            switch template {
            case .scald: try scald()
            case .mix(let minutes):
                try prepareFermentInTime()
                try mix(minutes: minutes)
            case .rest(let minutes):
                try timeline.wait(.rest, action: .rest, place: .ambient, fermentation: nil, minutes: minutes)
            case .bulk(let folds, let every): try bulk(folds: folds, every: every)
            case .shape(let minutes):
                try timeline.hands(.shape, attended: minutes) { start in
                    PlannedStep(id: .shape, action: .shape, kind: .hands, start: start, minutes: minutes)
                }
            case .proof: try proof(id: .proof, action: .proof)
            case .moldProof: try proof(id: .moldProof, action: .moldProof)
            case .bake: try bake()
            case .cool(let minutes):
                try timeline.wait(.cool, action: .cool, place: .ambient, fermentation: nil, minutes: minutes)
            }
        }
        guard let doughCelsius, scalded == (recipe.scald != nil) else { throw PlanFailure.invalidOptions }
        return Plan(options: options, steps: timeline.finish(), doughCelsius: doughCelsius)
    }

    // MARK: - Pasos

    private func scald() throws {
        guard let scald = recipe.scald else { throw PlanFailure.invalidOptions }
        let flour = scald.flourShare * formula.totalFlour
        let minutes = PlannedStep.mixingMinutes
        let step = try timeline.hands(.scald, attended: minutes) { start in
            PlannedStep(id: .scald, action: .scald, kind: .hands, start: start, minutes: minutes,
                        ingredients: [Ingredient(.flour, grams: flour), Ingredient(.water, grams: flour * scald.hydration)],
                        waterCelsius: scald.waterCelsius)
        }
        mixNotBefore = step.start.adding(minutes: step.minutes + scald.minLeadMinutes)
        scalded = true
    }

    /// Los refrescos o el fermento de víspera. Con escaldado, la cadena de refrescos se retrasa
    /// para que el pico del último caiga lo más cerca posible de cuando ya se puede mezclar: se
    /// simula una vez, se desplaza el inicio lo que sobra y se repite una vez más por si la
    /// temperatura de la nueva hora cambia la duración.
    private func prepareFermentInTime() throws {
        guard let target = mixNotBefore, case .starter = formula.preparation else {
            try prepareFerment(into: &timeline, notBefore: nil)
            return
        }
        // Un primer refresco hecho no se mueve: no hay nada que retrasar.
        guard timeline.doneStep(.refresh(1)) == nil else {
            try prepareFerment(into: &timeline, notBefore: nil)
            return
        }
        // El desplazamiento se cuenta desde donde empieza de verdad el primer refresco en la prueba (tras
        // los huecos y, al reanudar, tras el salto a `at`), no desde el cursor de antes.
        var earliest: Instant?
        var notBefore: Instant?
        for _ in 0..<2 {
            var trial = timeline
            try prepareFerment(into: &trial, notBefore: notBefore)
            guard let peak = trial.openWaitEnd, let first = trial.steps.first(where: { $0.id == .refresh(1) }) else { break }
            let natural = earliest ?? first.start
            earliest = natural
            let shift = target - peak
            if shift == 0 { break }
            let candidate = first.start.adding(minutes: shift)
            notBefore = candidate.secondsSinceEpoch > natural.secondsSinceEpoch ? candidate : nil
            if notBefore == nil { break }
        }
        try prepareFerment(into: &timeline, notBefore: notBefore)
    }

    private func prepareFerment(into timeline: inout Timeline, notBefore: Instant?) throws {
        switch formula.preparation {
        case .starter(let jar, let refreshes):
            let process = FermentationProcess.refresh(jar.kind)
            let target = recipe.rules.refreshCelsius.map(center) ?? Self.defaultRefreshCelsius
            for (index, refresh) in refreshes.enumerated() {
                let number = index + 1
                let id = StepID.refresh(number)
                let place: Place = index == 0 ? .ambient
                    : self.place(.refresh, chosen: options.refreshPlace, id: id, done: timeline.doneStep(id))
                let target = target + waterOffset(id)
                try timeline.mixAndWait(id, notBefore: index == 0 ? notBefore : nil) { start in
                    let ambient = request.home.celsius(at: start, place: .ambient)
                    let water = WaterTemperature.forDough(
                        target: target, flour: (refresh.flour, ambient),
                        parts: [(refresh.source, celsius: refresh.fromFridge ? request.home.fridge : ambient)],
                        water: refresh.water, friction: 0, maxWater: recipe.rules.maxWaterCelsius)
                    let step = PlannedStep(
                        id: id, action: .refresh(number), kind: .hands, start: start, minutes: 0, place: place,
                        ingredients: [
                            Ingredient(refresh.origin, grams: refresh.grams),
                            Ingredient(.flour, grams: refresh.flour),
                            Ingredient(.water, grams: refresh.water),
                        ],
                        waterCelsius: water.celsius)
                    var fermentation = Fermentation(
                        process: process, inoculum: refresh.inoculum, hydration: refresh.result.hydration, place: place,
                        initialCelsius: water.reachedDough, initialAt: start, grams: refresh.result.weight, factor: factor(process),
                        coldStartDays: refresh.coldStartDays)
                    fermentation.placeFrom = resume?.placeFrom[id]
                    fermentation.ambientFrom = resume?.ovenLightOut[id]
                    return (step, fermentation)
                }
                try controlIfDefined(after: .refresh, controlled: id, into: &timeline)
            }
        case .preferment(let flour, let water, let yeast):
            let process = FermentationProcess.yeastPreferment
            try timeline.mixAndWait(.preferment) { start in
                let ambient = request.home.celsius(at: start, place: .ambient)
                let temperature = WaterTemperature.forDough(
                    target: center(recipe.rules.doughCelsius) + waterOffset(.preferment), flour: (flour, ambient), parts: [],
                    water: water, friction: 0, maxWater: recipe.rules.maxWaterCelsius)
                let step = PlannedStep(
                    id: .preferment, action: .preferment, kind: .hands, start: start, minutes: 0, place: .ambient,
                    ingredients: [
                        Ingredient(.flour, grams: flour),
                        Ingredient(.water, grams: water),
                        Ingredient(.freshYeast, grams: yeast),
                    ],
                    waterCelsius: temperature.celsius)
                let fermentation = Fermentation(
                    process: process, inoculum: DoughFormula.prefermentInoculum, hydration: water / flour, place: .ambient,
                    initialCelsius: temperature.reachedDough, initialAt: start, grams: flour + water + yeast, factor: factor(process),
                    coldStartDays: nil)
                return (step, fermentation)
            }
            try controlIfDefined(after: .preferment, controlled: .preferment, into: &timeline)
        case .yeast:
            break
        }
    }

    private func mix(minutes: Int) throws {
        let ingredients = formula.mixIngredients
        let step = try timeline.hands(.mix, attended: minutes, notBefore: mixNotBefore) { start in
            PlannedStep(id: .mix, action: .mix, kind: .hands, start: start, minutes: minutes,
                        ingredients: ingredients, waterCelsius: doughWater(at: start).celsius)
        }
        mixedAt = step.start
        doughCelsius = doughWater(at: step.start).reachedDough
    }

    private func bulk(folds: Int, every: Int) throws {
        let process = FermentationProcess.bulk(request.ferment)
        guard let doughCelsius, let mixedAt else { throw PlanFailure.invalidOptions }
        let place = place(.bulk, chosen: options.bulkPlace, id: .bulk, done: timeline.doneStep(.bulk))
        var fermentation = try doughFermentation(process, place: place, grams: Double(request.pieces) * request.pieceWeight,
                                                 from: (doughCelsius, mixedAt))
        fermentation.placeFrom = resume?.placeFrom[.bulk] ?? timeline.doneStep(.bulk)?.start ?? timeline.waitStart
        fermentation.ambientFrom = resume?.ovenLightOut[.bulk]
        bulkFermentation = fermentation
        let bulk = try timeline.wait(.bulk, action: .bulk, place: place, fermentation: fermentation)
        var previous = bulk.start
        for number in stride(from: 1, through: folds, by: 1) {
            let id = StepID.fold(number)
            let fold = try timeline.inside(id, minutes: Self.foldMinutes, notBefore: previous.adding(minutes: every)) { start in
                PlannedStep(id: id, action: .fold(number), kind: .hands, start: start, minutes: Self.foldMinutes)
            }
            previous = fold.start
            timeline.extendOpenWait(to: fold.start.adding(minutes: fold.minutes + Self.restAfterLastFold))
        }
        try controlIfDefined(after: .bulk, controlled: .bulk, into: &timeline)
    }

    /// La fermentación final (o en el molde). En el horno con la luz, la masa sale a la encimera
    /// `preheatMinutes` antes de hornear para encenderlo («preheat»): ese final fermenta a
    /// temperatura ambiente y el horno no se usa hasta que está caliente.
    private func proof(id: StepID, action: StepAction) throws {
        let process: FermentationProcess = action == .moldProof ? .moldProof(request.ferment) : .finalProof(request.ferment)
        let place = place(.proof, chosen: options.proofPlace, id: id, done: timeline.doneStep(id))
        proofPlace = place
        var fermentation = try doughFermentation(process, place: place, grams: request.pieceWeight, from: try proofStartsFrom())
        let begins = timeline.doneStep(id)?.start ?? timeline.waitStart
        fermentation.placeFrom = resume?.placeFrom[id] ?? begins
        let takenOut = resume?.ovenLightOut[id]
        fermentation.ambientFrom = takenOut
        // En el horno hasta que sale para precalentarlo, salvo que ya haya salido («Sin horno»).
        let preheats = place == .ovenLight && takenOut == nil
        if place == .fridge {
            guard let hours = recipe.rules.fridgeProofHours else { throw PlanFailure.invalidOptions }
            let minutes = options.fridgeProofMinutes ?? Int((hours.lowerBound * 60).rounded(.up))
            guard (hours.lowerBound * 60...hours.upperBound * 60).contains(Double(minutes)) else { throw PlanFailure.invalidOptions }
            // Si entró a la nevera a mitad («A la nevera»), lo de antes fuera va delante.
            let before = fermentation.placeFrom.map { Swift.max(0, $0 - begins) } ?? 0
            fermentation.fixedMinutes = before + minutes
        }
        if preheats { fermentation.ambientTailMinutes = Self.preheatMinutes }
        let proof = try timeline.wait(id, action: action, place: place, fermentation: fermentation)
        if preheats {
            guard let ideal = proof.idealMinutes, ideal - Self.preheatMinutes >= Self.minimumOvenLightMinutes else {
                throw PlanFailure.invalidOptions
            }
            let celsius = recipe.bake(in: request.vessel)?.ovenCelsius.first.map { [$0] } ?? []
            let takeOut = try timeline.beforeOpenWaitEnds(.preheat, lead: Self.preheatMinutes, minutes: Self.takeOutMinutes) { start in
                PlannedStep(id: .preheat, action: .preheat, kind: .hands, start: start, minutes: Self.takeOutMinutes, ovenCelsius: celsius)
            }
            ovenHotAt = takeOut.start.adding(minutes: Self.preheatMinutes)
        }
        try controlIfDefined(after: action == .moldProof ? .moldProof : .proof, controlled: id, into: &timeline)
    }

    /// El horneado del recipiente elegido. Las piezas van al horno por tandas de tantas como caben
    /// a la vez con ese recipiente (`Equipment.capacity`); entre tandas se recalienta y las que
    /// esperan lo hacen en la nevera.
    private func bake() throws {
        let vessel = request.vessel
        guard let program = recipe.bake(in: vessel) else { throw PlanFailure.invalidOptions }
        let minutes = program.minutes
        let capacity = request.equipment.capacity(for: vessel)
        guard capacity > 0, minutes > 0 else { throw PlanFailure.invalidOptions }

        var notBefore = ovenHotAt
        var first = 1
        while first <= request.pieces {
            let batch = first...Swift.min(request.pieces, first + capacity - 1)
            // Hay que estar desde que se mete la primera pieza hasta que sale el pan.
            let attended = Self.loadOvenMinutes * batch.count + minutes
            var loaded = timeline.cursor
            for piece in batch {
                let id = StepID.bake(piece: piece)
                // Las que esperan tanda, en la nevera; las de la primera, de donde fermentaron (de la
                // encimera si fue en el horno con la luz: salió para precalentarlo).
                let fermented = self.proofPlace ?? options.proofPlace
                let proofPlace: Place = fermented == .ovenLight ? .ambient : fermented
                let origin: Place = piece <= capacity ? proofPlace : .fridge
                let bake = try timeline.hands(
                    id, attended: piece == first ? attended : Self.loadOvenMinutes, inclusiveEnd: piece == first,
                    notBefore: piece == first ? notBefore : nil
                ) { start in
                    PlannedStep(id: id, action: .bake(piece: piece), kind: .hands, start: start, minutes: Self.loadOvenMinutes, place: origin,
                                vessel: vessel)
                }
                loaded = bake.start.adding(minutes: bake.minutes)
            }
            // Los hornos empiezan al acabar de meter la tanda, aunque al reanudar el reloj esté ya
            // a mitad de horno: lo siguiente espera a que salga el pan.
            var ovenEnd = loaded
            for piece in batch {
                let id = StepID.oven(piece: piece)
                let oven = try timeline.fixed(id, start: loaded) { start in
                    PlannedStep(id: id, action: .bake(piece: piece), kind: .oven, start: start, minutes: minutes,
                                ovenCelsius: program.ovenCelsius, vessel: vessel, ovenStages: program.stages)
                }
                let end = oven.start.adding(minutes: oven.minutes)
                if end.secondsSinceEpoch > ovenEnd.secondsSinceEpoch { ovenEnd = end }
            }
            timeline.advance(to: ovenEnd)
            notBefore = ovenEnd.adding(minutes: Self.reheatMinutes)
            first = batch.upperBound + 1
        }
        // El control del horno: el del recipiente («suena hueco») o, si no tiene, el de la receta.
        if let signals = program.signals, !signals.isEmpty {
            try timeline.control(of: .oven(piece: request.pieces), signals: signals)
        } else {
            try controlIfDefined(after: .bake, controlled: .oven(piece: request.pieces), into: &timeline)
        }
    }

    // MARK: - Ayudas

    private func controlIfDefined(after key: ControlPoint.After, controlled id: StepID, into timeline: inout Timeline) throws {
        guard let point = recipe.controls.first(where: { $0.after == key }) else { return }
        try timeline.control(of: id, signals: point.signals)
    }

    /// El sitio de una espera: el elegido en las opciones, salvo el horno con la luz en una espera
    /// quitada (`PlanRequest.ovenLightRefused`) que aún no ha empezado, que va a temperatura ambiente.
    /// Una ya empezada se queda donde estaba (si salió del horno, lo dice `ResumePoint.ovenLightOut`),
    /// salvo si cambió de sitio con la masa dentro (`ResumePoint.placeFrom`): entonces, el de las opciones.
    /// `done`: el paso hecho, si lo está (de la línea de tiempo que se está llenando).
    private func place(_ use: OvenLightUse, chosen: Place, id: StepID, done: PlannedStep?) -> Place {
        if resume?.placeFrom[id] != nil { return chosen }
        if let place = done?.place { return place }
        return chosen == .ovenLight && request.ovenLightRefused.contains(use) ? .ambient : chosen
    }

    /// Una fermentación de la masa final (bloque, fermentación final o en molde) de `grams` gramos, con
    /// la masa a `from.celsius` en `from.at`.
    private func doughFermentation(_ process: FermentationProcess, place: Place, grams: Double,
                                   from: (celsius: Double, at: Instant)) throws -> Fermentation {
        var fermentation = Fermentation(
            process: process, inoculum: options.fermentRatio, hydration: recipe.hydration, place: place,
            initialCelsius: from.celsius, initialAt: from.at, grams: grams, factor: factor(process), coldStartDays: nil)
        fermentation.scale = options.yeastBoost ? Self.boostScale : 1
        return fermentation
    }

    /// De dónde parte la masa de la fermentación final: de como acabó el bloque o, sin bloque (el
    /// centeno), de la mezcla.
    private func proofStartsFrom() throws -> (celsius: Double, at: Instant) {
        if let bulkFermentation, let bulk = timeline.steps.first(where: { $0.id == .bulk }) {
            let end = bulk.start.adding(minutes: bulk.minutes)
            return (bulkFermentation.celsius(at: end, home: request.home, offsets: request.utcOffsets), end)
        }
        guard let doughCelsius, let mixedAt else { throw PlanFailure.invalidOptions }
        return (doughCelsius, mixedAt)
    }

    /// El agua de la masa final para mezclar a esa hora: harina y partes a temperatura ambiente.
    private func doughWater(at start: Instant) -> WaterTemperature.Result {
        let ambient = request.home.celsius(at: start, place: .ambient)
        let dough = formula.dough
        return WaterTemperature.forDough(
            target: center(recipe.rules.doughCelsius) + waterOffset(.mix), flour: (dough.addedFlour, ambient),
            parts: dough.parts.map { ($0, celsius: ambient) }, water: dough.addedWater, friction: 1,
            maxWater: recipe.rules.maxWaterCelsius)
    }

    /// El aprendido de la masa madre o de la levadura, salvo que la reanudación lo sustituya.
    private func factor(_ process: FermentationProcess) -> Double {
        resume?.factorOverride[process] ?? request.baseFactor
    }

    /// Lo que se suma al objetivo de temperatura del paso `id` al calcular su agua.
    private func waterOffset(_ id: StepID) -> Double {
        id == waterOffsetStepID ? resume?.nextWaterTargetOffset ?? 0 : 0
    }

    private func center(_ range: ClosedRange<Double>) -> Double { (range.lowerBound + range.upperBound) / 2 }
}
