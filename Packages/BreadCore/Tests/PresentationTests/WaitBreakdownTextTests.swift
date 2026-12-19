@testable import Domain
import Presentation
import RecipeCatalog
import Testing

@Suite("«¿Por qué?»: de qué salen las horas de una espera")
struct WaitBreakdownTextTests {
    /// El pan del viernes 2 de octubre con una masa madre refrescada hace `days` días y con el
    /// factor aprendido `factor`.
    private func plan(days: Int, factor: Double = 1) throws -> Plan {
        let base = try request()
        let lastRefreshed = LocalDate(iso: "2026-10-02")!.adding(days: -days)
        let jar = StarterState(id: "trigo", kind: .wheatStarter, grams: 15, hydration: 1, lastRefreshed: lastRefreshed, factor: factor)
        let request = PlanRequest(
            recipe: base.recipe, ferment: base.ferment, pieces: base.pieces, pieceWeight: base.pieceWeight, vessel: base.vessel,
            anchor: .readyBy(friday(14, 0, plusDays: 2)), earliestStart: base.earliestStart, home: base.home, gaps: base.gaps,
            extraBlocked: [], equipment: base.equipment, starters: [jar], yeastFactor: 1, utcOffsets: base.utcOffsets)
        switch Planner.plan(request) {
        case .plan(let plan): return plan
        case .noFit(let closest, _): return try #require(closest)
        }
    }

    private func step(_ plan: Plan, _ id: StepID) throws -> PlannedStep {
        try #require(plan.steps.first { $0.id == id })
    }

    @Test("el desglose suma lo que dura cada espera de fermentación entera")
    func breakdownAddsUp() throws {
        for plan in [try plan(days: 35, factor: 1.2), try plan(days: 1)] {
            let waits = plan.steps.filter { $0.breakdown != nil }
            #expect(!waits.isEmpty)
            for wait in waits {
                #expect(wait.breakdown?.totalMinutes == wait.idealMinutes, "\(wait.id)")
            }
        }
    }

    @Test("35 días en la nevera: el primer refresco dice cuántos días y cuántos refrescos, y lo que suma salir de la nevera")
    func firstRefreshAfterAMonth() throws {
        let plan = try plan(days: 35)
        let first = try step(plan, "refresh-1")
        #expect(StepText.fridgeDaysLine(first, in: plan) == "35 días en la nevera: tres refrescos")
        let lines = StepText.breakdownLines(first)
        #expect(lines.first?.hasPrefix("Refresco 1:") == true)
        #expect(lines.contains("Salir de la nevera tras 35 días: +4 h"))
        // Factor 1: nada aprendido que contar.
        #expect(!lines.contains { $0.hasPrefix("Lo aprendido") })
        let why = try #require(StepText.why(first, in: plan))
        #expect(why.hasPrefix(try #require(StepText.why(first))))
        #expect(why.contains("· 35 días en la nevera: tres refrescos"))
        // Los demás refrescos no salen de la nevera.
        #expect(StepText.fridgeDaysLine(try step(plan, "refresh-2"), in: plan) == nil)
        #expect(!StepText.breakdownLines(try step(plan, "refresh-2")).contains { $0.hasPrefix("Salir de la nevera") })
    }

    @Test("con un factor aprendido sale su línea; sin arranque en frío, no sale la de la nevera")
    func learnedLineOnlyWithFactor() throws {
        let plan = try plan(days: 35, factor: 1.2)
        let bulk = try step(plan, "bulk")
        let lines = StepText.breakdownLines(bulk)
        #expect(lines.first?.hasPrefix("Primera fermentación a 21 °C: ") == true)
        #expect(lines.contains { $0.hasPrefix("Lo aprendido de tu masa madre (×1,2): +") })
        #expect(!lines.contains { $0.hasPrefix("Salir de la nevera") })
    }

    @Test("una espera sin desglose (la nevera) solo da el porqué")
    func noBreakdownNoLines() throws {
        let fridge = makeStep("proof", .proof, .wait, minutes: 600)
        #expect(StepText.breakdownLines(fridge).isEmpty)
        #expect(StepText.why(fridge, in: makePlan([fridge])) == StepText.why(fridge))
    }
}
