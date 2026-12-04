@testable import Domain
import Testing

@Suite("Aprendizaje del factor de velocidad")
struct SpeedLearningTests {
    private let offset = 7200

    private func at(_ date: LocalDate, _ hour: Int, _ minute: Int = 0) throws -> Instant {
        try instant(date, hour, minute, offset: offset)
    }

    private func request() throws -> PlanRequest {
        let sleep = Gap(weekdays: everyDay, start: TimeOfDay(hour: 23, minute: 30), end: TimeOfDay(hour: 7, minute: 30))
        return PlanRequest(
            recipe: try recipe("wheat"), ferment: .wheatStarter, pieces: 2, pieceWeight: 960,
            anchor: .readyBy(try at("2026-10-03", 16)), earliestStart: try at("2026-10-02", 11, 30),
            home: Home(day: 24, night: 20, ovenLight: 27), gaps: [sleep], extraBlocked: [], equipment: Equipment(pots: 1, molds: []),
            starters: [StarterState(id: "trigo", kind: .wheatStarter, grams: 15, hydration: 1, lastRefreshed: "2026-09-23", factor: 1)],
            yeastFactor: 1.1, utcOffset: { _ in 7200 })
    }

    private struct NoPlan: Error {}

    /// El plan de la petición, el paso de bloque y su control.
    private func bakeWithBulk(_ request: PlanRequest) throws -> (Bake, bulk: PlannedStep, control: PlannedStep) {
        guard case .plan(let plan) = Planner.plan(request) else { throw NoPlan() }
        let bulk = try #require(plan.steps.first { $0.process == .bulk(.wheatStarter) })
        let control = try #require(plan.steps.first { $0.action == .control(bulk.id) })
        return (Bake(id: "horneada", plan: plan), bulk, control)
    }

    private func record(_ control: PlannedStep, _ bulk: PlannedStep, _ answer: ControlAnswer, elapsed: Int, at instant: Instant) -> ControlRecord {
        ControlRecord(stepID: control.id, answer: answer, at: instant, process: bulk.process,
                      predictedMinutes: bulk.idealMinutes ?? bulk.minutes, elapsedMinutes: elapsed)
    }

    @Test("una horneada el doble de lenta sube el factor menos de un 25 %")
    func doubleSlowerRaisesLessThan25Percent() {
        let next = SpeedLearning.update(factor: 1, observedOverPredicted: 2)
        #expect(next > 1 && next < 1.25)
        #expect(isClose(next, 1.2311, digits: 3))
    }

    @Test("cinco horneadas un 25 % más lentas llevan el factor a 1,25 ± 0,05")
    func fiveSlowerBakesConverge() {
        var factor = 1.0
        for _ in 0..<5 { factor = SpeedLearning.update(factor: factor, observedOverPredicted: 1.25 / factor) }
        #expect(abs(factor - 1.25) < 0.05)
    }

    @Test("el factor no baja de 0,5 ni sube de 2")
    func factorIsClamped() {
        #expect(SpeedLearning.update(factor: 1.9, observedOverPredicted: 100) == 2)
        #expect(SpeedLearning.update(factor: 0.6, observedOverPredicted: 0.0001) == 0.5)
    }

    @Test("'todavía no' cuenta como más lenta; 'se ha pasado', como más rápida")
    func notYetIsSlowerOverdoneIsFaster() throws {
        let request = try request()
        let (bake, bulk, control) = try bakeWithBulk(request)
        let predicted = bulk.idealMinutes ?? bulk.minutes
        let when = try at("2026-10-03", 9)

        var notYet = bake
        notYet.controls = [record(control, bulk, .notYet, elapsed: predicted, at: when)]
        var overdone = bake
        overdone.controls = [record(control, bulk, .overdone, elapsed: predicted, at: when)]
        var ready = bake
        ready.controls = [record(control, bulk, .ready, elapsed: predicted, at: when)]

        let slow = SpeedLearning.learn(from: notYet, request: request)
        let fast = SpeedLearning.learn(from: overdone, request: request)
        let same = SpeedLearning.learn(from: ready, request: request)
        #expect(slow.starters[0].factor > 1)
        #expect(fast.starters[0].factor < 1)
        #expect(same.starters[0].factor == 1)
        #expect(slow.yeastFactor == 1.1 && fast.yeastFactor == 1.1)
    }

    @Test("al terminar, la masa madre queda con 10 g y la fecha del último refresco")
    func starterEndsWithReserveAndLastRefreshDate() throws {
        let request = try request()
        var (bake, _, _) = try bakeWithBulk(request)
        bake.done["refresh-1"] = try at("2026-10-02", 12)
        bake.done["refresh-2"] = try at("2026-10-02", 23, 50)
        // 00:30 locales del día 3: el día local no es el de UTC.
        bake.done["refresh-3"] = try at("2026-10-03", 0, 30)

        let learned = SpeedLearning.learn(from: bake, request: request)
        #expect(learned.starters[0].grams == 10)
        #expect(learned.starters[0].lastRefreshed == "2026-10-03")

        let untouched = SpeedLearning.learn(from: Bake(id: "x", plan: bake.plan), request: request)
        #expect(untouched.starters == request.starters)
    }

    @Test("varios 'todavía no' sobre el mismo paso cuentan solo el último")
    func repeatedNotYetCountsOnlyTheLast() throws {
        let request = try request()
        let (bake, bulk, control) = try bakeWithBulk(request)
        let predicted = bulk.idealMinutes ?? bulk.minutes
        let when = try at("2026-10-03", 9)

        var repeated = bake
        repeated.controls = [record(control, bulk, .notYet, elapsed: predicted / 2, at: when),
                             record(control, bulk, .notYet, elapsed: predicted, at: when)]
        var single = bake
        single.controls = [record(control, bulk, .notYet, elapsed: predicted, at: when)]
        #expect(SpeedLearning.learn(from: repeated, request: request).starters
            == SpeedLearning.learn(from: single, request: request).starters)
    }

    @Test("con levadura fresca, un 'todavía no' en el bloque sube yeastFactor y no toca la masa madre")
    func freshYeastNotYetRaisesYeastFactor() throws {
        let base = try request()
        let request = PlanRequest(
            recipe: base.recipe, ferment: .freshYeast, pieces: base.pieces, pieceWeight: base.pieceWeight, anchor: base.anchor,
            earliestStart: base.earliestStart, home: base.home, gaps: base.gaps, extraBlocked: base.extraBlocked,
            equipment: base.equipment, starters: base.starters, yeastFactor: base.yeastFactor, utcOffset: base.utcOffset)
        guard case .plan(let plan) = Planner.plan(request) else { throw NoPlan() }
        let bulk = try #require(plan.steps.first { $0.process == .bulk(.freshYeast) })
        let control = try #require(plan.steps.first { $0.action == .control(bulk.id) })
        var bake = Bake(id: "horneada", plan: plan)
        bake.controls = [record(control, bulk, .notYet, elapsed: bulk.idealMinutes ?? bulk.minutes, at: try at("2026-10-03", 9))]

        let learned = SpeedLearning.learn(from: bake, request: request)
        #expect(learned.yeastFactor > request.yeastFactor)
        #expect(learned.starters == request.starters)
    }
}
