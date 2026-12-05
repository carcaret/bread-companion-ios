import Domain
import Presentation
import RecipeCatalog
import Testing

@Suite("Nombre de una horneada")
struct BakeTextTests {
    @Test("qué pan y cuánto, con olla")
    func pot() throws {
        let request = try request()
        #expect(BakeText.title(request) == "Pan de trigo con masa madre de trigo")
        #expect(BakeText.amount(request) == "2 × 960 g · olla")
    }

    @Test("con molde, su tamaño; el peso con el punto de los miles")
    func mold() throws {
        let base = try request()
        let rye = try #require(try RecipeCatalog.all().first { $0.id == "rye" })
        let request = PlanRequest(
            recipe: rye, ferment: .ryeStarter, pieces: 1, pieceWeight: 1200, vessel: .mold(cm: 20), anchor: base.anchor, earliestStart: base.earliestStart,
            home: base.home, gaps: base.gaps, extraBlocked: [], equipment: Equipment(pots: 0, molds: [20]), starters: [], yeastFactor: 1,
            utcOffsets: base.utcOffsets)
        #expect(BakeText.title(request) == "\(rye.name) con masa madre de centeno")
        #expect(BakeText.amount(request) == "1 × 1.200 g · molde de 20 cm")
    }

    @Test("suelto, «suelto»")
    func loose() throws {
        let base = try request()
        let request = PlanRequest(
            recipe: base.recipe, ferment: base.ferment, pieces: 2, pieceWeight: 960, vessel: .loose, anchor: base.anchor,
            earliestStart: base.earliestStart, home: base.home, gaps: base.gaps, extraBlocked: [], equipment: base.equipment,
            starters: base.starters, yeastFactor: 1, utcOffsets: base.utcOffsets)
        #expect(BakeText.amount(request) == "2 × 960 g · suelto")
    }

    @Test("el nombre de cada recipiente, en minúscula")
    func vesselName() {
        #expect(BakeText.vessel(.loose) == "suelto")
        #expect(BakeText.vessel(.mold(cm: 18)) == "molde de 18 cm")
        #expect(BakeText.vessel(.pot) == "olla")
    }
}
