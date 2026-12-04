import Domain

/// En qué punto está un paso de la horneada. Las esperas y el horno no se marcan: pasan solas con
/// la hora; los pasos con manos y los controles los marca el usuario.
public enum StepState: Equatable, Sendable {
    /// Hecho; con la hora real si lo marcó el usuario (`nil` en una espera o en el horno que ya terminaron).
    case done(Instant?)
    /// Una espera o el horno, en marcha ahora.
    case running
    /// El primer paso con manos o control que falta por hacer.
    case current
    case pending

    /// El estado del paso en la horneada, a esa hora.
    public static func of(_ step: PlannedStep, in bake: Bake, now: Instant) -> StepState {
        switch step.kind {
        case .hands, .control:
            if let time = bake.done[step.id] { return .done(time) }
            return current(in: bake)?.id == step.id ? .current : .pending
        case .wait, .oven:
            if step.start.adding(minutes: step.minutes) <= now { return .done(nil) }
            return step.start <= now ? .running : .pending
        }
    }

    /// El primer paso con manos o control que no está hecho; `nil` si no queda ninguno.
    public static func current(in bake: Bake, now: Instant) -> PlannedStep? {
        current(in: bake)
    }

    private static func current(in bake: Bake) -> PlannedStep? {
        bake.plan.steps.first { ($0.kind == .hands || $0.kind == .control) && bake.done[$0.id] == nil }
    }
}
