@testable import Domain
import Foundation
import Testing

/// Los ingredientes de un paso: qué son, sin texto de pantalla (lo pone `Presentation`). Los planes
/// guardados antes los traen por su nombre en español y se siguen leyendo.
@Suite("Ingredientes")
struct IngredientTests {
    @Test("se guarda qué ingrediente es y se lee igual")
    func roundTrip() throws {
        let ingredients: [Ingredient] = [
            Ingredient(.starter, grams: 5), Ingredient(.refresh(1), grams: 85), Ingredient(.flour, grams: 500),
            Ingredient(.water, grams: 350), Ingredient(.salt, grams: 10), Ingredient(.preferment, grams: 300),
            Ingredient(.freshYeast, grams: 2), Ingredient(.dryYeast, grams: 0.7), Ingredient(.scald, grams: 520),
            Ingredient(.extra("sirope"), grams: 50),
        ]
        let decoded = try JSONDecoder().decode([Ingredient].self, from: try JSONEncoder().encode(ingredients))
        #expect(decoded == ingredients)
    }

    @Test("un ingrediente guardado por su nombre (planes de antes) se lee como el que es")
    func legacyNames() throws {
        let cases: [(String, IngredientKind)] = [
            ("Masa madre", .starter), ("Refresco 1", .refresh(1)), ("Refresco 2", .refresh(2)), ("Harina", .flour),
            ("Agua", .water), ("Sal", .salt), ("Fermento", .preferment), ("Levadura fresca", .freshYeast),
            ("Levadura seca", .dryYeast), ("Escaldado", .scald), ("sirope", .extra("sirope")),
        ]
        for (name, kind) in cases {
            let json = #"{"name":"\#(name)","grams":12.5}"#
            #expect(try JSONDecoder().decode(Ingredient.self, from: Data(json.utf8)) == Ingredient(kind, grams: 12.5), "\(name)")
        }
    }
}
