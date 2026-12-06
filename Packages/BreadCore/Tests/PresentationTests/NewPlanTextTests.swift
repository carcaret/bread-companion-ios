@testable import Domain
import Presentation
import RecipeCatalog
import Testing

@Suite("Textos de «Nuevo plan»")
struct NewPlanTextTests {
    private func recipe(_ id: String) throws -> Recipe {
        try #require(try RecipeCatalog.all().first { $0.id == id })
    }

    @Test("cada receta con su agua y los recipientes que admite")
    func recipeLine() throws {
        #expect(NewPlanText.recipeLine(try recipe("wheat")) == "65 % de agua · suelto, molde u olla")
        #expect(NewPlanText.recipeLine(try recipe("rye")).hasSuffix(" · molde de 20 cm"))
    }

    @Test("«Cómo lo horneas»: suelto, molde u olla, con cuántas caben a la vez y su peso máximo")
    func vesselChoice() {
        #expect(NewPlanText.vesselSection == "Cómo lo horneas")
        #expect(NewPlanText.vesselName(.loose) == "Suelto")
        #expect(NewPlanText.vesselName(.mold(cm: 20)) == "Molde")
        #expect(NewPlanText.vesselName(.pot) == "Olla")
        #expect(NewPlanText.vesselDetail(.loose, capacity: 2) == "2 a la vez · hasta 1 kg")
        #expect(NewPlanText.vesselDetail(.mold(cm: 20), capacity: 1) == "1 a la vez · hasta 700 g")
        #expect(NewPlanText.vesselDetail(.pot, capacity: 3) == "3 a la vez · hasta 2 kg")
        #expect(NewPlanText.vesselDetail(.pot, capacity: 0) == "Ninguna en Ajustes")
        #expect(NewPlanText.vesselDetail(.mold(cm: 20), capacity: 0) == "Ninguno en Ajustes")
    }

    @Test("«¿Cuándo?»: el horno con luz de este plan, si se usa y a cuánto")
    func ovenLightTexts() {
        #expect(NewPlanText.ovenLightSection == "Horno con luz")
        #expect(NewPlanText.useOvenLight == "Usar")
        #expect(NewPlanText.ovenLightTemperature == "Temperatura")
    }

    @Test("«Tu plan»: una fila por espera que va al horno con luz (encendida) y por cada una quitada (apagada)")
    func ovenLightRows() {
        let plan = makePlan([
            makeStep("refresh-1", .refresh(1), place: .ambient), makeStep("refresh-2", .refresh(2), place: .ambient),
            makeStep("mix", .mix), makeStep("bulk", .bulk, .wait, place: .ovenLight), makeStep("shape", .shape),
            makeStep("proof", .proof, .wait, place: .ambient),
        ])
        #expect(NewPlanText.ovenLightRows(plan, refused: [.proof]) == [
            NewPlanText.OvenLightRow(use: .bulk, title: "Primera fermentación", isOn: true),
            NewPlanText.OvenLightRow(use: .proof, title: "Fermentación final", isOn: false),
        ])
        // El segundo refresco, quitado, con su nombre; el primero nunca va al horno.
        #expect(NewPlanText.ovenLightRows(plan, refused: [.refresh]).map(\.title) == ["Segundo refresco", "Primera fermentación"])
        // Sin nada en el horno ni quitado, no hay filas.
        #expect(NewPlanText.ovenLightRows(makePlan([makeStep("bulk", .bulk, .wait, place: .ambient)]), refused: []).isEmpty)
    }

    @Test("el nombre de cada fermento")
    func fermentName() {
        #expect(NewPlanText.fermentName(.wheatStarter) == "Masa madre de trigo")
        #expect(NewPlanText.fermentName(.ryeStarter) == "Masa madre de centeno")
        #expect(NewPlanText.fermentName(.yeastPreferment) == "Fermento de víspera (levadura)")
        #expect(NewPlanText.fermentName(.freshYeast) == "Levadura fresca")
        #expect(NewPlanText.fermentName(.dryYeast) == "Levadura seca")
    }

    @Test("una masa madre dice cuánta tienes; si no hay, que no tienes; la levadura no dice nada")
    func fermentDetail() {
        let wheat = StarterState(id: "trigo", kind: .wheatStarter, grams: 15.4, hydration: 1, lastRefreshed: "2026-09-23", factor: 1)
        #expect(NewPlanText.fermentDetail(.wheatStarter, starters: [wheat]) == "Tienes 15 g en la nevera")
        #expect(NewPlanText.fermentDetail(.ryeStarter, starters: [wheat]) == "No tienes")
        #expect(NewPlanText.fermentDetail(.freshYeast, starters: [wheat]) == nil)
    }

    @Test("gramos y grados redondeados")
    func amounts() {
        #expect(NewPlanText.grams(1960.4) == "1.960 g")
        #expect(NewPlanText.celsius(20.6) == "21 °C")
    }

    @Test("la cabecera del plan: el pan, cuánto y cuándo está listo")
    func subtitle() throws {
        let plan = makePlan([makeStep("cool", .cool, .wait, start: friday(13, 0, plusDays: 1), minutes: 45)])
        #expect(NewPlanText.subtitle(try request(), plan: plan) == "Pan de trigo · 2 × 960 g · listo sáb 13:45")
    }

    @Test("los pasos con manos, con día y hora; los pliegues seguidos, en una fila")
    func handRows() {
        let plan = makePlan([
            makeStep("refresh-1", .refresh(1), start: friday(11, 45), minutes: 600),
            makeStep("mix", .mix, start: friday(8, 0, plusDays: 1), minutes: 20),
            makeStep("bulk", .bulk, .wait, start: friday(8, 20, plusDays: 1), minutes: 180),
            makeStep("fold-1", .fold(1), start: friday(8, 30, plusDays: 1), minutes: 5),
            makeStep("fold-2", .fold(2), start: friday(9, 0, plusDays: 1), minutes: 5),
            makeStep("fold-3", .fold(3), start: friday(9, 30, plusDays: 1), minutes: 5),
            makeStep("control-bulk", .control("bulk"), .control, start: friday(11, 0, plusDays: 1), minutes: 0),
            makeStep("shape", .shape, start: friday(11, 15, plusDays: 1), minutes: 30),
        ])
        #expect(NewPlanText.handRows(plan) == [
            NewPlanText.HandRow(id: "refresh-1", time: "Vie 11:45", title: "Refrescar la masa madre"),
            NewPlanText.HandRow(id: "mix", time: "Sáb 08:00", title: "Amasar"),
            NewPlanText.HandRow(id: "fold-1", time: "Sáb 08:30–09:30", title: "3 pliegues"),
            NewPlanText.HandRow(id: "shape", time: "Sáb 11:15", title: "Formar"),
        ])
    }

    @Test("un pliegue suelto se queda con su título")
    func singleFold() {
        let plan = makePlan([makeStep("fold-1", .fold(1), start: friday(8, 30), minutes: 5)])
        #expect(NewPlanText.handRows(plan) == [NewPlanText.HandRow(id: "fold-1", time: "Vie 08:30", title: "Pliegue 1")])
    }
}
