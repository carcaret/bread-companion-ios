import Application
import Domain
import Presentation

/// Qué avisos programar para una horneada: uno por paso con manos o control que falta por hacer y
/// aún no ha llegado, a su hora.
public enum ReminderPlanner {
    /// El iPhone guarda como mucho 64 avisos pendientes por app: se deja margen.
    public static let limit = 60

    /// Los avisos de la horneada a partir de `now`, en el orden del plan, como mucho `limit`. El id
    /// («pan-<horneada>-<paso>») no cambia al replanificar: el aviso nuevo sustituye al viejo.
    public static func reminders(for bake: Bake, now: Instant) -> [Reminder] {
        let steps = bake.plan.steps.filter { step in
            (step.kind == .hands || step.kind == .control) && bake.done[step.id] == nil && step.start > now
        }
        return steps.prefix(limit).map { step in
            Reminder(id: "pan-\(bake.id)-\(step.id)", at: step.start, title: StepText.title(step, in: bake.plan), body: body(step))
        }
    }

    /// En un control, que mire la masa; en un paso con manos, su primera línea (lo primero que hace falta).
    private static func body(_ step: PlannedStep) -> String {
        if step.kind == .control { return controlBody }
        return StepText.lines(step).first ?? handsBody
    }

    static let controlBody = "Mira si está lista"
    static let handsBody = "Es la hora"
}
