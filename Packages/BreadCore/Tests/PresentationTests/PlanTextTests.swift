@testable import Domain
import Presentation
import Testing

@Suite("Textos del plan")
struct PlanTextTests {
    private func late(_ plan: Plan, minutes: Int) -> Plan {
        var later = plan
        later.steps[later.steps.count - 1].minutes += minutes
        return later
    }

    @Test("«Listo sáb 15:55»")
    func readyLine() {
        let plan = makePlan([makeStep("cool", .cool, .wait, start: friday(15, 25, plusDays: 1), minutes: 30)])
        #expect(PlanText.readyLine(plan) == "Listo sáb 15:55")
    }

    @Test("cada conflicto con su frase")
    func noFit() throws {
        let req = try request()
        let closest = makePlan([makeStep("cool", .cool, .wait, start: friday(15, 0, plusDays: 1), minutes: 30)])
        func text(_ conflicts: [Conflict], closest: Plan? = closest) -> String { PlanText.noFit(conflicts, closest: closest, request: req) }
        #expect(text([.lateBy(minutes: 90)]) == "No llega a la hora: estaría listo el sábado 3 oct a las 15:30.")
        #expect(text([.startsBeforeEarliest]) == "Habría que empezar antes de las 11:30 del viernes 2 oct.")
        #expect(text([.handsInGap(stepID: "mix")]) == "Un paso cae en un momento en que no puedes.")
        #expect(text([.overfermentsInGap(stepID: "refresh-1")]) == "La masa madre se pasaría mientras no puedes atenderla.")
        #expect(text([.overfermentsInGap(stepID: "preferment")]) == "El fermento se pasaría mientras no puedes atenderlo.")
        #expect(text([.overfermentsInGap(stepID: "bulk")]) == "La masa se pasaría mientras no puedes atenderla.")
        #expect(text([.fermentationTooLong]) == "Con esa temperatura, una fermentación pasa de 48 h.")
        #expect(text([.notEnoughStarter]) == "No tienes masa madre suficiente para este pan.")
        #expect(text([.invalidInput]) == "Revisa los datos del plan.")
    }

    @Test("sin plan cercano, la hora tarde sale de la hora pedida; sin ella, una frase sin hora")
    func lateWithoutClosest() throws {
        let ready = try request(anchor: .readyBy(friday(14, 0, plusDays: 1)))
        #expect(PlanText.noFit([.lateBy(minutes: 60)], closest: nil, request: ready)
                == "No llega a la hora: estaría listo el sábado 3 oct a las 15:00.")
        let start = try request(anchor: .startAt(friday(12, 0)))
        #expect(PlanText.noFit([.lateBy(minutes: 60)], closest: nil, request: start) == "No llega a la hora.")
    }

    @Test("varios conflictos se juntan, sin repetir; sin ninguno, que no hay plan posible")
    func severalConflicts() throws {
        let req = try request()
        let text = PlanText.noFit([.handsInGap(stepID: "mix"), .handsInGap(stepID: "shape"), .invalidInput], closest: nil, request: req)
        #expect(text == "Un paso cae en un momento en que no puedes. Revisa los datos del plan.")
        #expect(PlanText.noFit([], closest: nil, request: req) == "No hay ningún plan posible con estos datos.")
    }

    @Test("si llega tarde, eso va primero y no se dice que habría que empezar antes (la hora de listo ya basta)")
    func lateFirst() throws {
        let req = try request()
        let closest = makePlan([makeStep("cool", .cool, .wait, start: friday(15, 0, plusDays: 1), minutes: 30)])
        let text = PlanText.noFit([.startsBeforeEarliest, .handsInGap(stepID: "mix"), .lateBy(minutes: 90)], closest: closest, request: req)
        #expect(text == "No llega a la hora: estaría listo el sábado 3 oct a las 15:30. Un paso cae en un momento en que no puedes.")
        #expect(PlanText.noFit([.startsBeforeEarliest, .handsInGap(stepID: "mix")], closest: closest, request: req)
                == "Habría que empezar antes de las 11:30 del viernes 2 oct. Un paso cae en un momento en que no puedes.")
    }

    @Test("sin masa madre de ese tipo: cuál falta y dónde añadirla")
    func missingStarter() {
        #expect(PlanText.missingStarter(.wheatStarter) == "No tienes masa madre de trigo. Añádela en Masas madre.")
        #expect(PlanText.missingStarter(.ryeStarter) == "No tienes masa madre de centeno. Añádela en Masas madre.")
    }

    @Test("a tiempo o con retraso respecto a la hora de listo con que empezó")
    func status() throws {
        guard case .plan(let plan) = Planner.plan(try request()) else { throw Failure() }
        let bake = Bake(id: "b", request: try request(), plan: plan)
        let now = plan.steps[0].start
        #expect(PlanText.status(bake, now: now) == .onTime)

        var delayed = bake
        delayed.plan = late(plan, minutes: 45)
        #expect(PlanText.status(delayed, now: now) == .late(minutes: 45))

        var small = bake
        small.plan = late(plan, minutes: 9)
        #expect(PlanText.status(small, now: now) == .onTime)
        small.plan = late(plan, minutes: 10)
        #expect(PlanText.status(small, now: now) == .late(minutes: 10))

        var earlier = bake
        earlier.plan = late(plan, minutes: -30)
        #expect(PlanText.status(earlier, now: now) == .onTime)
    }

    @Test("si ya pasó la hora de listo y quedan pasos con manos o controles, el retraso cuenta hasta ahora; con ellos hechos, no")
    func overrun() throws {
        guard case .plan(let plan) = Planner.plan(try request()) else { throw Failure() }
        let bake = Bake(id: "b", request: try request(), plan: plan)
        let after = plan.ready.adding(minutes: 25)
        #expect(PlanText.status(bake, now: after) == .late(minutes: 25))
        // Como en la app: solo se marcan los pasos con manos y los controles; las esperas y el
        // horno pasan solos con la hora.
        var finished = bake
        for step in plan.steps where step.kind == .hands || step.kind == .control { finished.done[step.id] = step.start }
        #expect(plan.steps.contains { $0.kind == .wait || $0.kind == .oven })
        #expect(PlanText.status(finished, now: after) == .onTime)
    }

    private struct Failure: Error {}
}
