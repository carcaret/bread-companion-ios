import Application
import Domain
import Presentation

/// Qué enseña la actividad en directo de una horneada: el pan, su hora de listo y el primer paso con
/// manos o control que falta por hacer (el mismo que «Hoy» resalta), con su hora.
///
/// Solo con la horneada en marcha (`Bake.hasStarted`): un pan planificado para dentro de días no
/// ocupa la pantalla de bloqueo; hasta el primer paso, solo suenan sus avisos.
public enum BakeStatusPlanner {
    public static func status(for bake: Bake?) -> BakeStatus? {
        guard let bake, bake.hasStarted else { return nil }
        let next = bake.plan.steps.first { ($0.kind == .hands || $0.kind == .control) && bake.done[$0.id] == nil }
        let title = next.map { StepText.title($0, in: bake.plan) }
        let nextText = next.map { LiveActivityText.next(StepText.title($0, in: bake.plan), at: $0.start) }
            ?? LiveActivityText.nothingLeft
        return BakeStatus(bakeID: bake.id, recipe: BakeText.title(bake.request), ready: bake.plan.ready,
                          next: title, nextAt: next?.start, readyText: LiveActivityText.ready(bake.plan.ready),
                          nextText: nextText, nowText: LiveActivityText.now)
    }
}
