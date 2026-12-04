import Domain
import Presentation
import Testing

@Suite("Textos de las masas madre")
struct StarterTextTests {
    private func starter(_ id: String, _ kind: FermentKind, grams: Double = 15, refreshed: LocalDate = "2026-09-23") -> StarterState {
        StarterState(id: id, kind: kind, grams: grams, hydration: 1, lastRefreshed: refreshed, factor: 1)
    }

    @Test("«15 g en la nevera · refrescada el 23 sept», con los gramos redondeados")
    func line() {
        #expect(StarterText.line(starter("trigo", .wheatStarter)) == "15 g en la nevera · refrescada el 23 sept")
        #expect(StarterText.line(starter("centeno", .ryeStarter, grams: 9.6, refreshed: "2026-11-02")) == "10 g en la nevera · refrescada el 2 nov")
    }

    @Test("el nombre es el tipo; si hay más de una del mismo tipo, la segunda lleva un 2")
    func names() {
        let starters = [starter("trigo", .wheatStarter), starter("centeno", .ryeStarter), starter("trigo-2", .wheatStarter)]
        #expect(starters.map { StarterText.name($0, among: starters) } == ["Trigo", "Centeno", "Trigo 2"])
    }
}

@Suite("Textos de la pantalla de masas madre")
struct StartersScreenTextTests {
    @Test("el tipo: «Trigo» o «Centeno»")
    func kind() {
        #expect(StarterText.kind(.wheatStarter) == "Trigo")
        #expect(StarterText.kind(.ryeStarter) == "Centeno")
    }

    @Test("los gramos del editor: «15 g»")
    func grams() {
        #expect(StarterText.grams(15) == "15 g")
        #expect(StarterText.grams(9.6) == "10 g")
    }

    @Test("el aviso de que no se puede borrar la del pan en marcha")
    func inUse() {
        #expect(StarterText.inUseTitle == "No se puede borrar")
        #expect(StarterText.inUseMessage == "La usa el pan que tienes en marcha. Bórrala cuando lo termines.")
    }
}
