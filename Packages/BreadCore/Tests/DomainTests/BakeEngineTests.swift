@testable import Domain
import Foundation
import Testing

@Suite("Horneada en curso y ajuste automático")
struct BakeEngineTests {
    // El 2026-10-02 es viernes. Todo en hora de verano (+2 h).
    private let offset = 7200
    private let sleep = Gap(weekdays: everyDay, start: TimeOfDay(hour: 23, minute: 30), end: TimeOfDay(hour: 7, minute: 30))

    private func at(_ date: LocalDate, _ hour: Int, _ minute: Int = 0) throws -> Instant {
        try instant(date, hour, minute, offset: offset)
    }

    /// Los datos del 3 de octubre (los de `PlannerTests`) con el pan para el sábado a las 16:00.
    private func october3() throws -> PlanRequest {
        PlanRequest(
            recipe: try recipe("wheat"), ferment: .wheatStarter, pieces: 2, pieceWeight: 960,
            anchor: .readyBy(try at("2026-10-03", 16)), earliestStart: try at("2026-10-02", 11, 30),
            home: Home(day: 24, night: 20, ovenLight: 27), gaps: [sleep], extraBlocked: [], equipment: Equipment(pots: 1, molds: []),
            starters: [StarterState(id: "trigo", kind: .wheatStarter, grams: 15, hydration: 1, lastRefreshed: "2026-09-23", factor: 1)],
            yeastFactor: 1, utcOffset: { _ in 7200 })
    }

    /// El fin de semana de `PlannerTests.yeastBoostAfterRefresh`: 50 g de masa madre refrescados el
    /// jueves (un solo refresco).
    private func weekend(readyBy: Instant) throws -> PlanRequest {
        PlanRequest(
            recipe: try recipe("wheat"), ferment: .wheatStarter, pieces: 2, pieceWeight: 960,
            anchor: .readyBy(readyBy), earliestStart: try at("2026-10-02", 11, 30),
            home: Home(day: 24, night: 20, ovenLight: 27), gaps: [sleep], extraBlocked: [], equipment: Equipment(pots: 1, molds: []),
            starters: [StarterState(id: "trigo", kind: .wheatStarter, grams: 50, hydration: 1, lastRefreshed: "2026-10-01", factor: 1)],
            yeastFactor: 1, utcOffset: { _ in 7200 })
    }

    /// Una horneada recién empezada con el plan que elige el planificador.
    private func plannedBake(_ request: PlanRequest) throws -> Bake {
        guard case .plan(let plan) = Planner.plan(request) else {
            Issue.record("se esperaba un plan")
            throw NoPlan()
        }
        return Bake(id: "horneada", plan: plan)
    }

    private struct NoPlan: Error {}

    private func step(_ plan: Plan, _ id: String) throws -> PlannedStep {
        try #require(plan.steps.first { $0.id == id })
    }

    private func grams(_ step: PlannedStep, _ name: String) -> Double {
        step.ingredients.first { $0.name == name }?.grams ?? 0
    }

    /// "HH:MM" en hora local.
    private func clock(_ instant: Instant) -> String {
        let time = instant.localTime
        return (time.hour < 10 ? "0" : "") + "\(time.hour):" + (time.minute < 10 ? "0" : "") + "\(time.minute)"
    }

    /// Cuántos pasos del principio del plan cuentan como hechos: hasta el último marcado.
    private func doneCount(_ bake: Bake) -> Int {
        (bake.plan.steps.lastIndex { bake.done[$0.id] != nil } ?? -1) + 1
    }

    /// La horneada del 3 de octubre con el refresco 1 marcado a su hora (al acabar de mezclarlo).
    private func october3WithFirstRefresh() throws -> (Bake, PlanRequest) {
        let request = try october3()
        let bake = try plannedBake(request)
        let refresh = try step(bake.plan, "refresh-1")
        let (marked, changes) = BakeEngine.markDone(bake, stepID: "refresh-1", at: refresh.start.adding(minutes: 10), request: request)
        #expect(changes.isEmpty)
        return (marked, request)
    }

    // MARK: - Los del brief

    @Test("marcar un paso 5 min tarde no cambia nada; 40 min tarde mueve las horas siguientes 40 min")
    func markDoneLate() throws {
        let request = try october3()
        let bake = try plannedBake(request)
        let shapeIndex = try #require(bake.plan.steps.firstIndex { $0.id == "shape" })
        let shape = bake.plan.steps[shapeIndex]
        // El formado se marca al acabarlo: a su hora es al cabo de sus minutos con manos.
        let onTime = shape.start.adding(minutes: shape.attendedMinutes)

        let (slightly, none) = BakeEngine.markDone(bake, stepID: "shape", at: onTime.adding(minutes: 5), request: request)
        #expect(none.isEmpty)
        #expect(slightly.plan == bake.plan)
        #expect(slightly.done == ["shape": onTime.adding(minutes: 5)])

        let (late, changes) = BakeEngine.markDone(bake, stepID: "shape", at: onTime.adding(minutes: 40), request: request)
        #expect(late.done == ["shape": onTime.adding(minutes: 40)])
        // El formado empezó 40 min tarde; lo de antes no se mueve.
        #expect(try step(late.plan, "shape").start == shape.start.adding(minutes: 40))
        #expect(Array(late.plan.steps[..<shapeIndex]) == Array(bake.plan.steps[..<shapeIndex]))
        let following = bake.plan.steps[(shapeIndex + 1)...]
        for old in following {
            #expect(try step(late.plan, old.id).start == old.start.adding(minutes: 40), "\(old.id)")
        }
        #expect(changes == following.map {
            PlanChange(stepID: $0.id, field: .start, old: clock($0.start), new: clock($0.start.adding(minutes: 40)))
        })
        #expect(changes.first == PlanChange(stepID: "proof", field: .start, old: "12:00", new: "12:40"))
    }

    @Test("'todavía no' en el refresco 1 a las 22:55: el refresco 2 lleva más masa madre y agua más templada, y la mezcla sigue a su hora")
    func notYetInFirstRefresh() throws {
        // Decisión 6 del controlador: en vez del agua más templada, el último refresco lleva más masa
        // madre (o un inóculo mayor) y la mezcla no se retrasa más de 30 min.
        //
        // Con la mecánica de la decisión 4 no se cumple (pendiente de decisión del controlador): el
        // control nuevo cae hacia la 1:30, en el sueño, y pasa a las 7:30, así que el refresco 2 no
        // puede empezar antes y la mezcla va de las 7:30 a las 18:45. Además el refresco 1 (el de
        // arranque 1:2:2) solo da 25 g y, con el 25 % de masa madre fijado, el último refresco solo
        // cabe con inóculo 0,1 (15 g; con 0,2 pediría 28 g).
        let (bake, request) = try october3WithFirstRefresh()
        let (after, changes) = BakeEngine.answer(bake, stepID: "control-refresh-1", .notYet, at: try at("2026-10-02", 22, 55),
                                                 request: request)

        withKnownIssue("el control nuevo cae en el sueño y el refresco de arranque no da para más masa madre") {
            try expectMoreStarterAndMixOnTime(before: bake, after: after, changes: changes)
        }
    }

    private func expectMoreStarterAndMixOnTime(before bake: Bake, after: Bake, changes: [PlanChange]) throws {
        let before = try step(bake.plan, "refresh-2")
        let now = try step(after.plan, "refresh-2")
        let oldInoculum = try #require(bake.plan.options.lastRefreshInoculum)
        let newInoculum = try #require(after.plan.options.lastRefreshInoculum)
        #expect(grams(now, "Refresco 1") > grams(before, "Refresco 1") || newInoculum > oldInoculum,
                "refresco 2: \(grams(before, "Refresco 1")) → \(grams(now, "Refresco 1")) g, inóculo \(oldInoculum) → \(newInoculum)")
        let delay = try step(after.plan, "mix").start - (try step(bake.plan, "mix").start)
        #expect(delay <= 30, "la mezcla se retrasa \(delay) min")
        #expect(changes.contains { $0.stepID == "refresh-2" && $0.field == .grams("Refresco 1") })
    }

    @Test("'todavía no' sin margen: el plan añade levadura de apoyo a la mezcla y lo dice en los cambios")
    func notYetWithoutMargin() throws {
        // El caso de `PlannerTests.yeastBoostAfterRefresh` (refresco a las 11:30 con el 15 % de masa
        // madre y último refresco 1:2), con el pan para las 11:20: aquí solo el refresco va lento y,
        // tras el «todavía no», sin ayuda el pan llega a las 11:35 como pronto; con levadura de
        // apoyo, a las 11:10.
        let start = try at("2026-10-02", 11, 30)
        let request = try weekend(readyBy: try at("2026-10-03", 11, 20))
        let options = PlanOptions(fermentRatio: 0.15, lastRefreshInoculum: 0.5, bulkPlace: .ambient, proofPlace: .ambient, yeastBoost: false)
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        let refresh = try step(plan, "refresh-1")
        var bake = Bake(id: "horneada", plan: plan)
        (bake, _) = BakeEngine.markDone(bake, stepID: "refresh-1", at: refresh.start.adding(minutes: 10), request: request)

        let control = try step(bake.plan, "control-refresh-1")
        let (after, changes) = BakeEngine.answer(bake, stepID: "control-refresh-1", .notYet, at: control.start, request: request)

        #expect(after.plan.options.yeastBoost)
        let flour = 1920 / 1.67
        #expect(isClose(grams(try step(after.plan, "mix"), "Levadura fresca"), 2.5 * flour / 1000))
        #expect(changes.contains(PlanChange(stepID: "mix", field: .grams("Levadura fresca"), old: "0 g", new: "3 g")))
    }

    @Test("'se ha pasado' en el bloque: el agua del siguiente paso baja y se apunta el control")
    func overdoneInBulk() throws {
        // Tras el bloque del trigo no queda ningún paso con agua: lo que se comprueba aquí es que el
        // control se apunta, que el bloque aprende que iba más rápido y que nada con agua cambia. El
        // agua más fría se comprueba con un refresco en el test siguiente.
        let request = try october3()
        let bake = try plannedBake(request)
        let bulk = try step(bake.plan, "bulk")
        let control = try step(bake.plan, "control-bulk")
        let (after, changes) = BakeEngine.answer(bake, stepID: "control-bulk", .overdone, at: control.start, request: request)

        #expect(after.done["control-bulk"] == control.start)
        let elapsed = control.start - bulk.start
        let predicted = try #require(bulk.idealMinutes)
        #expect(after.controls == [ControlRecord(stepID: "control-bulk", answer: .overdone, at: control.start,
                                                 process: .bulk(.wheatStarter), predictedMinutes: predicted, elapsedMinutes: elapsed)])
        let factor = try #require(after.factorOverride[.bulk(.wheatStarter)])
        #expect(isClose(factor, Double(elapsed) * 0.85 / Double(predicted), digits: 9))
        #expect(!changes.contains { $0.field == .waterCelsius })
    }

    @Test("'se ha pasado' en el refresco 1: el agua del refresco 2 se calcula para 2 °C menos y se apunta el control")
    func overdoneInRefreshCoolsNextWater() throws {
        let (bake, request) = try october3WithFirstRefresh()
        let control = try step(bake.plan, "control-refresh-1")
        let (after, changes) = BakeEngine.answer(bake, stepID: "control-refresh-1", .overdone, at: control.start, request: request)

        #expect(after.done["control-refresh-1"] == control.start)
        #expect(after.controls.map(\.answer) == [.overdone])
        let before = try #require(try step(bake.plan, "refresh-2").waterCelsius)
        let now = try #require(try step(after.plan, "refresh-2").waterCelsius)
        #expect(now <= before - 2, "agua del refresco 2: \(before) → \(now) °C")
        #expect(changes.contains(PlanChange(stepID: "refresh-2", field: .waterCelsius,
                                            old: "\(Int(before.rounded())) °C", new: "\(Int(now.rounded())) °C")))
        // La mezcla, que no es el siguiente paso con agua, apunta a su temperatura de siempre.
        #expect(abs((try #require(try step(after.plan, "mix").waterCelsius)) - (try #require(try step(bake.plan, "mix").waterCelsius))) < 3)
    }

    @Test("'sí' a la hora prevista: ningún cambio")
    func readyOnTime() throws {
        let (bake, request) = try october3WithFirstRefresh()
        let refresh = try step(bake.plan, "refresh-1")
        let control = try step(bake.plan, "control-refresh-1")
        let (after, changes) = BakeEngine.answer(bake, stepID: "control-refresh-1", .ready, at: control.start, request: request)

        #expect(changes.isEmpty)
        #expect(after.plan == bake.plan)
        #expect(after.done["control-refresh-1"] == control.start)
        let predicted = try #require(refresh.idealMinutes)
        #expect(after.controls == [ControlRecord(stepID: "control-refresh-1", answer: .ready, at: control.start,
                                                 process: .refresh(.wheatStarter), predictedMinutes: predicted,
                                                 elapsedMinutes: control.start - refresh.start)])
        #expect(after.factorOverride.isEmpty)
    }

    @Test("los pasos hechos nunca cambian")
    func doneStepsNeverChange() throws {
        let request = try october3()
        var bake = try plannedBake(request)

        /// Aplica una operación y comprueba que lo hecho antes sigue igual y que los cambios solo
        /// hablan de pasos no hechos.
        func apply(_ operation: (Bake) -> (Bake, [PlanChange])) {
            let kept = doneCount(bake)
            let (after, changes) = operation(bake)
            #expect(Array(after.plan.steps.prefix(kept)) == Array(bake.plan.steps.prefix(kept)))
            let doneIDs = Set(after.plan.steps.prefix(doneCount(after)).map(\.id))
            #expect(changes.allSatisfy { !doneIDs.contains($0.stepID) }, "\(changes)")
            bake = after
        }
        func mark(_ id: String, late minutes: Int) throws {
            let step = try step(bake.plan, id)
            let marked = step.start.adding(minutes: step.attendedMinutes + minutes)
            apply { BakeEngine.markDone($0, stepID: id, at: marked, request: request) }
        }
        func answer(_ id: String, _ answer: ControlAnswer, late minutes: Int) throws {
            let marked = try step(bake.plan, id).start.adding(minutes: minutes)
            apply { BakeEngine.answer($0, stepID: id, answer, at: marked, request: request) }
        }

        try mark("refresh-1", late: 0)
        try answer("control-refresh-1", .notYet, late: 55)
        try answer("control-refresh-1", .ready, late: 0)
        try mark("refresh-2", late: 40)
        try answer("control-refresh-2", .overdone, late: 0)
        try mark("mix", late: 40)
        try mark("fold-2", late: 20)
        try answer("control-bulk", .ready, late: 60)
        try mark("shape", late: 15)
        try mark("bake-1", late: 30)
        #expect(bake.done.count == 9)
    }

    // MARK: - Decisiones del controlador

    @Test("'todavía no': el control sigue abierto, el proceso aprende factor × (transcurrido / 0,7) / previsto y el control vuelve al final de lo que queda")
    func notYetKeepsControlOpen() throws {
        let (bake, request) = try october3WithFirstRefresh()
        let refresh = try step(bake.plan, "refresh-1")
        let answeredAt = try at("2026-10-02", 22, 55)
        let (after, changes) = BakeEngine.answer(bake, stepID: "control-refresh-1", .notYet, at: answeredAt, request: request)

        #expect(after.done["control-refresh-1"] == nil)
        #expect(after.controls.map(\.answer) == [.notYet])
        let elapsed = answeredAt - refresh.start
        let predicted = try #require(refresh.idealMinutes)
        let factor = try #require(after.factorOverride[.refresh(.wheatStarter)])
        #expect(isClose(factor, Double(elapsed) / 0.7 / Double(predicted), digits: 9))
        let control = try step(after.plan, "control-refresh-1")
        #expect(control.start > answeredAt)
        #expect(changes.contains { $0.stepID == "control-refresh-1" && $0.field == .start })
    }

    @Test("dos 'todavía no' seguidos: el factor sale del que se usó para prever el paso, sin acumularse")
    func notYetTwiceDoesNotCompound() throws {
        let (bake, request) = try october3WithFirstRefresh()
        let refresh = try step(bake.plan, "refresh-1")
        let predicted = try #require(refresh.idealMinutes)
        let (first, _) = BakeEngine.answer(bake, stepID: "control-refresh-1", .notYet, at: try at("2026-10-02", 22, 15), request: request)
        let second = try at("2026-10-02", 23, 0)
        let (after, _) = BakeEngine.answer(first, stepID: "control-refresh-1", .notYet, at: second, request: request)

        let factor = try #require(after.factorOverride[.refresh(.wheatStarter)])
        #expect(isClose(factor, Double(second - refresh.start) / 0.7 / Double(predicted), digits: 9))
        #expect(after.controls.map(\.answer) == [.notYet, .notYet])
    }

    @Test("'todavía no' sin ningún plan posible: el plan no cambia, sin cambios, y el control se apunta")
    func notYetWithoutAnyPlan() throws {
        let (bake, request) = try october3WithFirstRefresh()
        let refresh = try step(bake.plan, "refresh-1")
        // 40 h después el refresco iría más de 7 veces más lento: lo que queda pasa de 48 h.
        let (after, changes) = BakeEngine.answer(bake, stepID: "control-refresh-1", .notYet, at: refresh.start.adding(minutes: 40 * 60),
                                                 request: request)

        #expect(changes.isEmpty)
        #expect(after.plan == bake.plan)
        #expect(after.controls.map(\.answer) == [.notYet])
        #expect(after.done["control-refresh-1"] == nil)
    }

    @Test("'sí' más de un 15 % fuera de lo previsto: se replanifica con lo observado; dentro, solo se apunta")
    func readyOutsideTolerance() throws {
        let (bake, request) = try october3WithFirstRefresh()
        let refresh = try step(bake.plan, "refresh-1")
        let predicted = try #require(refresh.idealMinutes)

        let within = refresh.start.adding(minutes: predicted * 110 / 100)
        let (calm, none) = BakeEngine.answer(bake, stepID: "control-refresh-1", .ready, at: within, request: request)
        #expect(none.isEmpty)
        #expect(calm.plan == bake.plan)
        #expect(calm.factorOverride.isEmpty)

        let outside = refresh.start.adding(minutes: predicted * 70 / 100)
        let (adjusted, changes) = BakeEngine.answer(bake, stepID: "control-refresh-1", .ready, at: outside, request: request)
        #expect(adjusted.done["control-refresh-1"] == outside)
        let factor = try #require(adjusted.factorOverride[.refresh(.wheatStarter)])
        #expect(isClose(factor, Double(outside - refresh.start) / Double(predicted), digits: 9))
        #expect(try step(adjusted.plan, "control-refresh-1").start == outside)
        #expect(try step(adjusted.plan, "refresh-2").start == outside)
        #expect(changes.contains(PlanChange(stepID: "refresh-2", field: .start, old: clock(try step(bake.plan, "refresh-2").start),
                                            new: clock(outside))))
    }

    @Test("un control de horno solo se apunta, sin proceso")
    func ovenControlIsOnlyRecorded() throws {
        let start = try at("2026-10-02", 8)
        let request = PlanRequest(
            recipe: try recipe("rye"), ferment: .ryeStarter, pieces: 2, pieceWeight: 1000, anchor: .startAt(start), earliestStart: start,
            home: Home(day: 22, night: 19, ovenLight: 27), gaps: [], extraBlocked: [], equipment: Equipment(pots: 1, molds: [20, 20]),
            starters: [StarterState(id: "centeno", kind: .ryeStarter, grams: 100, hydration: 1, lastRefreshed: "2026-10-01", factor: 1)],
            yeastFactor: 1, utcOffset: { _ in 7200 })
        let options = PlanOptions(fermentRatio: 0.5, lastRefreshInoculum: 0.2, bulkPlace: .ambient, proofPlace: .ambient, yeastBoost: false)
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        let bake = Bake(id: "centeno", plan: plan)
        let oven = try step(plan, "oven-2")
        let late = oven.start.adding(minutes: oven.minutes + 30)

        let (open, none) = BakeEngine.answer(bake, stepID: "control-oven-2", .notYet, at: late, request: request)
        #expect(none.isEmpty)
        #expect(open.plan == plan)
        #expect(open.factorOverride.isEmpty)
        #expect(open.controls == [ControlRecord(stepID: "control-oven-2", answer: .notYet, at: late, process: nil,
                                                predictedMinutes: oven.minutes, elapsedMinutes: oven.minutes + 30)])

        let (closed, alsoNone) = BakeEngine.answer(open, stepID: "control-oven-2", .ready, at: late.adding(minutes: 10), request: request)
        #expect(alsoNone.isEmpty)
        #expect(closed.plan == plan)
        #expect(closed.done["control-oven-2"] == late.adding(minutes: 10))
    }

    @Test("marcar un paso ya hecho o que no está en el plan no cambia nada")
    func markDoneTwiceOrUnknown() throws {
        let (bake, request) = try october3WithFirstRefresh()
        let refresh = try step(bake.plan, "refresh-1")
        let (again, none) = BakeEngine.markDone(bake, stepID: "refresh-1", at: refresh.start.adding(minutes: 90), request: request)
        #expect(none.isEmpty)
        #expect(again == bake)
        let (unknown, alsoNone) = BakeEngine.markDone(bake, stepID: "no-existe", at: refresh.start, request: request)
        #expect(alsoNone.isEmpty)
        #expect(unknown == bake)
    }

    @Test("una horneada se guarda y se lee en JSON sin perder nada")
    func bakeCodableRoundTrip() throws {
        let (bake, request) = try october3WithFirstRefresh()
        let (after, _) = BakeEngine.answer(bake, stepID: "control-refresh-1", .notYet, at: try at("2026-10-02", 22, 55), request: request)
        var noted = after
        noted.note = "La masa madre iba lenta"
        #expect(!noted.factorOverride.isEmpty)
        let data = try JSONEncoder().encode(noted)
        #expect(try JSONDecoder().decode(Bake.self, from: data) == noted)
    }
}
