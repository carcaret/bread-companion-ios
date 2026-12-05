@testable import Domain
import Foundation
import Testing

/// El recipiente de cada plan: suelto, molde u olla, con cuántas piezas caben a la vez, su peso
/// máximo por pieza y su horneado.
@Suite("Recipiente")
struct VesselTests {
    // El 2026-12-04 es viernes. Todo en hora de invierno (+1 h).
    private let offset = 3600

    private func at(_ date: LocalDate, _ hour: Int, _ minute: Int = 0) throws -> Instant {
        try instant(date, hour, minute, offset: offset)
    }

    private func wheatRequest(vessel: Vessel, pieces: Int = 2, equipment: Equipment = Equipment(pots: 1, molds: [20, 20])) throws -> PlanRequest {
        let start = try at("2026-12-04", 8)
        let wheat = try recipe("wheat")
        return PlanRequest(
            recipe: wheat, ferment: .wheatStarter, pieces: pieces, pieceWeight: 700, vessel: vessel,
            anchor: .startAt(start), earliestStart: start, home: Home(day: 22, night: 19, ovenLight: 27), gaps: [],
            extraBlocked: [], equipment: equipment,
            starters: [StarterState(id: "trigo", kind: .wheatStarter, grams: 50, hydration: 1, lastRefreshed: "2026-12-03", factor: 1)],
            yeastFactor: 1, utcOffsets: UTCOffsets(fixed: offset))
    }

    private func plan(_ request: PlanRequest) throws -> Plan? {
        let options = PlanOptions(fermentRatio: 0.2, lastRefreshInoculum: 0.2, bulkPlace: .ambient, proofPlace: .ambient, yeastBoost: false)
        return PlanBuilder.build(request, options: options, start: try at("2026-12-04", 8), resume: nil)
    }

    private func step(_ plan: Plan, _ id: String) throws -> PlannedStep {
        try #require(plan.steps.first { $0.id == id })
    }

    // MARK: - El recipiente

    @Test("peso máximo por pieza: suelto 1 kg, molde 700 g, olla 2 kg")
    func maxPieceWeight() {
        #expect(Vessel.loose.maxPieceWeight == 1000)
        #expect(Vessel.mold(cm: 20).maxPieceWeight == 700)
        #expect(Vessel.pot.maxPieceWeight == 2000)
    }

    @Test("un peso por encima del máximo baja al máximo; por debajo se queda")
    func clampedWeight() {
        #expect(Vessel.mold(cm: 20).clamped(pieceWeight: 960) == 700)
        #expect(Vessel.loose.clamped(pieceWeight: 960) == 960)
        #expect(Vessel.loose.clamped(pieceWeight: 1500) == 1000)
        #expect(Vessel.pot.clamped(pieceWeight: 2000) == 2000)
    }

    @Test("el suelto se escribe {\"type\": \"loose\"}")
    func looseFormat() throws {
        #expect(try JSONDecoder().decode(Vessel.self, from: Data(#"{"type":"loose"}"#.utf8)) == .loose)
        let all: [Vessel] = [.loose, .mold(cm: 18), .pot]
        #expect(try JSONDecoder().decode([Vessel].self, from: JSONEncoder().encode(all)) == all)
    }

    // MARK: - El equipo

    @Test("caben a la vez: sueltos los de Ajustes (2 por defecto), tantos moldes y tantas ollas como haya")
    func capacity() {
        let equipment = Equipment(pots: 1, molds: [20, 20, 20])
        #expect(equipment.loose == 2)
        #expect(equipment.capacity(for: .loose) == 2)
        #expect(equipment.capacity(for: .mold(cm: 20)) == 3)
        #expect(equipment.capacity(for: .pot) == 1)
        #expect(Equipment(pots: 0, molds: [], loose: 4).capacity(for: .loose) == 4)
    }

    @Test("un equipo guardado sin los sueltos se lee con 2")
    func legacyEquipment() throws {
        let equipment = try JSONDecoder().decode(Equipment.self, from: Data(#"{"pots":1,"molds":[20,20]}"#.utf8))
        #expect(equipment == Equipment(pots: 1, molds: [20, 20], loose: 2))
    }

    // MARK: - Lo guardado antes del recipiente

    /// Una receta tal como se guardaba con la horneada antes de poder elegir el recipiente: un
    /// recipiente fijo y el horno en el paso `bake`.
    private let legacyWheat = #"""
    {"id":"wheat","name":"Pan de trigo","hydration":0.65,"saltRatio":0.02,"extras":[],"scald":null,
     "ferments":[{"kind":"freshYeast","hydration":0,"allowed":[0.004,0.02],"preferred":[0.004,0.01]}],
     "steps":[{"step":"mix","minutes":20},{"step":"proof"},{"step":"bake","minutes":45,"ovenCelsius":[250,230]},{"step":"cool","minutes":50}],
     "pieceWeight":960,"vessel":{"type":"pot"},
     "rules":{"doughCelsius":[24,26],"refreshCelsius":null,"maxWaterCelsius":35,"fridgeProofAbove":null,"fridgeProofHours":null},
     "controls":[]}
    """#

    @Test("una receta de antes se lee con su recipiente como único y por defecto, y su horno de entonces")
    func legacyRecipe() throws {
        let recipe = try JSONDecoder().decode(Recipe.self, from: Data(legacyWheat.utf8))
        #expect(recipe.defaultVessel == .pot)
        #expect(recipe.vessels.map(\.vessel) == [.pot])
        let bake = try #require(recipe.vessels.first)
        #expect(bake.minutes == 45)
        #expect(bake.ovenCelsius == [250, 230])
        #expect(recipe.steps == [.mix(minutes: 20), .proof, .bake, .cool(minutes: 50)])
    }

    @Test("una receta de antes, guardada otra vez, se lee igual")
    func legacyRecipeRoundTrip() throws {
        let recipe = try JSONDecoder().decode(Recipe.self, from: Data(legacyWheat.utf8))
        #expect(try JSONDecoder().decode(Recipe.self, from: JSONEncoder().encode(recipe)) == recipe)
    }

    @Test("una petición de antes, sin recipiente, toma el de su receta")
    func legacyRequest() throws {
        var request = try JSONSerialization.jsonObject(with: JSONEncoder().encode(try wheatRequest(vessel: .loose))) as? [String: Any] ?? [:]
        request["vessel"] = nil
        request["recipe"] = try JSONSerialization.jsonObject(with: Data(legacyWheat.utf8))
        let decoded = try JSONDecoder().decode(PlanRequest.self, from: JSONSerialization.data(withJSONObject: request))
        #expect(decoded.vessel == .pot)
    }

    @Test("una petición guarda el recipiente elegido")
    func requestRoundTrip() throws {
        let request = try wheatRequest(vessel: .mold(cm: 20))
        #expect(try JSONDecoder().decode(PlanRequest.self, from: JSONEncoder().encode(request)) == request)
    }

    // MARK: - El horneado

    @Test("suelto, 2 piezas y caben 2: van juntas al horno, con el horneado del suelto")
    func looseTogether() throws {
        let plan = try #require(try plan(try wheatRequest(vessel: .loose)))
        let oven1 = try step(plan, "oven-1")
        let oven2 = try step(plan, "oven-2")
        #expect(oven1.start == oven2.start)
        #expect(oven1.minutes == 45)
        #expect(oven1.vessel == .loose)
        #expect(oven1.ovenStages == [
            OvenStage(minutes: 20, celsius: 250...250, cover: .steam),
            OvenStage(minutes: nil, celsius: 220...230, cover: .noSteam),
        ])
        #expect(try step(plan, "bake-2").place == .ambient)
        #expect(try step(plan, "bake-1").vessel == .loose)
    }

    @Test("suelto y caben 1: por tandas, y la que espera va a la nevera")
    func looseInBatches() throws {
        let plan = try #require(try plan(try wheatRequest(vessel: .loose, equipment: Equipment(pots: 1, molds: [], loose: 1))))
        let oven1 = try step(plan, "oven-1")
        let bake2 = try step(plan, "bake-2")
        #expect(bake2.start == oven1.start.adding(minutes: oven1.minutes + 10))
        #expect(bake2.place == .fridge)
    }

    @Test("olla: 20 min con tapa a 250 °C y sin tapa a 220–230 °C hasta los 45 min")
    func potBake() throws {
        let plan = try #require(try plan(try wheatRequest(vessel: .pot)))
        let oven = try step(plan, "oven-1")
        #expect(oven.minutes == 45)
        #expect(oven.ovenCelsius == [250, 230])
        #expect(oven.ovenStages == [
            OvenStage(minutes: 20, celsius: 250...250, cover: .lid),
            OvenStage(minutes: nil, celsius: 220...230, cover: .noLid),
        ])
        // Una olla: la segunda pieza espera en la nevera.
        #expect(try step(plan, "bake-2").place == .fridge)
    }

    @Test("trigo en molde: 230 °C bajando a 200–210 °C, 50 min, y el control de que suena hueco")
    func wheatMold() throws {
        let plan = try #require(try plan(try wheatRequest(vessel: .mold(cm: 20))))
        let oven = try step(plan, "oven-2")
        #expect(oven.minutes == 50)
        #expect(oven.ovenCelsius == [230, 210])
        let control = try step(plan, "control-oven-2")
        #expect(control.signals == ["Suena hueco al golpear la base al desmoldar"])
    }

    @Test("un recipiente que la receta no admite, o del que no hay ninguno, no da plan")
    func notAdmitted() throws {
        let rye = try recipe("rye")
        #expect(rye.vessels.map(\.vessel) == [.mold(cm: 20)])
        let base = try wheatRequest(vessel: .loose)
        let ryeLoose = PlanRequest(
            recipe: rye, ferment: .ryeStarter, pieces: 1, pieceWeight: 700, vessel: .loose, anchor: base.anchor,
            earliestStart: base.earliestStart, home: base.home, gaps: [], extraBlocked: [], equipment: base.equipment,
            starters: [StarterState(id: "centeno", kind: .ryeStarter, grams: 200, hydration: 1, lastRefreshed: "2026-12-03", factor: 1)],
            yeastFactor: 1, utcOffsets: base.utcOffsets)
        #expect(try plan(ryeLoose) == nil)
        #expect(try plan(try wheatRequest(vessel: .pot, equipment: Equipment(pots: 0, molds: [20]))) == nil)
    }
}
