@testable import Domain
import Presentation
import Testing

@Suite("Textos de los ingredientes")
struct IngredientTextTests {
    @Test("cada ingrediente con su nombre; un extra, con el de la receta")
    func names() {
        let names: [(IngredientKind, String)] = [
            (.starter, "Masa madre"), (.refresh(1), "Refresco 1"), (.refresh(2), "Refresco 2"), (.flour, "Harina"),
            (.water, "Agua"), (.salt, "Sal"), (.preferment, "Fermento"), (.freshYeast, "Levadura fresca"),
            (.dryYeast, "Levadura seca"), (.scald, "Escaldado"), (.extra("sirope"), "sirope"),
        ]
        for (kind, name) in names { #expect(IngredientText.name(kind) == name) }
    }
}
