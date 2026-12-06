import Application
import BreadCoreTesting
@testable import Domain
import Presentation
import Testing
import ViewModels

@Suite("Qué enseña la actividad en directo")
struct BakeStatusPlannerTests {
    private func sampleBake() throws -> Bake {
        try #require(BreadDataStoreContract.sample.activeBake)
    }

    @Test("sin horneada en curso, nada")
    func noBake() {
        #expect(BakeStatusPlanner.status(for: nil) == nil)
    }

    @Test("una horneada que aún no ha empezado no tiene actividad: hasta el primer paso, solo los avisos")
    func notStartedYet() throws {
        let started = try sampleBake()
        let fresh = Bake(id: started.id, request: started.request, plan: started.plan)
        #expect(BakeStatusPlanner.status(for: fresh) == nil)
    }

    @Test("el pan, su hora de listo y el primer paso con manos o control sin hacer, con su hora")
    func nextAttendedStep() throws {
        let bake = try sampleBake()
        let next = try #require(StepState.current(in: bake, now: bake.plan.steps[0].start))

        let status = try #require(BakeStatusPlanner.status(for: bake))

        #expect(status.bakeID == bake.id)
        #expect(status.recipe == BakeText.title(bake.request))
        #expect(status.ready == bake.plan.ready)
        #expect(status.next == StepText.title(next, in: bake.plan))
        #expect(status.nextAt == next.start)
        #expect(status.readyText == LiveActivityText.ready(bake.plan.ready))
        #expect(status.nextText == LiveActivityText.next(StepText.title(next, in: bake.plan), at: next.start))
        #expect(status.nowText == LiveActivityText.now)
    }

    @Test("al marcar ese paso, pasa al siguiente")
    func advancesWhenDone() throws {
        let bake = try sampleBake()
        let first = try #require(StepState.current(in: bake, now: bake.plan.steps[0].start))
        // El primero de la horneada de ejemplo es un control: se responde «Sí»; uno con manos, se marca.
        let marked = first.kind == .control
            ? BakeEngine.answer(bake, stepID: first.id, .ready, at: first.start).0
            : BakeEngine.markDone(bake, stepID: first.id, at: first.start).0
        let second = try #require(StepState.current(in: marked, now: first.start))

        let status = try #require(BakeStatusPlanner.status(for: marked))

        #expect(second.id != first.id)
        #expect(status.nextAt == second.start)
    }

    @Test("sin pasos con manos ni controles por hacer, sin siguiente: solo falta el horno")
    func nothingLeft() throws {
        var bake = try sampleBake()
        for step in bake.plan.steps where step.kind == .hands || step.kind == .control {
            bake.done[step.id] = step.start
        }
        let status = try #require(BakeStatusPlanner.status(for: bake))
        #expect(status.next == nil && status.nextAt == nil)
        #expect(status.nextText == LiveActivityText.nothingLeft)
        #expect(status.ready == bake.plan.ready)
    }
}
