import Domain

/// Los textos de un paso del plan: título, líneas de detalle, su porqué y la entrada de la guía.
public enum StepText {
    /// El título del paso. El plan hace falta para saber cuántos panes hay (un paso «Meter al horno»
    /// lleva el número solo si hay más de uno) y qué paso controla un control.
    public static func title(_ step: PlannedStep, in plan: Plan) -> String {
        switch step.action {
        case .refresh(let number):
            guard let ordinal = refreshOrdinal(number, in: plan) else { return "Refrescar la masa madre" }
            return "\(ordinal) refresco"
        case .scald: return "Escaldar el centeno"
        case .preferment: return "Preparar el fermento"
        case .mix: return "Amasar"
        case .rest: return "Reposo"
        case .bulk: return "Primera fermentación"
        case .fold(let number): return "Pliegue \(number)"
        case .shape: return "Formar"
        case .proof: return "Fermentación final"
        case .moldProof: return "Fermentación en el molde"
        case .preheat: return "Saca la masa a la encimera y enciende el horno"
        case .bake(let piece):
            if step.kind == .oven { return "En el horno" }
            return pieceCount(plan) > 1 ? "Meter al horno el pan \(piece)" : "Meter al horno"
        case .cool: return "Enfriar"
        case .control(let id):
            guard let controlled = plan.steps.first(where: { $0.id == id }) else { return "Comprobar" }
            if case .refresh(let number) = controlled.action, let ordinal = refreshOrdinal(number, in: plan) {
                return "¿Está listo el \(ordinal.lowercased()) refresco?"
            }
            return ControlText.title(controlling: controlled)
        }
    }

    /// Las líneas de detalle, en este orden: ingredientes («300 g de masa madre»), agua («Agua a
    /// 30 °C»), sitio, cómo se mete al horno según el recipiente, horno (una línea por fase: «20 min
    /// a 250 °C con tapa»; en un plan de antes del recipiente, «250 °C → 230 °C») y duración de la espera.
    /// `outOfOvenAt`: si la masa salió del horno con luz a mitad de la espera, cuándo;
    /// `ovenLightCelsius`: a cuántos grados estuvo de media en él, si se midió; `ovenLightNow`: lo que
    /// marca ahora el termómetro, si sigue dentro (los dos, tras el sitio).
    public static func lines(_ step: PlannedStep, outOfOvenAt: Instant? = nil, ovenLightCelsius: Double? = nil,
                             ovenLightNow: Double? = nil) -> [String] {
        var lines: [String] = []
        for ingredient in step.ingredients {
            let grams = Int(ingredient.grams.rounded())
            if grams > 0 { lines.append("\(grams) g de \(lowercasedFirst(IngredientText.name(ingredient.kind)))") }
        }
        if let water = step.waterCelsius { lines.append("Agua a \(Int(water.rounded())) °C") }
        if let place = placeLine(step, outOfOvenAt: outOfOvenAt) { lines.append(place) }
        if let ovenLightCelsius { lines.append(ovenLightMean(ovenLightCelsius)) }
        if let ovenLightNow { lines.append(self.ovenLightNow(ovenLightNow)) }
        if let load = loadLine(step) { lines.append(load) }
        if step.action == .preheat {
            if let celsius = step.ovenCelsius.first { lines.append("Enciende el horno a \(celsius) °C") }
            lines.append("Se hornea dentro de \(TimeText.duration(minutes: PlannedStep.preheatMinutes))")
            return lines
        }
        if let stages = step.ovenStages, !stages.isEmpty {
            lines.append(contentsOf: stages.map { stageLine($0, totalMinutes: step.minutes) })
        } else if !step.ovenCelsius.isEmpty {
            lines.append(step.ovenCelsius.map { "\($0) °C" }.joined(separator: " → "))
        }
        if let wait = step.idealMinutes ?? (step.kind == .wait ? step.minutes : nil) {
            lines.append("Espera: \(TimeText.duration(minutes: wait))")
        }
        return lines
    }

    /// La media que marcó el termómetro en el horno con la luz: «Media en el horno: 26,4 °C».
    private static func ovenLightMean(_ celsius: Double) -> String {
        "Media en el horno: \(TemperatureText.measured(celsius))"
    }

    /// Lo que marca ahora el termómetro, con algo dentro: «Ahora en el horno: 26,8 °C».
    private static func ovenLightNow(_ celsius: Double) -> String {
        "Ahora en el horno: \(TemperatureText.measured(celsius))"
    }

    /// El porqué del paso, en una o dos frases. Si la espera es en la nevera o en el horno con la
    /// luz, el porqué es el del sitio.
    public static func why(_ step: PlannedStep) -> String? {
        if isFermentation(step.action), let place = step.place {
            switch place {
            case .fridge:
                return "En frío la masa casi no fermenta y luego guarda mejor la forma."
            case .ovenLight:
                return "El horno apagado con la luz encendida da un calor suave y constante que acelera la fermentación."
            case .ambient: break
            }
        }
        switch step.action {
        case .refresh: return "La masa madre necesita comer y templarse para estar en su punto al amasar."
        case .scald: return "El agua muy caliente cuece parte del centeno y deja la miga más tierna y jugosa."
        case .preferment: return "Fermentar una parte de la masa de víspera da sabor y adelanta trabajo."
        case .mix: return "Al amasar se juntan los ingredientes y la masa empieza a coger estructura."
        case .rest: return "Con el reposo la harina se hidrata sola y la masa se relaja."
        case .bulk: return "En la primera fermentación la masa gana volumen, aroma y fuerza."
        case .fold: return "Los pliegues dan fuerza a la masa sin amasar más."
        case .shape: return "Formar tensa la superficie para que el pan suba hacia arriba y no se ensanche."
        case .proof: return "La fermentación final deja la pieza a punto para crecer bien en el horno."
        case .moldProof: return "En el molde la masa sube hasta el borde sin perder la forma."
        case .preheat: return "El horno tiene que estar vacío para calentarse: mientras, la masa termina de fermentar fuera."
        case .bake:
            if step.kind == .oven { return "El calor fija la miga y dora la corteza." }
            switch step.vessel {
            case .loose: return "El vapor de los primeros minutos deja la corteza blanda y la pieza crece antes de que se cierre."
            case .pot: return "La olla tapada guarda el vapor de la propia masa: la pieza crece de golpe sin que la corteza se cierre."
            case .mold, nil: return "Con el horno bien caliente la pieza crece de golpe los primeros minutos."
            }
        case .cool: return "Enfriada, la miga termina de asentarse; si se corta caliente queda gomosa."
        case .control: return "Mirar la masa dice más que el reloj: con lo que veas, el plan se ajusta."
        }
    }

    /// El porqué del paso (`why(_:)`) y, en una espera de fermentación, de qué salen sus horas
    /// (`breakdownLines`); en el primer refresco, además, cuántos días lleva la masa madre en la
    /// nevera y cuántos refrescos hacen falta. Lo que enseña «¿Por qué?».
    public static func why(_ step: PlannedStep, in plan: Plan) -> String? {
        let lines = fridgeDaysLine(step, in: plan).map { [$0] } ?? []
        let breakdown = breakdownLines(step)
        guard let reason = why(step) else { return nil }
        let details = (lines + breakdown).map { "· \($0)" }
        return details.isEmpty ? reason : reason + "\n\n" + details.joined(separator: "\n")
    }

    /// De qué salen las horas de una espera de fermentación, una línea por cosa y solo las que
    /// cuentan, sumando lo que dura (redondeos aparte):
    /// «Refresco 1:10:6 firme a 21 °C: 12 h», «Salir de la nevera tras 35 días: +4 h», «Lo aprendido
    /// de tu masa madre (×1,2): +2 h», «Levadura de apoyo: −1 h», «Más fría (19 °C de media): +2 h».
    /// Vacío si no hay desglose (la nevera, lo que falta tras un «Todavía no»).
    public static func breakdownLines(_ step: PlannedStep) -> [String] {
        guard let breakdown = step.breakdown else { return [] }
        var lines = ["\(referenceLabel(step)) a 21 °C: \(TimeText.duration(minutes: breakdown.referenceMinutes))"]
        if let days = breakdown.coldStartDays, breakdown.coldStartMinutes != 0 {
            lines.append("Salir de la nevera tras \(daysText(days)): \(signedDuration(breakdown.coldStartMinutes))")
        }
        if breakdown.learnedMinutes != 0 {
            let whose = step.process.map(learnedOwner) ?? "tu masa madre"
            lines.append("Lo aprendido de \(whose) (×\(decimal(breakdown.factor))): \(signedDuration(breakdown.learnedMinutes))")
        }
        if breakdown.boostMinutes != 0 {
            lines.append("Levadura de apoyo: \(signedDuration(breakdown.boostMinutes))")
        }
        if breakdown.temperatureMinutes != 0 {
            let mean = Int(breakdown.meanCelsius.rounded())
            let label = breakdown.meanCelsius < 21 ? "Más fría" : "Más templada"
            lines.append("\(label) (\(mean) °C de media): \(signedDuration(breakdown.temperatureMinutes))")
        }
        return lines
    }

    /// En el primer refresco: «35 días en la nevera: tres refrescos»; `nil` en los demás pasos.
    public static func fridgeDaysLine(_ step: PlannedStep, in plan: Plan) -> String? {
        guard step.id == .refresh(1), let days = step.breakdown?.coldStartDays else { return nil }
        let refreshes = plan.steps.filter { $0.kind == .hands && $0.id.refreshNumber != nil }.count
        let counts = ["un refresco", "dos refrescos", "tres refrescos", "cuatro refrescos", "cinco refrescos"]
        let count = counts.indices.contains(refreshes - 1) ? counts[refreshes - 1] : "\(refreshes) refrescos"
        return "\(daysText(days).prefix(1).uppercased() + daysText(days).dropFirst()) en la nevera: \(count)"
    }

    /// El id de la entrada de la guía que explica el paso, si hay una.
    public static func guideEntry(_ step: PlannedStep) -> String? {
        switch step.action {
        case .refresh: return "masa-madre"
        case .scald: return "escaldado"
        case .preferment: return "fermento-de-vispera"
        case .bulk, .proof, .moldProof: return "temperatura-tiempo-fermento"
        case .fold: return "pliegues"
        case .bake, .preheat: return "horno"
        case .cool: return "conservacion"
        case .mix, .rest, .shape, .control: return nil
        }
    }

    // MARK: - Privado

    /// Lo que se fermenta, para la línea de 21 °C: «Refresco 1:10:6 firme», «Primera fermentación».
    private static func referenceLabel(_ step: PlannedStep) -> String {
        switch step.action {
        case .refresh:
            let source = step.ingredients.first?.grams ?? 0
            let flour = step.ingredients.first { $0.kind == .flour }?.grams ?? 0
            let water = step.ingredients.first { $0.kind == .water }?.grams ?? 0
            guard source > 0, flour > 0 else { return "Refresco" }
            let ratio = "1:\(proportion(flour / source)):\(proportion(water / source))"
            return water / flour < 0.8 ? "Refresco \(ratio) firme" : "Refresco \(ratio)"
        case .preferment: return "El fermento"
        case .bulk: return "Primera fermentación"
        case .proof: return "Fermentación final"
        case .moldProof: return "Fermentación en el molde"
        default: return "Espera"
        }
    }

    /// De quién es lo aprendido: la masa madre o la levadura.
    private static func learnedOwner(_ process: FermentationProcess) -> String {
        switch process {
        case .refresh(let kind), .bulk(let kind), .finalProof(let kind), .moldProof(let kind):
            kind.isStarter ? "tu masa madre" : "tu levadura"
        case .yeastPreferment: "tu levadura"
        }
    }

    /// «+4 h», «−1 h 15 min».
    private static func signedDuration(_ minutes: Int) -> String {
        (minutes < 0 ? "−" : "+") + TimeText.duration(minutes: abs(minutes))
    }

    /// «1 día», «35 días».
    private static func daysText(_ days: Int) -> String { days == 1 ? "1 día" : "\(days) días" }

    /// Una parte de la proporción de un refresco: entera si lo es casi, si no con un decimal («2,5»).
    private static func proportion(_ value: Double) -> String {
        let tenths = Int((value * 10).rounded())
        return tenths % 10 == 0 ? "\(tenths / 10)" : "\(tenths / 10),\(tenths % 10)"
    }

    /// «1,2»: una cifra decimal con coma.
    private static func decimal(_ value: Double) -> String { proportion(value) }

    /// «Primer», «Segundo»… del refresco `number` si el plan tiene más de uno (o `number` > 1);
    /// `nil` con un solo refresco, que es «Refrescar la masa madre».
    private static func refreshOrdinal(_ number: Int, in plan: Plan) -> String? {
        let refreshes = plan.steps.filter { if case .refresh = $0.action { true } else { false } }.count
        guard Swift.max(refreshes, number) > 1 else { return nil }
        let ordinals = ["Primer", "Segundo", "Tercer", "Cuarto", "Quinto"]
        return ordinals.indices.contains(number - 1) ? ordinals[number - 1] : "\(number).º"
    }

    /// Las piezas del plan: los pasos de horno (uno por pieza).
    private static func pieceCount(_ plan: Plan) -> Int {
        plan.steps.filter { $0.kind == .oven }.count
    }

    private static func isFermentation(_ action: StepAction) -> Bool {
        switch action {
        case .refresh, .preferment, .bulk, .proof, .moldProof: true
        default: false
        }
    }

    private static func placeLine(_ step: PlannedStep, outOfOvenAt: Instant?) -> String? {
        guard let place = step.place else { return nil }
        if case .bake = step.action { return place == .fridge ? "Sale de la nevera" : nil }
        switch place {
        case .ambient: return "A temperatura ambiente"
        case .ovenLight:
            guard let outOfOvenAt else { return PlaceText.ovenLight }
            return "\(PlaceText.ovenLight) hasta las \(TimeText.hourMinute(outOfOvenAt))"
        case .fridge: return "En la nevera"
        }
    }

    /// Cómo se mete la pieza al horno según el recipiente (en el paso con manos).
    private static func loadLine(_ step: PlannedStep) -> String? {
        guard case .bake = step.action, step.kind == .hands else { return nil }
        switch step.vessel {
        case .loose: return "Echa agua en la bandeja caliente para el vapor"
        case .pot: return "En la olla caliente, con la tapa"
        case .mold, nil: return nil
        }
    }

    /// «10 min a 250 °C con tapa»; la fase sin minutos dura hasta el final: «Sin tapa a 200 °C
    /// hasta los 40 min».
    private static func stageLine(_ stage: OvenStage, totalMinutes: Int) -> String {
        let celsius = stage.celsius.lowerBound == stage.celsius.upperBound
            ? "\(stage.celsius.lowerBound) °C" : "\(stage.celsius.lowerBound)–\(stage.celsius.upperBound) °C"
        let cover: String? = switch stage.cover {
        case .lid: "con tapa"
        case .noLid: "sin tapa"
        case .steam: "con vapor"
        case .noSteam: "sin vapor"
        case nil: nil
        }
        if let minutes = stage.minutes {
            return "\(minutes) min a \(celsius)" + (cover.map { " \($0)" } ?? "")
        }
        let start = cover.map { $0.prefix(1).uppercased() + $0.dropFirst() + " a" } ?? "A"
        return "\(start) \(celsius) hasta los \(totalMinutes) min"
    }

    private static func lowercasedFirst(_ text: String) -> String {
        text.prefix(1).lowercased() + text.dropFirst()
    }
}
