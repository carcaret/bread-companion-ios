/// La respuesta a «¿Está lista?» en un control: «Sí», «Todavía no» o «Se ha pasado».
public enum ControlAnswer: String, Codable, Sendable {
    case ready, notYet, overdone
}

/// Una respuesta a un control, con lo que se esperaba y lo que pasó.
public struct ControlRecord: Codable, Sendable, Equatable {
    public let stepID: String
    public let answer: ControlAnswer
    public let at: Instant
    /// La fermentación que se controla; `nil` en un control de horno.
    public let process: FermentationProcess?
    /// Lo que preveía el plan para el paso controlado (`idealMinutes`; en el horno, sus minutos).
    public let predictedMinutes: Int
    /// Desde que empezó el paso controlado hasta la respuesta.
    public let elapsedMinutes: Int

    public init(stepID: String, answer: ControlAnswer, at: Instant, process: FermentationProcess?, predictedMinutes: Int,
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
    public var request: PlanRequest
    public var plan: Plan
    /// Cuándo marcó el usuario cada paso (los controles, al responder «Sí» o «Se ha pasado»).
    public var done: [String: Instant]
    public var controls: [ControlRecord]
    public var note: String?
    /// Lo que esta horneada ha aprendido de la velocidad de cada proceso: el factor que usan los
    /// siguientes replanes en lugar del de la masa madre o la levadura.
    public var factorOverride: [FermentationProcess: Double]

    public init(id: String, request: PlanRequest, plan: Plan, done: [String: Instant] = [:], controls: [ControlRecord] = [],
                note: String? = nil, factorOverride: [FermentationProcess: Double] = [:]) {
        self.id = id
        self.request = request
        self.plan = plan
        self.done = done
        self.controls = controls
        self.note = note
        self.factorOverride = factorOverride
    }
}

/// Lo que ha cambiado en un paso no hecho al rehacer el plan, para enseñarlo (lo viejo tachado y lo
/// nuevo al lado). `old` y `new` van ya en texto: horas "HH:MM" en hora local, gramos redondeados
/// ("30 g") y temperaturas redondeadas ("27 °C"); en un paso añadido, `old` va vacío y `new` es su hora.
public struct PlanChange: Sendable, Equatable {
    public enum Field: Sendable, Equatable {
        case start
        /// Los gramos de ese ingrediente.
        case grams(String)
        case waterCelsius
        case added
    }

    public let stepID: String
    public let field: Field
    public let old: String
    public let new: String

    public init(stepID: String, field: Field, old: String, new: String) {
        self.stepID = stepID
        self.field = field
        self.old = old
        self.new = new
    }
}
