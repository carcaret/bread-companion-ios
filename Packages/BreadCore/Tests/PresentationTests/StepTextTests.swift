@testable import Domain
import Presentation
import RecipeCatalog
import Testing

@Suite("Textos de los pasos")
struct StepTextTests {
    private func title(_ action: StepAction, _ kind: StepKind = .hands, in plan: Plan? = nil) -> String {
        let step = makeStep(anyStepID, action, kind)
        return StepText.title(step, in: plan ?? makePlan([step]))
    }

    @Test("el título de cada paso")
    func titles() {
        #expect(title(.refresh(1)) == "Refrescar la masa madre")
        #expect(title(.refresh(2)) == "Segundo refresco")
        #expect(title(.refresh(3)) == "Tercer refresco")
        #expect(title(.scald) == "Escaldar el centeno")
        #expect(title(.preferment) == "Preparar el fermento")
        #expect(title(.mix) == "Amasar")
        #expect(title(.rest, .wait) == "Reposo")
        #expect(title(.bulk, .wait) == "Primera fermentación")
        #expect(title(.fold(1)) == "Pliegue 1")
        #expect(title(.fold(4)) == "Pliegue 4")
        #expect(title(.shape) == "Formar")
        #expect(title(.proof, .wait) == "Fermentación final")
        #expect(title(.moldProof, .wait) == "Fermentación en el molde")
        #expect(title(.cool, .wait) == "Enfriar")
    }

    @Test("meter al horno lleva el número del pan solo si hay más de uno; el horno es «En el horno»")
    func bakeTitles() throws {
        let two = ovenPlan(pieces: 2)
        #expect(StepText.title(try #require(two.steps.first { $0.id == "bake-1" }), in: two) == "Meter al horno el pan 1")
        #expect(StepText.title(try #require(two.steps.first { $0.id == "bake-2" }), in: two) == "Meter al horno el pan 2")
        #expect(StepText.title(try #require(two.steps.first { $0.id == "oven-2" }), in: two) == "En el horno")
        let one = ovenPlan(pieces: 1)
        #expect(StepText.title(one.steps[0], in: one) == "Meter al horno")
        #expect(StepText.title(one.steps[1], in: one) == "En el horno")
    }

    @Test("con varios refrescos, cada uno lleva su número y su control pregunta por él; con uno solo, «Refrescar la masa madre»")
    func numberedRefreshes() {
        let steps = [
            makeStep("refresh-1", .refresh(1)), makeStep("control-refresh-1", .control("refresh-1"), .control, minutes: 0),
            makeStep("refresh-2", .refresh(2)), makeStep("control-refresh-2", .control("refresh-2"), .control, minutes: 0),
            makeStep("refresh-3", .refresh(3)), makeStep("control-refresh-3", .control("refresh-3"), .control, minutes: 0),
            makeStep("mix", .mix),
        ]
        let three = makePlan(steps)
        #expect(steps.prefix(6).map { StepText.title($0, in: three) } == [
            "Primer refresco", "¿Está listo el primer refresco?",
            "Segundo refresco", "¿Está listo el segundo refresco?",
            "Tercer refresco", "¿Está listo el tercer refresco?",
        ])
        let two = makePlan(Array(steps.prefix(4)))
        #expect(two.steps.map { StepText.title($0, in: two) } == [
            "Primer refresco", "¿Está listo el primer refresco?", "Segundo refresco", "¿Está listo el segundo refresco?",
        ])
        let one = makePlan(Array(steps.prefix(2)))
        #expect(one.steps.map { StepText.title($0, in: one) } == ["Refrescar la masa madre", "¿Está lista la masa madre?"])
    }

    @Test("el título de un control es la pregunta del paso que controla")
    func controlTitle() {
        let refresh = makeStep("refresh-1", .refresh(1))
        let control = makeStep("control-refresh-1", .control("refresh-1"), .control, minutes: 0)
        #expect(StepText.title(control, in: makePlan([refresh, control])) == "¿Está lista la masa madre?")
        #expect(StepText.title(control, in: makePlan([control])) == "Comprobar")
    }

    @Test("las líneas de una mezcla real: ingredientes y agua redondeados")
    func mixLines() throws {
        guard case .plan(let plan) = Planner.plan(try request()) else { throw Failure() }
        let mix = try #require(plan.steps.first { $0.id == "mix" })
        let lines = StepText.lines(mix)
        for ingredient in mix.ingredients where ingredient.grams.rounded() > 0 {
            let text = IngredientText.name(ingredient.kind)
            let name = text.prefix(1).lowercased() + text.dropFirst()
            #expect(lines.contains("\(Int(ingredient.grams.rounded())) g de \(name)"), "falta \(text) en \(lines)")
        }
        let water = try #require(mix.waterCelsius)
        #expect(lines.contains("Agua a \(Int(water.rounded())) °C"))
        #expect(lines.allSatisfy { !$0.contains(".") }, "sin decimales: \(lines)")
        // Los ingredientes van primero y el agua después de ellos.
        let waterIndex = try #require(lines.firstIndex { $0.hasPrefix("Agua a") })
        #expect(lines[..<waterIndex].allSatisfy { $0.contains(" g de ") })
    }

    @Test("un ingrediente con gramos sin redondear")
    func roundedIngredient() {
        let step = makeStep(anyStepID, .mix, ingredients: [Ingredient(.starter, grams: 299.6), Ingredient(.salt, grams: 0.2)])
        #expect(StepText.lines(step) == ["300 g de masa madre"])
    }

    @Test("sitio, horno y espera")
    func placeOvenWait() {
        let refresh = makeStep("refresh-1", .refresh(1), place: .ambient, water: 29.6, ideal: 195)
        #expect(StepText.lines(refresh) == ["Agua a 30 °C", "A temperatura ambiente", "Espera: 3 h 15 min"])
        #expect(StepText.lines(makeStep("bulk", .bulk, .wait, minutes: 240, place: .fridge)) == ["En la nevera", "Espera: 4 h"])
        #expect(StepText.lines(makeStep("proof", .proof, .wait, place: .ovenLight, ideal: 90))
                == ["Horno con luz", "Espera: 1 h 30 min"])
        // Si la masa salió del horno a mitad, hasta cuándo estuvo.
        #expect(StepText.lines(makeStep("bulk", .bulk, .wait, place: .ovenLight, ideal: 240), outOfOvenAt: friday(9, 45))
                == ["Horno con luz hasta las 09:45", "Espera: 4 h"])
        // Lo que marcó el termómetro de media, tras el sitio.
        #expect(StepText.lines(makeStep("bulk", .bulk, .wait, place: .ovenLight, ideal: 240), outOfOvenAt: friday(9, 45), ovenLightCelsius: 26.44)
                == ["Horno con luz hasta las 09:45", "Media en el horno: 26,4 °C", "Espera: 4 h"])
        #expect(StepText.lines(makeStep("proof", .proof, .wait, place: .ovenLight, ideal: 90), ovenLightNow: 26.75)
                == ["Horno con luz", "Ahora en el horno: 26,8 °C", "Espera: 1 h 30 min"])
        #expect(StepText.lines(makeStep("oven-1", .bake(piece: 1), .oven, minutes: 45, oven: [250, 230])) == ["250 °C → 230 °C"])
        #expect(StepText.lines(makeStep("oven-1", .bake(piece: 1), .oven, minutes: 45, oven: [240])) == ["240 °C"])
        #expect(StepText.lines(makeStep("bake-1", .bake(piece: 1), place: .fridge)) == ["Sale de la nevera"])
        #expect(StepText.lines(makeStep("bake-1", .bake(piece: 1), place: .ambient)).isEmpty)
        #expect(StepText.lines(makeStep("fold-1", .fold(1))).isEmpty)
    }

    @Test("el horno de cada recipiente, fase a fase")
    func ovenStages() {
        func lines(_ vessel: Vessel, _ minutes: Int, _ stages: [OvenStage]) -> [String] {
            StepText.lines(makeStep("oven-1", .bake(piece: 1), .oven, minutes: minutes, oven: stages.map(\.celsius.upperBound),
                                    vessel: vessel, stages: stages))
        }
        #expect(lines(.pot, 45, [OvenStage(minutes: 20, celsius: 250...250, cover: .lid),
                                 OvenStage(minutes: nil, celsius: 220...230, cover: .noLid)])
                == ["20 min a 250 °C con tapa", "Sin tapa a 220–230 °C hasta los 45 min"])
        #expect(lines(.loose, 45, [OvenStage(minutes: 20, celsius: 250...250, cover: .steam),
                                   OvenStage(minutes: nil, celsius: 220...230, cover: .noSteam)])
                == ["20 min a 250 °C con vapor", "Sin vapor a 220–230 °C hasta los 45 min"])
        #expect(lines(.mold(cm: 20), 70, [OvenStage(minutes: 10, celsius: 250...250, cover: nil),
                                          OvenStage(minutes: nil, celsius: 200...200, cover: nil)])
                == ["10 min a 250 °C", "A 200 °C hasta los 70 min"])
    }

    @Test("sacar la masa del horno con la luz para precalentarlo: qué hacer, a cuánto y cuándo se hornea")
    func preheat() {
        let step = makeStep("preheat", .preheat, minutes: 5, oven: [250])
        #expect(StepText.title(step, in: makePlan([step])) == "Saca la masa a la encimera y enciende el horno")
        #expect(StepText.lines(step) == ["Enciende el horno a 250 °C", "Se hornea dentro de 45 min"])
        #expect(StepText.why(step) == "El horno tiene que estar vacío para calentarse: mientras, la masa termina de fermentar fuera.")
        #expect(StepText.guideEntry(step) == "horno")
    }

    @Test("al meterlo al horno, cómo según el recipiente")
    func loadByVessel() {
        #expect(StepText.lines(makeStep("bake-1", .bake(piece: 1), vessel: .loose))
                == ["Echa agua en la bandeja caliente para el vapor"])
        #expect(StepText.lines(makeStep("bake-2", .bake(piece: 2), place: .fridge, vessel: .pot))
                == ["Sale de la nevera", "En la olla caliente, con la tapa"])
        #expect(StepText.lines(makeStep("bake-1", .bake(piece: 1), vessel: .mold(cm: 20))).isEmpty)
        let loose = StepText.why(makeStep(anyStepID, .bake(piece: 1), vessel: .loose))
        let pot = StepText.why(makeStep(anyStepID, .bake(piece: 1), vessel: .pot))
        #expect(loose != pot)
        #expect(loose != StepText.why(makeStep(anyStepID, .bake(piece: 1))))
    }

    @Test("cada acción tiene su porqué y el sitio cambia el de las fermentaciones")
    func why() {
        let actions: [StepAction] = [.refresh(1), .scald, .preferment, .mix, .rest, .bulk, .fold(2), .shape, .proof, .moldProof,
                                     .bake(piece: 1), .cool, .control(anyStepID)]
        let texts = actions.map { StepText.why(makeStep(anyStepID, $0)) }
        #expect(texts.allSatisfy { $0 != nil && !$0!.isEmpty })
        #expect(Set(texts.compactMap { $0 }).count == actions.count, "un porqué distinto por acción")
        #expect(StepText.why(makeStep(anyStepID, .refresh(1))) == "La masa madre necesita comer y templarse para estar en su punto al amasar.")
        #expect(StepText.why(makeStep(anyStepID, .fold(3))) == "Los pliegues dan fuerza a la masa sin amasar más.")
        #expect(StepText.why(makeStep(anyStepID, .bake(piece: 1), .oven)) != StepText.why(makeStep(anyStepID, .bake(piece: 1))))
        let fridge = StepText.why(makeStep(anyStepID, .bulk, .wait, place: .fridge))
        #expect(fridge == "En frío la masa casi no fermenta y luego guarda mejor la forma.")
        #expect(StepText.why(makeStep(anyStepID, .proof, .wait, place: .fridge)) == fridge)
        let light = StepText.why(makeStep(anyStepID, .proof, .wait, place: .ovenLight))
        #expect(light != fridge && light != StepText.why(makeStep(anyStepID, .proof, .wait)))
        // Un pan que sale de la nevera para el horno no cambia su porqué.
        #expect(StepText.why(makeStep(anyStepID, .bake(piece: 1), place: .fridge)) == StepText.why(makeStep(anyStepID, .bake(piece: 1))))
    }

    @Test("la entrada de la guía, solo donde la hay")
    func guideEntry() {
        #expect(StepText.guideEntry(makeStep(anyStepID, .refresh(1))) == "masa-madre")
        #expect(StepText.guideEntry(makeStep(anyStepID, .bulk)) == "temperatura-tiempo-fermento")
        #expect(StepText.guideEntry(makeStep(anyStepID, .bake(piece: 1), .oven)) == "horno")
        #expect(StepText.guideEntry(makeStep(anyStepID, .shape)) == nil)
        #expect(StepText.guideEntry(makeStep(anyStepID, .control(anyStepID), .control)) == nil)
    }

    private struct Failure: Error {}
}
