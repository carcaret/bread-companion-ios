import Domain

/// El texto que copia «Copiar plan para Claude»: la receta, las cantidades, lo hecho con su hora
/// real, lo que toca ahora, lo pendiente y lo que se respondió en los controles, para pegarlo en
/// una conversación.
public enum ClaudeText {
    /// Una masa madre cuyo factor se aparta menos de esto de 1 no va ni más lenta ni más rápida.
    public static let factorTolerance = 0.05

    public static func plan(_ bake: Bake, now: Instant) -> String {
        let request = bake.request
        var lines: [String] = []
        lines.append(header(request))
        lines.append("\(objective(request)) \(home(request.home))")
        lines.append(formula(request))
        if let starter = starterLines(request) {
            lines.append("")
            lines.append(contentsOf: starter)
        }

        let steps = bake.plan.steps
        let done = steps.filter { bake.done[$0.id] != nil && $0.kind != .control }
        if !done.isEmpty {
            lines.append("")
            lines.append("Hecho:")
            lines.append(contentsOf: done.map { stepLine($0, in: bake.plan, at: bake.done[$0.id] ?? $0.start) })
        }

        let open = steps.filter { bake.done[$0.id] == nil && !isPassedWait($0, now: now) }
        lines.append("")
        if let current = open.first {
            lines.append("Ahora (\(day(now)) \(TimeText.hourMinute(now))):")
            lines.append(stepLine(current, in: bake.plan, at: current.start))
            let pending = open.dropFirst()
            if !pending.isEmpty {
                lines.append("")
                lines.append("Pendiente:")
                lines.append(contentsOf: pending.map { stepLine($0, in: bake.plan, at: $0.start) })
            }
        } else {
            lines.append("Ahora: no queda nada por hacer.")
        }

        if !bake.controls.isEmpty {
            lines.append("")
            lines.append("Controles:")
            lines.append(contentsOf: bake.controls.map { controlLine($0, in: bake.plan) })
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Cabecera y fórmula

    /// «Pan de trigo con masa madre de trigo · 2 × 960 g · olla».
    private static func header(_ request: PlanRequest) -> String {
        let vessel: String
        switch request.recipe.vessel {
        case .pot: vessel = "olla"
        case .mold(let cm): vessel = "molde de \(cm) cm"
        }
        return "\(request.recipe.name) \(fermentName(request.ferment)) · \(request.pieces) × \(grams(request.pieceWeight)) · \(vessel)"
    }

    private static func fermentName(_ kind: FermentKind) -> String {
        switch kind {
        case .freshYeast: "con levadura fresca"
        case .dryYeast: "con levadura seca"
        case .yeastPreferment: "con fermento de víspera"
        case .wheatStarter: "con masa madre de trigo"
        case .ryeStarter: "con masa madre de centeno"
        }
    }

    /// «Objetivo: listo sáb 3 oct 14:00.» o «Objetivo: empezar vie 2 oct 12:00.».
    private static func objective(_ request: PlanRequest) -> String {
        switch request.anchor {
        case .readyBy(let instant): "Objetivo: listo \(dayAndDate(instant))."
        case .startAt(let instant): "Objetivo: empezar \(dayAndDate(instant))."
        }
    }

    private static func home(_ home: Home) -> String {
        "Casa \(celsius(home.day)) de día, \(celsius(home.night)) de noche, \(celsius(home.ovenLight)) en el horno con la luz."
    }

    /// La fórmula de la masa entera: harina, agua y sal (y los extras) en gramos y en porcentaje de la harina.
    private static func formula(_ request: PlanRequest) -> String {
        let recipe = request.recipe
        let extras = recipe.extras.reduce(0) { $0 + $1.ratio }
        let flour = Double(request.pieces) * request.pieceWeight / (1 + recipe.hydration + recipe.saltRatio + extras)
        var parts = [
            "harina \(grams(flour)) (100 %)",
            "agua \(grams(flour * recipe.hydration)) (\(percent(recipe.hydration)))",
            "sal \(grams(flour * recipe.saltRatio)) (\(percent(recipe.saltRatio)))",
        ]
        for extra in recipe.extras { parts.append("\(extra.name.lowercased()) \(grams(flour * extra.ratio)) (\(percent(extra.ratio)))") }
        return "Fórmula: " + parts.joined(separator: ", ") + "."
    }

    /// La masa madre del plan: gramos, último refresco y, si no va a la velocidad de la referencia, cuánto más o menos.
    private static func starterLines(_ request: PlanRequest) -> [String]? {
        guard let jar = request.jar else { return nil }
        let kind = jar.kind == .ryeStarter ? "centeno" : "trigo"
        var lines = ["Masa madre de \(kind): \(grams(jar.grams)), último refresco el \(TimeText.day(jar.lastRefreshed))."]
        // El factor multiplica las horas: 1,25 es un 25 % más lenta; 0,8, un 20 % más rápida.
        let difference = abs(jar.factor - 1)
        if difference > factorTolerance {
            let percentage = Int((difference * 100).rounded())
            lines.append("La app la considera un \(percentage) % más \(jar.factor > 1 ? "lenta" : "rápida") que la referencia.")
        }
        return lines
    }

    // MARK: - Pasos y controles

    /// «- vie 11:45 Refrescar la masa madre: 5 g de masa madre · 60 g de harina · Agua a 27 °C».
    private static func stepLine(_ step: PlannedStep, in plan: Plan, at time: Instant) -> String {
        var line = "- \(day(time)) \(TimeText.hourMinute(time)) \(StepText.title(step, in: plan))"
        let details = StepText.lines(step)
        if !details.isEmpty { line += ": " + details.joined(separator: " · ") }
        return line
    }

    /// «22:55 · ¿Está lista la masa madre? · Todavía no».
    private static func controlLine(_ record: ControlRecord, in plan: Plan) -> String {
        let title = plan.steps.first { $0.id == record.stepID }.map { StepText.title($0, in: plan) } ?? "Comprobar"
        return "\(TimeText.hourMinute(record.at)) · \(title) · \(ControlText.answerLabel(record.answer))"
    }

    /// Una espera que ya terminó y nadie marca: no es ni lo de ahora ni lo pendiente.
    private static func isPassedWait(_ step: PlannedStep, now: Instant) -> Bool {
        step.kind == .wait && step.start.adding(minutes: step.minutes) <= now
    }

    // MARK: - Números

    private static func day(_ instant: Instant) -> String { TimeText.weekdayShort(instant.localDate) }

    /// «sáb 3 oct 14:00».
    private static func dayAndDate(_ instant: Instant) -> String {
        "\(day(instant)) \(TimeText.day(instant.localDate)) \(TimeText.hourMinute(instant))"
    }

    /// «1.150 g», con el punto de los miles.
    private static func grams(_ value: Double) -> String {
        let rounded = Int(value.rounded())
        let digits = String(abs(rounded))
        var grouped = ""
        for (index, digit) in digits.reversed().enumerated() {
            if index > 0, index % 3 == 0 { grouped.append(".") }
            grouped.append(digit)
        }
        return (rounded < 0 ? "-" : "") + String(grouped.reversed()) + " g"
    }

    /// «65 %» o «4,7 %».
    private static func percent(_ ratio: Double) -> String {
        let tenths = Int((ratio * 1000).rounded())
        return tenths % 10 == 0 ? "\(tenths / 10) %" : "\(tenths / 10),\(tenths % 10) %"
    }

    private static func celsius(_ value: Double) -> String { "\(Int(value.rounded())) °C" }
}
