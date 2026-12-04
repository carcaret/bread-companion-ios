import Domain

/// Los textos del historial: cada horneada pasada y, en su detalle, lo previsto frente a lo real
/// en cada control.
public enum HistoryText {
    public static let empty = "Todavía no hay horneadas"
    public static let emptyHint = "Cuando termines un pan, saldrá aquí con tu nota."
    public static let noteSection = "Tu nota"
    public static let noNote = "Sin nota"
    public static let controlsSection = "Previsto y real"
    public static let noControls = "No respondiste ningún control."

    /// Un control respondido: la pregunta, «previsto 3 h · real 3 h 30 min» y la respuesta.
    public struct ControlRow: Equatable, Sendable {
        public let step: String
        public let times: String
        public let answer: String

        public init(step: String, times: String, answer: String) {
            self.step = step
            self.times = times
            self.answer = answer
        }
    }

    /// Una fila por respuesta a un control, en el orden en que se respondieron.
    public static func controls(_ bake: Bake) -> [ControlRow] {
        bake.controls.map { record in
            let step = bake.plan.steps.first { $0.id == record.stepID }.map { StepText.title($0, in: bake.plan) } ?? "Comprobar"
            let times = "previsto \(TimeText.duration(minutes: record.predictedMinutes)) · real \(TimeText.duration(minutes: record.elapsedMinutes))"
            return ControlRow(step: step, times: times, answer: ControlText.answerLabel(record.answer))
        }
    }

    /// La primera línea con texto de la nota, sin los espacios de alrededor; `nil` si no hay.
    public static func firstLine(_ note: String?) -> String? {
        guard let note else { return nil }
        for line in note.split(whereSeparator: \.isNewline) {
            let trimmed = line.drop { $0.isWhitespace }.reversed().drop { $0.isWhitespace }.reversed()
            if !trimmed.isEmpty { return String(trimmed) }
        }
        return nil
    }

    /// El día en que quedó listo: «3 oct».
    public static func date(_ bake: Bake) -> String {
        TimeText.day(bake.plan.ready.localDate)
    }

    /// Con el año: «3 oct 2026».
    public static func fullDate(_ bake: Bake) -> String {
        let date = bake.plan.ready.localDate
        return "\(TimeText.day(date)) \(date.year)"
    }
}
