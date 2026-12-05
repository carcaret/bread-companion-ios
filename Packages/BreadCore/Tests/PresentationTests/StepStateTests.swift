@testable import Domain
import Presentation
import Testing

@Suite("Estado de un paso")
struct StepStateTests {
    private func bake(done: [StepID: Instant] = [:]) -> Bake {
        let steps = [
            makeStep("refresh-1", .refresh(1), .hands, start: friday(10, 0), minutes: 60),
            makeStep("control-refresh-1", .control("refresh-1"), .control, start: friday(11, 0), minutes: 0),
            makeStep("bulk", .bulk, .wait, start: friday(11, 0), minutes: 120),
            makeStep("shape", .shape, .hands, start: friday(13, 0), minutes: 20),
            makeStep("oven-1", .bake(piece: 1), .oven, start: friday(14, 0), minutes: 45),
        ]
        var bake = Bake(id: "b", request: try! request(), plan: makePlan(steps))
        bake.done = done
        return bake
    }

    @Test("con manos o control: hecho con su hora real; el primero que falta es el actual; el resto, pendiente")
    func handsAndControls() {
        let marked = friday(10, 5)
        let b = bake(done: ["refresh-1": marked])
        let now = friday(10, 30)
        func state(_ id: StepID) -> StepState { StepState.of(b.plan.steps.first { $0.id == id }!, in: b, now: now) }
        #expect(state("refresh-1") == .done(marked))
        #expect(state("control-refresh-1") == .current)
        #expect(state("shape") == .pending)
        #expect(StepState.current(in: b, now: now)?.id == "control-refresh-1")
    }

    @Test("una espera o el horno: pendiente, en curso o hecho según la hora, sin marcarse")
    func waitsAndOven() {
        let b = bake()
        func state(_ id: StepID, _ now: Instant) -> StepState { StepState.of(b.plan.steps.first { $0.id == id }!, in: b, now: now) }
        #expect(state("bulk", friday(10, 59)) == .pending)
        #expect(state("bulk", friday(11, 0)) == .running)
        #expect(state("bulk", friday(12, 59)) == .running)
        #expect(state("bulk", friday(13, 0)) == .done(nil))
        #expect(state("oven-1", friday(14, 30)) == .running)
        #expect(state("oven-1", friday(14, 45)) == .done(nil))
    }

    @Test("una espera en curso no se lleva el «ahora»: sigue siendo el primer paso con manos o control sin hacer")
    func currentSkipsWaits() {
        let b = bake(done: ["refresh-1": friday(10, 0), "control-refresh-1": friday(11, 0)])
        #expect(StepState.current(in: b, now: friday(12, 0))?.id == "shape")
    }

    @Test("sin pasos con manos ni control por hacer no hay paso actual")
    func noCurrent() {
        let b = bake(done: ["refresh-1": friday(10, 0), "control-refresh-1": friday(11, 0), "shape": friday(13, 0)])
        #expect(StepState.current(in: b, now: friday(13, 30)) == nil)
    }
}
