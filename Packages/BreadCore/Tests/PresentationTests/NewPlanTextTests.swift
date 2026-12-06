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

    @Test("«Tu plan»: una fila por cada fermentación que puede ir al horno con luz, encendida si va")
    func ovenLightRows() {
        let plan = makePlan([
            makeStep("refresh-1", .refresh(1), place: .ambient), makeStep("refresh-2", .refresh(2), place: .ambient),
            makeStep("mix", .mix), makeStep("bulk", .bulk, .wait, place: .ovenLight), makeStep("shape", .shape),
            makeStep("proof", .proof, .wait, place: .fridge),
        ])
        #expect(NewPlanText.ovenLightRows(plan, warms: true) == [
            NewPlanText.OvenLightRow(use: .refresh, title: "Segundo refresco", isOn: false),
            NewPlanText.OvenLightRow(use: .bulk, title: "Primera fermentación", isOn: true),
            NewPlanText.OvenLightRow(use: .proof, title: "Fermentación final", isOn: false),
        ])
        // Si el horno con luz no calienta (o no se usa), no hay filas.
        #expect(NewPlanText.ovenLightRows(plan, warms: false).isEmpty)
        // Con un solo refresco (el de víspera), no hay fila de refresco: ese nunca va al horno.
        let single = makePlan([makeStep("refresh-1", .refresh(1), place: .ambient), makeStep("bulk", .bulk, .wait, place: .ambient)])
        #expect(NewPlanText.ovenLightRows(single, warms: true).map(\.use) == [.bulk])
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

    @Test("la lista del plan: todos los pasos con día y hora; las fermentaciones, con cuánto duran y dónde; los pliegues seguidos, en una fila")
    func planRows() {
        let plan = makePlan([
            makeStep("refresh-1", .refresh(1), start: friday(11, 45), minutes: 600, place: .ambient, ideal: 570),
            makeStep("control-refresh-1", .control("refresh-1"), .control, start: friday(21, 15), minutes: 0),
            makeStep("mix", .mix, start: friday(8, 0, plusDays: 1), minutes: 20),
            makeStep("rest", .rest, .wait, start: friday(8, 20, plusDays: 1), minutes: 30, place: .ambient),
            makeStep("bulk", .bulk, .wait, start: friday(8, 50, plusDays: 1), minutes: 190, place: .ovenLight, ideal: 180),
            makeStep("fold-1", .fold(1), start: friday(9, 0, plusDays: 1), minutes: 5),
            makeStep("fold-2", .fold(2), start: friday(9, 30, plusDays: 1), minutes: 5),
            makeStep("control-bulk", .control("bulk"), .control, start: friday(11, 50, plusDays: 1), minutes: 0),
            makeStep("shape", .shape, start: friday(12, 0, plusDays: 1), minutes: 20),
            makeStep("proof", .proof, .wait, start: friday(12, 20, plusDays: 1), minutes: 120, place: .fridge, ideal: 120),
            makeStep("bake-1", .bake(piece: 1), start: friday(14, 20, plusDays: 1), minutes: 5),
            makeStep("bake-2", .bake(piece: 2), start: friday(14, 25, plusDays: 1), minutes: 5),
            makeStep("oven-1", .bake(piece: 1), .oven, start: friday(14, 30, plusDays: 1), minutes: 40),
            makeStep("oven-2", .bake(piece: 2), .oven, start: friday(14, 30, plusDays: 1), minutes: 40),
            makeStep("cool", .cool, .wait, start: friday(15, 10, plusDays: 1), minutes: 60, place: .ambient),
        ])
        #expect(NewPlanText.planRows(plan) == [
            NewPlanText.PlanRow(id: "refresh-1", time: "Vie 11:45", title: "Refrescar la masa madre",
                                detail: "9 h 30 min a temperatura ambiente"),
            NewPlanText.PlanRow(id: "mix", time: "Sáb 08:00", title: "Amasar", detail: nil),
            NewPlanText.PlanRow(id: "rest", time: "Sáb 08:20", title: "Reposo", detail: "30 min"),
            NewPlanText.PlanRow(id: "bulk", time: "Sáb 08:50", title: "Primera fermentación", detail: "3 h en el horno con luz"),
            NewPlanText.PlanRow(id: "fold-1", time: "Sáb 09:00–09:30", title: "2 pliegues", detail: nil),
            NewPlanText.PlanRow(id: "shape", time: "Sáb 12:00", title: "Formar", detail: nil),
            NewPlanText.PlanRow(id: "proof", time: "Sáb 12:20", title: "Fermentación final", detail: "2 h en la nevera"),
            NewPlanText.PlanRow(id: "bake-1", time: "Sáb 14:20", title: "Meter al horno los 2 panes", detail: "40 min en el horno"),
            NewPlanText.PlanRow(id: "cool", time: "Sáb 15:10", title: "Enfriar", detail: "1 h"),
        ])
    }

    @Test("la fermentación final en el horno con luz dice cuánto está dentro y cuánto fuera, mientras se calienta el horno")
    func proofInOvenLight() {
        let plan = makePlan([
            makeStep("proof", .proof, .wait, start: friday(11, 20), minutes: 75, place: .ovenLight, ideal: 75),
            makeStep("preheat", .preheat, start: friday(11, 50), minutes: 5),
        ])
        #expect(NewPlanText.planRows(plan).map(\.detail) == ["30 min en el horno con luz y 45 min fuera", nil])
    }

    @Test("los panes que caben juntos van en una fila; los de la tanda siguiente, en otra")
    func bakeBatches() {
        var steps: [PlannedStep] = []
        for piece in 1...3 {
            let batchStart = piece <= 2 ? friday(14, 0) : friday(15, 0)
            steps.append(makeStep(.bake(piece: piece), .bake(piece: piece), start: batchStart.adding(minutes: piece <= 2 ? (piece - 1) * 5 : 0),
                                  minutes: 5))
            steps.append(makeStep(.oven(piece: piece), .bake(piece: piece), .oven, start: piece <= 2 ? friday(14, 10) : friday(15, 5),
                                  minutes: 40))
        }
        #expect(NewPlanText.planRows(makePlan(steps)).map(\.title) == ["Meter al horno los panes 1 y 2", "Meter al horno el pan 3"])
        let single = makePlan([makeStep(.bake(piece: 1), .bake(piece: 1), start: friday(14, 0), minutes: 5),
                               makeStep(.oven(piece: 1), .bake(piece: 1), .oven, start: friday(14, 5), minutes: 40)])
        #expect(NewPlanText.planRows(single).map(\.title) == ["Meter al horno"])
    }

    @Test("un pliegue suelto se queda con su título")
    func singleFold() {
        let plan = makePlan([makeStep("fold-1", .fold(1), start: friday(8, 30), minutes: 5)])
        #expect(NewPlanText.planRows(plan) == [NewPlanText.PlanRow(id: "fold-1", time: "Vie 08:30", title: "Pliegue 1", detail: nil)])
    }
}
