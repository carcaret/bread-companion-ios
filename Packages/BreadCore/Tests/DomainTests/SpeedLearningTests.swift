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
            recipe: try recipe("wheat"), ferment: .wheatStarter, pieces: 2, pieceWeight: 960, vessel: .pot,
            anchor: .readyBy(try at("2026-10-03", 16)), earliestStart: try at("2026-10-02", 11, 30),
            home: Home(day: 24, night: 20, ovenLight: 27), gaps: [sleep], extraBlocked: [], equipment: Equipment(pots: 1, molds: []),
            starters: [StarterState(id: "trigo", kind: .wheatStarter, grams: 15, hydration: 1, lastRefreshed: "2026-09-23", factor: 1)],
            yeastFactor: 1.1, utcOffsets: UTCOffsets(fixed: 7200))
    }

    private struct NoPlan: Error {}

    /// El plan de la petición, el paso de bloque y su control.
    private func bakeWithBulk(_ request: PlanRequest) throws -> (Bake, bulk: PlannedStep, control: PlannedStep) {
        guard case .plan(let plan) = Planner.plan(request) else { throw NoPlan() }
        let bulk = try #require(plan.steps.first { $0.process == .bulk(.wheatStarter) })
        let control = try #require(plan.steps.first { $0.action == .control(bulk.id) })
        return (Bake(id: "horneada", request: request, plan: plan), bulk, control)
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

        let slow = SpeedLearning.learn(from: notYet)
        let fast = SpeedLearning.learn(from: overdone)
        let same = SpeedLearning.learn(from: ready)
        #expect(slow.starters[0].factor > 1)
        #expect(fast.starters[0].factor < 1)
        #expect(same.starters[0].factor == 1)
        #expect(slow.yeastFactor == 1.1 && fast.yeastFactor == 1.1)
    }

    @Test("al terminar, la masa madre queda con los 20 g que se guardan y la fecha del último refresco; una horneada sin refrescos no la toca")
    func starterEndsWithReserveAndLastRefreshDate() throws {
        let request = try request()
        var (bake, _, _) = try bakeWithBulk(request)
        bake.done["refresh-1"] = try at("2026-10-02", 12)
        bake.done["refresh-2"] = try at("2026-10-02", 23, 50)
        // 00:30 locales del día 3: el día local no es el de UTC.
        bake.done["refresh-3"] = try at("2026-10-03", 0, 30)

        let learned = SpeedLearning.learn(from: bake)
        #expect(learned.starters[0].grams == 20)
        #expect(learned.starters[0].lastRefreshed == "2026-10-03")

        let untouched = SpeedLearning.learn(from: Bake(id: "x", request: request, plan: bake.plan))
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
        #expect(SpeedLearning.learn(from: repeated).starters
            == SpeedLearning.learn(from: single).starters)
    }

    @Test("tres controles el doble de lentos en una horneada suben el factor lo mismo que uno solo")
    func oneUpdatePerBake() throws {
        let request = try request()
        guard case .plan(let plan) = Planner.plan(request) else { throw NoPlan() }
        var bake = Bake(id: "horneada", request: request, plan: plan)
        let when = try at("2026-10-03", 9)
        // «Todavía no» con lo transcurrido = 1,4 × lo previsto: la observada es el doble.
        bake.controls = try ([.control(of: .refresh(1)), .control(of: .refresh(2)), .control(of: .bulk)] as [StepID]).map { id in
            let control = try #require(plan.steps.first { $0.id == id })
            guard case .control(let controlled) = control.action else { throw NoPlan() }
            let step = try #require(plan.steps.first { $0.id == controlled })
            let predicted = try #require(step.idealMinutes)
            return ControlRecord(stepID: id, answer: .notYet, at: when, process: step.process, predictedMinutes: predicted,
                                 elapsedMinutes: predicted * 14 / 10)
        }
        #expect(bake.controls.count == 3)
        let factor = SpeedLearning.learn(from: bake).starters[0].factor
        #expect(isClose(factor, SpeedLearning.update(factor: 1, observedOverPredicted: 2), digits: 2), "\(factor)")
        #expect(isClose(factor, 1.23, digits: 2))
    }

    @Test("'todavía no' y después 'sí' a la hora nueva: cuenta como más lenta")
    func notYetThenReadyIsSlower() throws {
        let request = try request()
        let (bake, bulk, control) = try bakeWithBulk(request)
        let predicted = bulk.idealMinutes ?? bulk.minutes
        let when = try at("2026-10-03", 9)
        var slow = bake
        // A la hora prevista no estaba; a 1/0,7 de lo previsto, sí.
        slow.controls = [record(control, bulk, .notYet, elapsed: predicted, at: when),
                         record(control, bulk, .ready, elapsed: predicted * 10 / 7, at: when)]
        #expect(SpeedLearning.learn(from: slow).starters[0].factor > 1.05)
    }

    @Test("la estimación parte del factor con el que se previó el paso, no del actual de la masa madre")
    func estimateUsesStepFactor() throws {
        let request = try request()
        var (bake, bulk, control) = try bakeWithBulk(request)
        // El bloque se previó con factor 2 (lo aprendido en un replan de la horneada) y fue como se previó.
        let index = try #require(bake.plan.steps.firstIndex { $0.id == bulk.id })
        bake.plan.steps[index].factor = 2
        let predicted = bulk.idealMinutes ?? bulk.minutes
        bake.controls = [record(control, bulk, .ready, elapsed: predicted, at: try at("2026-10-03", 9))]

        let factor = SpeedLearning.learn(from: bake).starters[0].factor
        #expect(isClose(factor, SpeedLearning.update(factor: 1, observedOverPredicted: 2), digits: 9))
    }

    @Test("con masa madre de centeno, un 'todavía no' en el molde sube el factor del tarro de centeno y no el de trigo")
    func ryeJarLearns() throws {
        let start = try at("2026-10-02", 8)
        let rye = StarterState(id: "centeno", kind: .ryeStarter, grams: 100, hydration: 1, lastRefreshed: "2026-10-01", factor: 1)
        let wheat = StarterState(id: "trigo", kind: .wheatStarter, grams: 50, hydration: 1, lastRefreshed: "2026-10-01", factor: 1)
        let request = PlanRequest(
            recipe: try recipe("rye"), ferment: .ryeStarter, pieces: 2, pieceWeight: 1000, vessel: .mold(cm: 20), anchor: .startAt(start), earliestStart: start,
            home: Home(day: 22, night: 19, ovenLight: 27), gaps: [], extraBlocked: [], equipment: Equipment(pots: 1, molds: [20, 20]),
            starters: [wheat, rye], yeastFactor: 1, utcOffsets: UTCOffsets(fixed: offset))
        let options = PlanOptions(fermentRatio: 0.5, lastRefreshInoculum: 0.2, bulkPlace: .ambient, proofPlace: .ambient, yeastBoost: false)
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        let proof = try #require(plan.steps.first { $0.process == .moldProof(.ryeStarter) })
        let control = try #require(plan.steps.first { $0.action == .control(proof.id) })
        var bake = Bake(id: "centeno", request: request, plan: plan)
        bake.controls = [record(control, proof, .notYet, elapsed: proof.idealMinutes ?? proof.minutes, at: try at("2026-10-03", 9))]

        let learned = SpeedLearning.learn(from: bake)
        #expect(learned.starters[1].factor > 1)
        #expect(learned.starters[0] == wheat)
        #expect(learned.yeastFactor == 1)
    }

    @Test("un control de un refresco de otra masa madre no toca la del plan ni la otra")
    func otherStarterRefreshIsIgnored() throws {
        let base = try request()
        let rye = StarterState(id: "centeno", kind: .ryeStarter, grams: 100, hydration: 1, lastRefreshed: "2026-10-01", factor: 1)
        let request = PlanRequest(
            recipe: base.recipe, ferment: base.ferment, pieces: base.pieces, pieceWeight: base.pieceWeight, vessel: base.vessel, anchor: base.anchor,
            earliestStart: base.earliestStart, home: base.home, gaps: base.gaps, extraBlocked: base.extraBlocked,
            equipment: base.equipment, starters: base.starters + [rye], yeastFactor: base.yeastFactor, utcOffsets: base.utcOffsets)
        guard case .plan(let plan) = Planner.plan(request) else { throw NoPlan() }
        let refresh = try #require(plan.steps.first { $0.id == "refresh-1" })
        let control = try #require(plan.steps.first { $0.action == .control("refresh-1") })
        var bake = Bake(id: "horneada", request: request, plan: plan)
        bake.controls = [ControlRecord(stepID: control.id, answer: .notYet, at: try at("2026-10-03", 9), process: .refresh(.ryeStarter),
                                       predictedMinutes: refresh.idealMinutes ?? refresh.minutes,
                                       elapsedMinutes: refresh.idealMinutes ?? refresh.minutes)]

        let learned = SpeedLearning.learn(from: bake)
        #expect(learned.starters.map(\.factor) == request.starters.map(\.factor))
        #expect(learned.yeastFactor == request.yeastFactor)
    }

    @Test("con levadura fresca, un 'todavía no' en el bloque sube yeastFactor y no toca la masa madre")
    func freshYeastNotYetRaisesYeastFactor() throws {
        let base = try request()
        let request = PlanRequest(
            recipe: base.recipe, ferment: .freshYeast, pieces: base.pieces, pieceWeight: base.pieceWeight, vessel: base.vessel, anchor: base.anchor,
            earliestStart: base.earliestStart, home: base.home, gaps: base.gaps, extraBlocked: base.extraBlocked,
            equipment: base.equipment, starters: base.starters, yeastFactor: base.yeastFactor, utcOffsets: base.utcOffsets)
        guard case .plan(let plan) = Planner.plan(request) else { throw NoPlan() }
        let bulk = try #require(plan.steps.first { $0.process == .bulk(.freshYeast) })
        let control = try #require(plan.steps.first { $0.action == .control(bulk.id) })
        var bake = Bake(id: "horneada", request: request, plan: plan)
        bake.controls = [record(control, bulk, .notYet, elapsed: bulk.idealMinutes ?? bulk.minutes, at: try at("2026-10-03", 9))]

        let learned = SpeedLearning.learn(from: bake)
        #expect(learned.yeastFactor > request.yeastFactor)
        #expect(learned.starters == request.starters)
    }
}
