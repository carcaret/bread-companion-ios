import Adapters
import Application
import Domain
import Foundation
import Testing

/// El recipiente en un fichero de la versión 1, de antes de poder elegirlo: la horneada no lo trae y
/// toma el que tenía su receta (olla para el trigo, molde para el centeno).
@Suite("Recipiente en un fichero de la versión 1")
struct StoredFormatVesselTests {
    private func fixture() throws -> URL {
        try #require(Bundle.module.url(forResource: "bread-data", withExtension: "json", subdirectory: "Fixtures/v1"))
    }

    @Test("la horneada en curso y la del historial, de trigo, se leen en olla, con el horno de entonces")
    func legacyBakesArePot() async throws {
        let data = try #require(try await JSONFileBreadDataStore(file: try fixture()).load())
        let active = try #require(data.activeBake)
        #expect(active.request.vessel == .pot)
        #expect(active.request.recipe.vessels.map(\.vessel) == [.pot])
        #expect(active.request.recipe.bake(in: .pot)?.minutes == 45)
        #expect(active.request.recipe.bake(in: .pot)?.ovenCelsius == [250, 230])
        #expect(data.history.first?.request.vessel == .pot)
        // Los ajustes de entonces no tenían los panes sueltos a la vez: los de por defecto.
        #expect(data.settings.equipment.loose == 2)
    }

    @Test("al rehacerse (un «Todavía no»), el plan de la versión 1 sigue dando el mismo horno, ya en olla")
    func legacyReplan() async throws {
        let data = try #require(try await JSONFileBreadDataStore(file: try fixture()).load())
        let active = try #require(data.activeBake)
        let ovens = active.plan.steps.filter { $0.kind == .oven }
        #expect(!ovens.isEmpty)
        #expect(ovens.allSatisfy { $0.minutes == 45 && $0.ovenCelsius == [250, 230] && $0.vessel == nil })
        let control = try #require(active.plan.steps.first { $0.id == "control-refresh-1" })
        let (replanned, _) = BakeEngine.answer(active, stepID: control.id, .notYet, at: control.start.adding(minutes: 5))
        #expect(replanned.plan != active.plan)
        let newOvens = replanned.plan.steps.filter { $0.kind == .oven }
        #expect(newOvens.count == ovens.count)
        #expect(newOvens.allSatisfy { $0.minutes == 45 && $0.ovenCelsius == [250, 230] && $0.vessel == .pot })
    }
}
