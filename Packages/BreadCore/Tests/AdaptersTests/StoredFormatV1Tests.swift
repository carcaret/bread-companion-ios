import Adapters
import Application
import Domain
import Foundation
import Testing

/// Un `bread-data.json` real de la versión 1 (los datos de la demo, guardados por la app): lo que
/// tiene el iPhone del usuario. El fichero guarda los tipos del dominio tal cual, así que un campo
/// nuevo obligatorio en el modelo lo dejaría ilegible.
///
/// Si este test falla, hace falta una migración (leer la versión 1 y pasarla a la nueva), no
/// cambiar el fichero: el del iPhone no va a cambiar solo.
@Suite("Fichero de la versión 1")
struct StoredFormatV1Tests {
    private func fixture() throws -> URL {
        try #require(Bundle.module.url(forResource: "bread-data", withExtension: "json", subdirectory: "Fixtures/v1"))
    }

    @Test("un fichero de la versión 1 se sigue leyendo entero: horneada en curso, historial, masas madre y ajustes")
    func readsVersion1() async throws {
        let data = try #require(try await JSONFileBreadDataStore(file: try fixture()).load())

        let active = try #require(data.activeBake)
        #expect(active.request.recipe.id == "wheat")
        #expect(active.request.ferment == .wheatStarter)
        #expect(active.done["refresh-1"] != nil)
        #expect(!active.plan.steps.isEmpty)

        #expect(data.history.count == 1)
        #expect(data.history.first?.note == "Se aplanó al sacarla")

        #expect(data.starters.map(\.id) == ["trigo", "centeno"])
        #expect(data.starters.map(\.kind) == [.wheatStarter, .ryeStarter])
        #expect(data.starters.map(\.grams) == [15, 10])

        #expect(data.settings.gaps.contains { $0.name == "Dormir" })
        #expect(data.yeastFactor == 1)
    }

    @Test("lo leído de la versión 1 se guarda y se vuelve a leer igual")
    func roundTrip() async throws {
        let data = try #require(try await JSONFileBreadDataStore(file: try fixture()).load())
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("bread-data.json")
        let store = JSONFileBreadDataStore(file: copy)
        try await store.save(data)
        #expect(try await store.load() == data)
    }
}
