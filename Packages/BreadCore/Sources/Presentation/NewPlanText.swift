import Domain

/// Los textos de «Nuevo plan»: los tres pasos (el pan, el fermento y la cantidad, cuándo) y el plan.
public enum NewPlanText {
    // MARK: - Los pasos

    public static let breadSubtitle = "1 de 3 · ¿Qué pan?"
    public static let fermentSubtitle = "2 de 3 · Fermento y cantidad"
    public static let whenTitle = "¿Cuándo?"
    public static let whenSubtitle = "3 de 3 · Hora y temperatura"
    public static let planTitle = "Tu plan"
    public static let next = "Siguiente"
    public static let makePlan = "Hacer el plan"
    public static let cancel = "Cancelar"

    // MARK: - Fermento y cantidad

    public static let fermentSection = "Fermento"
    public static let amountSection = "Cantidad"
    public static let pieces = "Piezas"
    public static let pieceWeight = "Peso por pieza"
    public static let vesselSection = "Cómo lo horneas"

    /// «Suelto», «Molde» u «Olla».
    public static func vesselName(_ vessel: Vessel) -> String {
        switch vessel {
        case .loose: "Suelto"
        case .mold: "Molde"
        case .pot: "Olla"
        }
    }

    /// Cuántas piezas caben a la vez en el horno y cuánto puede pesar cada una: «2 a la vez · hasta
    /// 1 kg». Sin ninguno en los ajustes, dónde ponerlo.
    public static func vesselDetail(_ vessel: Vessel, capacity: Int) -> String {
        guard capacity > 0 else {
            if case .pot = vessel { return "Ninguna en Ajustes" }
            return "Ninguno en Ajustes"
        }
        return "\(capacity) a la vez · hasta \(weight(vessel.maxPieceWeight))"
    }

    /// «1 kg», «2 kg» o «700 g».
    private static func weight(_ grams: Double) -> String {
        let rounded = Int(grams.rounded())
        return rounded % 1000 == 0 ? "\(rounded / 1000) kg" : "\(rounded) g"
    }

    // MARK: - Cuándo

    public static let readyBy = "Listo a las"
    public static let startAt = "Empiezo a las"
    public static let readyAt = "Pan listo"
    public static let startsAt = "Empiezo"
    public static let earliestStart = "Puedo empezar desde"
    public static let homeSection = "Temperatura de casa"
    public static let day = "De día"
    public static let night = "De noche"
    /// El horno apagado con la luz encendida: la sección, si se usa y a cuánto está. En «Tu plan»,
    /// la sección de las esperas que van a él.
    public static let ovenLightSection = PlaceText.ovenLight
    public static let useOvenLight = "Usar"
    /// En «Tu plan», la sección de la fermentación final en la nevera.
    public static let fridgeSection = PlaceText.fridge
    public static let ovenLightTemperature = "Temperatura"
    public static let gapsSection = "No puedo actuar"
    public static let fromSettings = "De ajustes"
    public static let addGap = "Añadir un hueco solo para este plan"
    public static let extraGap = "Solo este plan"
    public static let gapStart = "Inicio"
    public static let gapEnd = "Fin"
    public static let removeGap = "Quitar"

    // MARK: - El plan

    public static let begin = "Empezar"
    /// Cuando no encaja: se empieza con el plan más cercano.
    public static let beginClosest = "Empezar con este plan"
    public static let timelineLabel = "Barra de tiempo del plan"
    public static let legendHands = "tú haces algo"
    public static let legendWait = "esperas"
    public static let legendFridge = "nevera"
    public static let legendOven = "horno"
    public static let legendBlocked = "no puedes"

    /// Un paso del plan, con su día y hora y, si dura, cuánto y dónde: «Sáb 08:50 · Primera
    /// fermentación · 3 h en el horno con luz».
    public struct PlanRow: Equatable, Sendable, Identifiable {
        public let id: StepID
        public let time: String
        public let title: String
        public let detail: String?

        public init(id: StepID, time: String, title: String, detail: String?) {
            self.id = id
            self.time = time
            self.title = title
            self.detail = detail
        }
    }

    /// «65 % de agua · suelto, molde u olla» o «… · molde de 20 cm»: los recipientes que admite.
    public static func recipeLine(_ recipe: Recipe) -> String {
        let water = Int((recipe.hydration * 100).rounded())
        var names = recipe.vessels.map { vessel -> String in
            if case .mold = vessel.vessel, recipe.vessels.count > 1 { return "molde" }
            return BakeText.vessel(vessel.vessel)
        }
        let last = names.popLast() ?? ""
        let list = names.isEmpty ? last : names.joined(separator: ", ") + (last.hasPrefix("o") ? " u " : " o ") + last
        return "\(water) % de agua · \(list)"
    }

    /// «Masa madre de trigo», «Fermento de víspera (levadura)», «Levadura fresca»…
    public static func fermentName(_ kind: FermentKind) -> String {
        switch kind {
        case .wheatStarter: "Masa madre de trigo"
        case .ryeStarter: "Masa madre de centeno"
        case .yeastPreferment: "Fermento de víspera (levadura)"
        case .freshYeast: "Levadura fresca"
        case .dryYeast: "Levadura seca"
        }
    }

    /// Lo que tienes de una masa madre («Tienes 15 g en la nevera», de la primera de ese tipo, o
    /// «No tienes»); de la levadura, nada.
    public static func fermentDetail(_ kind: FermentKind, starters: [StarterState]) -> String? {
        guard kind.isStarter else { return nil }
        guard let starter = starters.first(where: { $0.kind == kind }) else { return "No tienes" }
        return "Tienes \(grams(starter.grams)) en la nevera"
    }

    /// «1.960 g».
    public static func grams(_ value: Double) -> String {
        ClaudeText.grams(value)
    }

    /// «21 °C».
    public static func celsius(_ value: Double) -> String {
        "\(Int(value.rounded())) °C"
    }

    /// «Pan de trigo · 2 × 960 g · listo sáb 13:45».
    public static func subtitle(_ request: PlanRequest, plan: Plan) -> String {
        let ready = plan.ready
        return "\(request.recipe.name) · \(request.pieces) × \(grams(request.pieceWeight)) · listo "
            + "\(TimeText.weekdayShort(ready.localDate)) \(TimeText.hourMinute(ready))"
    }

    /// La lista del plan por orden de hora: lo que haces y lo que fermenta o espera, con cuánto dura y
    /// dónde. Los pliegues seguidos van en una fila («Sáb 08:30–09:30 · 3 pliegues») y los panes que
    /// entran juntos al horno, también («Meter al horno los 2 panes»). Los controles no: son el final
    /// de su fermentación.
    public static func planRows(_ plan: Plan) -> [PlanRow] {
        let steps = plan.steps.enumerated()
            .filter { $0.element.kind == .hands || $0.element.kind == .wait }
            .sorted { ($0.element.start, $0.offset) < ($1.element.start, $1.offset) }
            .map(\.element)
        let ovens = plan.steps.filter { $0.kind == .oven }
        func oven(_ step: PlannedStep) -> PlannedStep? {
            guard case .bake(let piece) = step.action else { return nil }
            return ovens.first { $0.id == .oven(piece: piece) }
        }
        var rows: [PlanRow] = []
        var index = 0
        while index < steps.count {
            let step = steps[index]
            var last = index
            switch step.action {
            case .fold:
                while last + 1 < steps.count, case .fold = steps[last + 1].action { last += 1 }
                let title = last > index ? "\(last - index + 1) pliegues" : StepText.title(step, in: plan)
                let time = last > index ? "\(dayAndTime(step.start))–\(TimeText.hourMinute(steps[last].start))" : dayAndTime(step.start)
                rows.append(PlanRow(id: step.id, time: time, title: title, detail: nil))
            case .bake(let piece) where step.kind == .hands:
                let inOven = oven(step)
                var pieces = [piece]
                while last + 1 < steps.count, case .bake(let next) = steps[last + 1].action, steps[last + 1].kind == .hands,
                      oven(steps[last + 1])?.start == inOven?.start {
                    pieces.append(next)
                    last += 1
                }
                rows.append(PlanRow(id: step.id, time: dayAndTime(step.start), title: bakeTitle(pieces, of: ovens.count),
                                    detail: inOven.map { "\(TimeText.duration(minutes: $0.minutes)) en el horno" }))
            default:
                rows.append(PlanRow(id: step.id, time: dayAndTime(step.start), title: StepText.title(step, in: plan), detail: detail(step, in: plan)))
            }
            index = last + 1
        }
        return rows
    }

    /// Una espera que va al horno con luz en el plan (encendida) o que se ha quitado de él (apagada).
    public struct OvenLightRow: Equatable, Sendable, Identifiable {
        public let use: OvenLightUse
        public let title: String
        public let isOn: Bool

        public var id: OvenLightUse { use }

        public init(use: OvenLightUse, title: String, isOn: Bool) {
            self.use = use
            self.title = title
            self.isOn = isOn
        }
    }

    /// Las fermentaciones del plan que pueden ir al horno con luz, en el orden del pan y con el nombre
    /// de su paso, encendidas si van: los refrescos del mismo día (el primero, el de víspera, nunca va
    /// al horno), la primera fermentación y la final. Ninguna si el horno con luz no calienta o no se
    /// usa (`PlanRequest.ovenLightWarms`).
    public static func ovenLightRows(_ plan: Plan, warms: Bool) -> [OvenLightRow] {
        guard warms else { return [] }
        return OvenLightUse.allCases.compactMap { use in
            let waits = plan.steps.filter { step in
                guard OvenLightUse(step.action) == use else { return false }
                if let number = step.id.refreshNumber { return number > 1 }
                return step.kind == .wait
            }
            guard let first = waits.first else { return nil }
            let inOven = waits.first { $0.place == .ovenLight }
            return OvenLightRow(use: use, title: StepText.title(inOven ?? first, in: plan), isOn: inOven != nil)
        }
    }

    /// La fermentación final en la nevera en «Tu plan», encendida si va: su nombre y si va. `nil` si la
    /// receta no la admite (`PlanRequest.allowsFridgeProof`) o el plan no tiene fermentación final.
    public static func fridgeProofRow(_ plan: Plan, request: PlanRequest) -> FridgeRow? {
        guard request.allowsFridgeProof,
              let proof = plan.steps.first(where: { ($0.action == .proof || $0.action == .moldProof) && $0.kind == .wait })
        else { return nil }
        return FridgeRow(title: StepText.title(proof, in: plan), isOn: proof.place == .fridge)
    }

    public struct FridgeRow: Equatable, Sendable {
        public let title: String
        public let isOn: Bool

        public init(title: String, isOn: Bool) {
            self.title = title
            self.isOn = isOn
        }
    }

    /// «Meter al horno», «Meter al horno los 2 panes», «Meter al horno los panes 1 y 2», «Meter al horno el pan 3».
    private static func bakeTitle(_ pieces: [Int], of total: Int) -> String {
        if total <= 1 { return "Meter al horno" }
        if pieces.count == total { return "Meter al horno los \(total) panes" }
        if pieces.count == 1, let piece = pieces.first { return "Meter al horno el pan \(piece)" }
        let numbers = pieces.map(String.init)
        return "Meter al horno los panes \(numbers.dropLast().joined(separator: ", ")) y \(numbers.last ?? "")"
    }

    /// Lo que dura una espera o una fermentación (lo que pide el modelo, si lo dice) y, en una
    /// fermentación, dónde: «3 h en el horno con luz», «30 min». La fermentación final en el horno con
    /// luz sale los últimos 45 min, mientras se calienta: «30 min en el horno con luz y 45 min fuera».
    private static func detail(_ step: PlannedStep, in plan: Plan) -> String? {
        let fermentation: Bool = switch step.action {
        case .refresh, .preferment, .bulk, .proof, .moldProof: true
        default: false
        }
        guard fermentation || step.kind == .wait else { return nil }
        let minutes = step.idealMinutes ?? step.minutes
        let duration = TimeText.duration(minutes: minutes)
        guard fermentation else { return duration }
        switch step.place {
        case .ambient: return "\(duration) a temperatura ambiente"
        case .fridge: return "\(duration) en la nevera"
        case .ovenLight:
            let outside = PlannedStep.preheatMinutes
            let preheats = (step.action == .proof || step.action == .moldProof) && plan.steps.contains { $0.action == .preheat }
            guard preheats, minutes > outside else { return "\(duration) en el horno con luz" }
            return "\(TimeText.duration(minutes: minutes - outside)) en el horno con luz y \(TimeText.duration(minutes: outside)) fuera"
        case nil: return duration
        }
    }

    /// «Sáb 08:00».
    private static func dayAndTime(_ instant: Instant) -> String {
        let weekday = TimeText.weekdayShort(instant.localDate)
        return weekday.prefix(1).uppercased() + weekday.dropFirst() + " " + TimeText.hourMinute(instant)
    }
}
