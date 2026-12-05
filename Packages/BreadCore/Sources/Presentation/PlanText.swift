import Domain

/// Los textos del plan entero: cuándo está listo, si va a tiempo y por qué no encaja.
public enum PlanText {
    public enum Status: Equatable, Sendable {
        case onTime
        case late(minutes: Int)
    }

    /// Un retraso menor que esto (los minutos desde los que el motor da un cambio de hora) no cuenta.
    public static let lateThresholdMinutes = 10

    /// Qué decir cuando ningún plan encaja: una frase por conflicto, sin repetir, en el orden dado.
    /// Si llega tarde, eso va primero y no se dice que habría que empezar antes (con la hora de
    /// listo ya basta). Sin conflictos, que no hay plan posible. `closest` es el plan más cercano
    /// (da la hora a la que quedaría listo); `request`, lo que se pidió.
    public static func noFit(_ conflicts: [Conflict], closest: Plan?, request: PlanRequest) -> String {
        let isLate = conflicts.contains { if case .lateBy = $0 { true } else { false } }
        let ordered = isLate
            ? conflicts.filter { if case .lateBy = $0 { true } else { false } }
                + conflicts.filter { if case .lateBy = $0 { false } else { $0 != .startsBeforeEarliest } }
            : conflicts
        var sentences: [String] = []
        for conflict in ordered {
            let sentence = sentence(conflict, closest: closest, request: request)
            if !sentences.contains(sentence) { sentences.append(sentence) }
        }
        return sentences.isEmpty ? "No hay ningún plan posible con estos datos." : sentences.joined(separator: " ")
    }

    /// Falta la masa madre de ese tipo: «No tienes masa madre de trigo. Añádela en Masas madre.»
    public static func missingStarter(_ kind: FermentKind) -> String {
        "No tienes masa madre de \(kind == .ryeStarter ? "centeno" : "trigo"). Añádela en Masas madre."
    }

    /// «Listo sáb 15:55».
    public static func readyLine(_ plan: Plan) -> String {
        "Listo \(TimeText.weekdayShort(plan.ready.localDate)) \(TimeText.hourMinute(plan.ready))"
    }

    /// Si el pan va a tiempo respecto al plan con que empezó la horneada. Si quedan pasos con manos o
    /// controles por hacer y ya se ha pasado la hora de listo del plan, cuenta el retraso hasta
    /// `now`. Las esperas y el horno no cuentan: nunca se marcan, pasan solos con la hora.
    public static func status(_ bake: Bake, now: Instant) -> Status {
        var expected = bake.plan.ready
        let unfinished = bake.plan.steps.contains { ($0.kind == .hands || $0.kind == .control) && bake.done[$0.id] == nil }
        if unfinished, now > expected { expected = now }
        let late = expected - bake.firstReady
        return late >= lateThresholdMinutes ? .late(minutes: late) : .onTime
    }

    private static func sentence(_ conflict: Conflict, closest: Plan?, request: PlanRequest) -> String {
        switch conflict {
        case .lateBy(let minutes):
            let ready = closest?.ready ?? { if case .readyBy(let wanted) = request.anchor { wanted.adding(minutes: minutes) } else { nil } }()
            guard let ready else { return "No llega a la hora." }
            return "No llega a la hora: estaría listo el \(dayAndWeekday(ready)) a las \(TimeText.hourMinute(ready))."
        case .startsBeforeEarliest:
            let start = request.earliestStart
            return "Habría que empezar antes de las \(TimeText.hourMinute(start)) del \(dayAndWeekday(start))."
        case .handsInGap: return "Un paso cae en un momento en que no puedes."
        case .overfermentsInGap(let id):
            if id.hasPrefix("refresh") { return "La masa madre se pasaría mientras no puedes atenderla." }
            if id == "preferment" { return "El fermento se pasaría mientras no puedes atenderlo." }
            return "La masa se pasaría mientras no puedes atenderla."
        case .fermentationTooLong: return "Con esa temperatura, una fermentación pasa de 48 h."
        case .notEnoughStarter: return "No tienes masa madre suficiente para este pan."
        case .invalidInput: return "Revisa los datos del plan."
        }
    }

    /// "sábado 3 oct".
    private static func dayAndWeekday(_ instant: Instant) -> String {
        let date = instant.localDate
        return "\(TimeText.weekdayName(date)) \(TimeText.day(date))"
    }
}
