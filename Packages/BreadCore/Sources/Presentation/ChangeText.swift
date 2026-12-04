import Domain

/// Los cambios del plan tras una respuesta o un retraso, para enseñarlos.
public enum ChangeText {
    /// Una fila de «Qué ha cambiado»: el paso, qué cambia, lo de antes y lo de ahora.
    public struct Row: Equatable, Sendable {
        public let step: String
        public let what: String
        public let old: String
        public let new: String

        public init(step: String, what: String, old: String, new: String) {
            self.step = step
            self.what = what
            self.old = old
            self.new = new
        }
    }

    /// Una fila por cambio, en el mismo orden. `plan` es el plan nuevo, del que salen los títulos.
    public static func rows(_ changes: [PlanChange], plan: Plan) -> [Row] {
        changes.map { change in
            let step = plan.steps.first { $0.id == change.stepID }.map { StepText.title($0, in: plan) } ?? change.stepID
            return Row(step: step, what: what(change.field), old: change.old, new: change.new)
        }
    }

    public static func summary(_ changes: [PlanChange]) -> String {
        changes.isEmpty ? "Sigue el plan" : "He cambiado el plan"
    }

    private static func what(_ field: PlanChange.Field) -> String {
        switch field {
        case .start: "Hora"
        case .grams(let name): name
        case .waterCelsius: "Temperatura del agua"
        case .added: "Paso nuevo"
        }
    }
}
