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

    /// Un paso con manos del plan, con su día y hora: «Sáb 08:00 · Amasar».
    public struct HandRow: Equatable, Sendable, Identifiable {
        public let id: StepID
        public let time: String
        public let title: String

        public init(id: StepID, time: String, title: String) {
            self.id = id
            self.time = time
            self.title = title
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

    /// La lista corta del plan: los pasos con manos por orden de hora. Los pliegues seguidos van en
    /// una fila («Sáb 08:30–09:30 · 3 pliegues»).
    public static func handRows(_ plan: Plan) -> [HandRow] {
        let hands = plan.steps.enumerated()
            .filter { $0.element.kind == .hands }
            .sorted { ($0.element.start, $0.offset) < ($1.element.start, $1.offset) }
            .map(\.element)
        var rows: [HandRow] = []
        var index = 0
        while index < hands.count {
            let step = hands[index]
            var last = index
            if case .fold = step.action {
                while last + 1 < hands.count, case .fold = hands[last + 1].action { last += 1 }
            }
            if last > index {
                let end = hands[last].start
                rows.append(HandRow(id: step.id, time: "\(dayAndTime(step.start))–\(TimeText.hourMinute(end))",
                                    title: "\(last - index + 1) pliegues"))
            } else {
                rows.append(HandRow(id: step.id, time: dayAndTime(step.start), title: StepText.title(step, in: plan)))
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

    /// Las esperas del plan que van al horno con luz y las quitadas (`refused`), en el orden del pan,
    /// con el nombre de su paso. El primer refresco, el de víspera, nunca va al horno.
    public static func ovenLightRows(_ plan: Plan, refused: Set<OvenLightUse>) -> [OvenLightRow] {
        OvenLightUse.allCases.compactMap { use in
            let waits = plan.steps.filter { step in
                guard OvenLightUse(step.action) == use else { return false }
                if let number = step.id.refreshNumber { return number > 1 }
                return step.kind == .wait
            }
            if let inOven = waits.first(where: { $0.place == .ovenLight }) {
                return OvenLightRow(use: use, title: StepText.title(inOven, in: plan), isOn: true)
            }
            guard refused.contains(use), let first = waits.first else { return nil }
            return OvenLightRow(use: use, title: StepText.title(first, in: plan), isOn: false)
        }
    }

    /// «Sáb 08:00».
    private static func dayAndTime(_ instant: Instant) -> String {
        let weekday = TimeText.weekdayShort(instant.localDate)
        return weekday.prefix(1).uppercased() + weekday.dropFirst() + " " + TimeText.hourMinute(instant)
    }
}
