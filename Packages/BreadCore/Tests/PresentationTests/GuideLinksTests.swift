@testable import Domain
import Presentation
import RecipeCatalog
import Testing

@Suite("Enlaces de los pasos a la guía")
struct GuideLinksTests {
    @Test("cada paso del trigo y del centeno apunta a una entrada que existe")
    func everyStepLinksToAnEntry() throws {
        let ids = Set(try GuideCatalog.all().map(\.id))
        var checked = 0
        for recipe in try RecipeCatalog.all() {
            for ferment in recipe.ferments {
                let base = try request()
                let req = PlanRequest(
                    recipe: recipe, ferment: ferment.kind, pieces: 1, pieceWeight: recipe.pieceWeight, vessel: recipe.defaultVessel, anchor: base.anchor,
                    earliestStart: base.earliestStart, home: base.home, gaps: base.gaps, extraBlocked: [],
                    equipment: Equipment(pots: 1, molds: [20]), starters: [
                        StarterState(id: "trigo", kind: .wheatStarter, grams: 50, hydration: 1, lastRefreshed: "2026-10-01", factor: 1),
                        StarterState(id: "centeno", kind: .ryeStarter, grams: 50, hydration: 1, lastRefreshed: "2026-10-01", factor: 1),
                    ], yeastFactor: 1, utcOffsets: base.utcOffsets)
                guard case .plan(let plan) = Planner.plan(req) else { continue }
                for step in plan.steps {
                    guard let id = StepText.guideEntry(step) else { continue }
                    #expect(ids.contains(id), "\(recipe.id) / \(ferment.kind): el paso \(step.id) apunta a «\(id)», que no existe")
                    checked += 1
                }
            }
        }
        #expect(checked > 0)
    }

    @Test("todos los ids que puede dar guideEntry existen en la guía")
    func everyPossibleIdExists() throws {
        let ids = Set(try GuideCatalog.all().map(\.id))
        let actions: [StepAction] = [.refresh(1), .scald, .preferment, .bulk, .fold(1), .proof, .moldProof, .bake(piece: 1), .cool]
        for action in actions {
            let id = try #require(StepText.guideEntry(makeStep(anyStepID, action)))
            #expect(ids.contains(id), "«\(id)» no existe")
        }
    }
}
