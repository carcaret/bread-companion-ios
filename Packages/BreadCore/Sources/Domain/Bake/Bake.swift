/// La respuesta a «¿Está lista?» en un control: «Sí», «Todavía no» o «Se ha pasado».
public enum ControlAnswer: String, Codable, Sendable {
    case ready, notYet, overdone
}

/// Una respuesta a un control, con lo que se esperaba y lo que pasó.
public struct ControlRecord: Codable, Sendable, Equatable {
    public let stepID: StepID
    public let answer: ControlAnswer
    public let at: Instant
    /// La fermentación que se controla; `nil` en un control de horno.
    public let process: FermentationProcess?
    /// Lo que preveía el plan para el paso controlado (`idealMinutes`; en el horno, sus minutos).
    public let predictedMinutes: Int
    /// Desde que empezó el paso controlado hasta la respuesta.
    public let elapsedMinutes: Int

    init(stepID: StepID, answer: ControlAnswer, at: Instant, process: FermentationProcess?, predictedMinutes: Int,
                elapsedMinutes: Int) {
        self.stepID = stepID
        self.answer = answer
        self.at = at
        self.process = process
        self.predictedMinutes = predictedMinutes
        self.elapsedMinutes = elapsedMinutes
    }
}

/// Una horneada en curso: la petición con la que se planificó, el plan que se sigue, cuándo se
/// marcó cada paso y qué se respondió en cada control. Solo `BakeEngine` cambia el plan.
public struct Bake: Codable, Sendable, Equatable {
    public let id: String
    /// Lo que se pidió al planificador; los replanes de la horneada la vuelven a usar.
    public internal(set) var request: PlanRequest
    public internal(set) var plan: Plan
    /// La hora de listo del plan con que empezó la horneada: no cambia al replanificar; sirve para
    /// decir si el pan va a tiempo o tarde.
    public let firstReady: Instant
    /// Cuándo marcó el usuario cada paso (los controles, al responder «Sí» o «Se ha pasado»).
    public internal(set) var done: [StepID: Instant]
    public internal(set) var controls: [ControlRecord]
    /// La nota final libre: la escribe la app, no el motor.
    public var note: String?
    /// Lo que esta horneada ha aprendido de la velocidad de cada proceso: el factor que usan los
    /// siguientes replanes en lugar del de la masa madre o la levadura.
    public internal(set) var factorOverride: [FermentationProcess: Double]
    /// Si se respondió «Se ha pasado» en algún control. Lo que eso quita del horno con la luz sale de
    /// los controles (`BakeEngine.ovenLightLimits`), no de aquí.
    public internal(set) var overdone: Bool
    /// Cuándo salió del horno con la luz la masa de una espera que estaba dentro («Sin horno»): desde
    /// entonces, lo que le falta va a temperatura ambiente.
    public internal(set) var ovenLightOut: [StepID: Instant]
    /// Cuándo pasó la masa de una espera que estaba a temperatura ambiente al sitio que tiene ahora en
    /// el plan («Al horno con luz», «A la nevera»): hasta entonces estuvo fuera.
    public internal(set) var placeFrom: [StepID: Instant]
    /// La temperatura media que midió el termómetro del horno con la luz en cada espera que estuvo
    /// en él (`OvenLightStay`), cuando se ha podido medir.
    public internal(set) var ovenLightCelsius: [StepID: Double]

    /// Una horneada recién empezada con el plan que dio el planificador para esa petición.
    public init(id: String, request: PlanRequest, plan: Plan) {
        self.id = id
        self.request = request
        self.plan = plan
        firstReady = plan.ready
        done = [:]
        controls = []
        note = nil
        factorOverride = [:]
        overdone = false
        ovenLightOut = [:]
        placeFrom = [:]
        ovenLightCelsius = [:]
    }

    /// Apunta la temperatura media que midió el termómetro en una espera en el horno con la luz.
    public mutating func recordOvenLight(_ celsius: Double, for stepID: StepID) {
        ovenLightCelsius[stepID] = celsius
    }

    /// Si el usuario ya ha hecho algo (el primer paso marcado): hasta entonces la horneada solo está
    /// planificada.
    public var hasStarted: Bool { !done.isEmpty }

    /// Lo último que hizo el usuario en la horneada: marcar un paso o responder un control. `nil` si
    /// todavía nada.
    public var lastActed: Instant? {
        (Array(done.values) + controls.map(\.at)).max()
    }

    private enum CodingKeys: String, CodingKey {
        case id, request, plan, firstReady, done, controls, note, factorOverride, overdone, ovenLightOut, placeFrom, ovenLightCelsius
    }

    /// Una horneada guardada sin `firstReady` (de antes de añadirlo) usa la hora de listo de su plan;
    /// sin `ovenLightOut`, ninguna masa ha salido del horno; sin `placeFrom`, ninguna ha cambiado de sitio;
    /// sin `ovenLightCelsius`, no se midió nada.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        request = try container.decode(PlanRequest.self, forKey: .request)
        plan = try container.decode(Plan.self, forKey: .plan)
        firstReady = try container.decodeIfPresent(Instant.self, forKey: .firstReady) ?? plan.ready
        done = try container.decode([StepID: Instant].self, forKey: .done)
        controls = try container.decode([ControlRecord].self, forKey: .controls)
        note = try container.decodeIfPresent(String.self, forKey: .note)
        factorOverride = try container.decode([FermentationProcess: Double].self, forKey: .factorOverride)
        overdone = try container.decode(Bool.self, forKey: .overdone)
        ovenLightOut = try container.decodeIfPresent([StepID: Instant].self, forKey: .ovenLightOut) ?? [:]
        placeFrom = try container.decodeIfPresent([StepID: Instant].self, forKey: .placeFrom) ?? [:]
        ovenLightCelsius = try container.decodeIfPresent([StepID: Double].self, forKey: .ovenLightCelsius) ?? [:]
    }
}

/// Lo que ha cambiado en un paso no hecho al rehacer el plan, con lo de antes y lo de ahora sin
/// redondear (`Presentation` lo escribe: lo viejo tachado y lo nuevo al lado).
public struct PlanChange: Sendable, Equatable {
    public enum Field: Sendable, Equatable {
        case start(old: Instant, new: Instant)
        /// Los gramos de ese ingrediente (0 si no estaba o ya no está).
        case grams(IngredientKind, old: Double, new: Double)
        case waterCelsius(old: Double, new: Double)
        /// Un paso que no estaba, a su hora.
        case added(at: Instant)
    }

    public let stepID: StepID
    public let field: Field

    init(stepID: StepID, field: Field) {
        self.stepID = stepID
        self.field = field
    }
}
