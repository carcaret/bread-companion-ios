import Application
import Domain
import Presentation

/// Qué avisos programar para una horneada: uno por paso con manos o control que falta por hacer y
/// aún no ha empezado, a su hora, salvo los que empiezan justo después de lo último que se hizo.
public enum ReminderPlanner {
    /// El iPhone guarda como mucho 64 avisos pendientes por app: se deja margen.
    public static let limit = 60
    /// Un paso que empieza menos de esto después de lo último que se hizo en la horneada
    /// (`Bake.lastActed`: marcar un paso, responder un control) no avisa: quien acaba de hacerlo está
    /// delante de la app. Cuenta desde entonces y no desde ahora: los avisos se reprograman también al
    /// abrir la app, al sincronizar o al guardar las medidas del horno, y un paso que está a punto de
    /// tocar tiene que seguir sonando (el pliegue 1 del 18 dic no sonó).
    public static let leadMinutes = 10

    /// Los avisos de la horneada a partir de `now`, en el orden del plan, como mucho `limit`. El id
    /// («pan-<horneada>-<paso>») no cambia al replanificar: el aviso nuevo sustituye al viejo.
    public static func reminders(for bake: Bake, now: Instant) -> [Reminder] {
        let quietUntil = bake.lastActed?.adding(minutes: leadMinutes)
        let steps = bake.plan.steps.filter { step in
            guard step.kind == .hands || step.kind == .control, bake.done[step.id] == nil, step.start > now else { return false }
            return quietUntil.map { step.start >= $0 } ?? true
        }
        return steps.prefix(limit).map { step in
            Reminder(id: "pan-\(bake.id)-\(step.id.rawValue)", at: step.start, title: StepText.title(step, in: bake.plan), body: body(step))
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
