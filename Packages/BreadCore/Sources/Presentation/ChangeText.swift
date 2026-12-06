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
    /// Horas «07:30», gramos y temperaturas redondeados («3 g», «27 °C»); en un paso nuevo, lo de
    /// antes va vacío y lo de ahora es su hora.
    public static func rows(_ changes: [PlanChange], plan: Plan) -> [Row] {
        changes.map { change in
            let step = plan.steps.first { $0.id == change.stepID }.map { StepText.title($0, in: plan) } ?? change.stepID.rawValue
            let (old, new) = values(change.field)
            return Row(step: step, what: what(change.field), old: old, new: new)
        }
    }

    public static func summary(_ changes: [PlanChange]) -> String {
        changes.isEmpty ? "Sigue el plan" : "He cambiado el plan"
    }

    private static func what(_ field: PlanChange.Field) -> String {
        switch field {
        case .start: "Hora"
        case .grams(let kind, _, _): IngredientText.name(kind)
        case .waterCelsius: "Temperatura del agua"
        case .added: "Paso nuevo"
        }
    }

    private static func values(_ field: PlanChange.Field) -> (old: String, new: String) {
        switch field {
        case .start(let old, let new): (TimeText.hourMinute(old), TimeText.hourMinute(new))
        case .grams(_, let old, let new): ("\(rounded(old)) g", "\(rounded(new)) g")
        case .waterCelsius(let old, let new): ("\(rounded(old)) °C", "\(rounded(new)) °C")
        case .added(let at): ("", TimeText.hourMinute(at))
        }
    }

    private static func rounded(_ value: Double) -> Int { Int(value.rounded()) }
}
