@testable import Domain
import Foundation
import Testing
@testable import RecipeCatalog

@Suite("RecipeCatalog")
struct RecipeCatalogTests {
    private func recipe(_ id: String) throws -> Recipe {
        try #require(RecipeCatalog.all().first { $0.id == id })
    }

    @Test("las dos recetas cargan") func loads() throws {
        #expect(try RecipeCatalog.all().map(\.id).sorted() == ["rye", "wheat"])
    }

    @Test("el centeno entero cuadra con la hoja: 2.200 g ± 30 con 1.065 g de harina") func ryeSheet() throws {
        let rye = try #require(RecipeCatalog.all().first { $0.id == "rye" })
        let dough = FinalDough.solve(totalFlour: 1065, hydration: rye.hydration, saltRatio: rye.saltRatio,
            parts: [Composition(flour: 160, water: 360), Composition(weight: 540, hydration: 1)])
        #expect(abs(dough.weight + 50 - 2200) < 30)   // + sirope
        #expect(dough.salt.rounded() == 22)
    }

    @Test("el trigo trae los valores de la hoja") func wheatValues() throws {
        let wheat = try recipe("wheat")
        #expect(wheat.name == "Pan de trigo")
        #expect(wheat.hydration == 0.65)
        #expect(wheat.saltRatio == 0.02)
        #expect(wheat.pieceWeight == 960)
        #expect(wheat.defaultVessel == .loose)
        #expect(wheat.extras.isEmpty)
        #expect(wheat.scald == nil)
        #expect(wheat.steps == [
            .mix(minutes: 20), .rest(minutes: 25), .bulk(folds: 4, foldEvery: 30), .shape(minutes: 30),
            .proof, .bake, .cool(minutes: 50),
        ])
        #expect(wheat.rules == QualityRules(doughCelsius: 24...26, refreshCelsius: 25...28, maxWaterCelsius: 35,
                                            fridgeProofAbove: 23, fridgeProofHours: 8...14))
    }

    @Test("los fermentos del trigo: masa madre, fermento de víspera (0,642) y levadura") func wheatFerments() throws {
        let ferments = try recipe("wheat").ferments
        #expect(ferments.map(\.kind) == [.wheatStarter, .yeastPreferment, .freshYeast])
        #expect(ferments[0] == FermentOption(kind: .wheatStarter, hydration: 1, allowed: 0.1...0.3, preferred: 0.15...0.2))
        #expect(ferments[1] == FermentOption(kind: .yeastPreferment, hydration: 0.6, allowed: 0.642...0.642, preferred: 0.642...0.642))
        #expect(ferments[2].allowed == 0.004...0.02)
        #expect(ferments[2].preferred == 0.004...0.01)
    }

    @Test("el fermento de víspera pesa (200 + 120 + 1) por cada 500 g de harina total") func prefermentWeight() throws {
        let option = try #require(recipe("wheat").ferments.first { $0.kind == .yeastPreferment })
        #expect(abs(option.allowed.lowerBound - (200 + 120 + 1) / 500) < 0.0001)
    }

    @Test("el centeno trae el escaldado, el sirope, el molde y las reglas de la hoja") func ryeValues() throws {
        let rye = try recipe("rye")
        #expect(rye.name == "Pan de centeno con escaldado")
        #expect(rye.hydration == 1.01)
        #expect(rye.saltRatio == 0.0207)
        #expect(rye.pieceWeight == 700)
        #expect(rye.defaultVessel == .mold(cm: 20))
        #expect(rye.extras == [Extra(name: "sirope", ratio: 0.047)])
        #expect(rye.scald == Scald(flourShare: 0.15, hydration: 2.25, waterCelsius: 90, minLeadMinutes: 480))
        #expect(rye.ferments == [FermentOption(kind: .ryeStarter, hydration: 1, allowed: 0.4...0.6, preferred: 0.5...0.52)])
        #expect(rye.steps == [
            .scald, .mix(minutes: 15), .rest(minutes: 15), .shape(minutes: 10), .moldProof,
            .bake, .cool(minutes: 1440),
        ])
        #expect(rye.controls.map(\.after) == [.refresh, .moldProof, .bake])
    }

    @Test("el trigo, suelto (por defecto), en molde o en olla, los tres como dice el usuario: unos 10 min a 250 °C y unos 30 a 200 °C, 40 min")
    func wheatVessels() throws {
        let wheat = try recipe("wheat")
        #expect(wheat.vessels.map(\.vessel) == [.loose, .mold(cm: 20), .pot])
        #expect(wheat.bake(in: .loose) == VesselBake(vessel: .loose, minutes: 40, stages: [
            OvenStage(minutes: 10, celsius: 250...250, cover: .steam), OvenStage(minutes: nil, celsius: 200...200, cover: .noSteam),
        ]))
        #expect(wheat.bake(in: .mold(cm: 20)) == VesselBake(vessel: .mold(cm: 20), minutes: 40, stages: [
            OvenStage(minutes: 10, celsius: 250...250, cover: nil), OvenStage(minutes: nil, celsius: 200...200, cover: nil),
        ], signals: ["Suena hueco al golpear la base al desmoldar"]))
        #expect(wheat.bake(in: .pot) == VesselBake(vessel: .pot, minutes: 40, stages: [
            OvenStage(minutes: 10, celsius: 250...250, cover: .lid), OvenStage(minutes: nil, celsius: 200...200, cover: .noLid),
        ]))
    }

    @Test("el centeno, solo en molde de 20 cm: 10 min a 250 °C y a 200 °C hasta 70 min")
    func ryeVessels() throws {
        let rye = try recipe("rye")
        #expect(rye.vessels == [VesselBake(vessel: .mold(cm: 20), minutes: 70, stages: [
            OvenStage(minutes: 10, celsius: 250...250, cover: nil), OvenStage(minutes: nil, celsius: 200...200, cover: nil),
        ])])
    }

    @Test("cada receta: su recipiente por defecto es uno de los suyos, y cada horneado cuadra (las fases con minutos caben en el total)")
    func vesselsAreValid() throws {
        for recipe in try RecipeCatalog.all() {
            #expect(recipe.bake(in: recipe.defaultVessel) != nil, "\(recipe.id)")
            for bake in recipe.vessels {
                #expect(!bake.stages.isEmpty)
                let timed = bake.stages.compactMap(\.minutes).reduce(0, +)
                #expect(timed < bake.minutes, "\(recipe.id): \(bake.vessel)")
                #expect(bake.stages.dropLast().allSatisfy { $0.minutes != nil })
            }
        }
    }

    @Test("cada horneado dice de dónde sale (fuente) y ninguno queda como propuesta: los del trigo, del usuario; el del centeno, de la conversación de la broa")
    func bakeSourcesAreNamed() throws {
        for (file, expected) in [("wheat", "El usuario (5 dic 2026)"), ("rye", "Conversación que pegó el usuario (receta de broa de Ibán Yarza)")] {
            let url = try #require(Bundle.module.url(forResource: file, withExtension: "json"))
            let json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
            let vessels = try #require(json["vessels"] as? [[String: Any]])
            for vessel in vessels {
                #expect(vessel["note"] == nil, "\(file): sigue marcado como propuesta")
                let source = try #require(vessel["source"] as? String, "\(file): sin fuente")
                #expect(source.hasPrefix(expected), "\(file): \(source)")
                #expect(!source.contains("Taller"), "\(file): los tiempos de horno no salen de las hojas del taller")
            }
        }
    }

    @Test("la masa madre de centeno se controla con sus señales: no crece mucho, se abomba, se agrieta, agujeritos y ácida")
    func ryeRefreshSignals() throws {
        let control = try #require(recipe("rye").controls.first { $0.after == .refresh })
        #expect(control.signals == ["No crece mucho", "La superficie se abomba y se agrieta", "Tiene agujeritos", "Huele claramente ácida"])
    }

    @Test("el centeno no usa la nevera para la fermentación final") func ryeNoFridge() throws {
        let rules = try recipe("rye").rules
        #expect(rules.doughCelsius == 27...30)
        #expect(rules.refreshCelsius == 25...28)
        #expect(rules.maxWaterCelsius == 40)
        #expect(rules.fridgeProofAbove == nil)
        #expect(rules.fridgeProofHours == nil)
    }

    @Test("cada receta tiene al menos un control y cada control, sus señales") func controlsAreValid() throws {
        for recipe in try RecipeCatalog.all() {
            #expect(!recipe.controls.isEmpty, "\(recipe.id) sin controles")
            for control in recipe.controls { #expect(!control.signals.isEmpty) }
        }
    }

    @Test("un control tras un paso que no es un punto conocido no se lee") func unknownControlPoint() {
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(ControlPoint.self, from: Data(#"{"after":"amasar","signals":["Lisa"]}"#.utf8))
        }
    }

    @Test("un rango se escribe como [mínimo, máximo]") func rangeFormat() throws {
        let option = try JSONDecoder().decode(FermentOption.self, from: Data(
            #"{"kind":"wheatStarter","hydration":1,"allowed":[0.1,0.3],"preferred":[0.15,0.2]}"#.utf8))
        #expect(option.allowed == 0.1...0.3)
    }

    @Test("los pasos se leen y se escriben con el formato legible") func stepFormat() throws {
        let json = #"{"step":"bulk","folds":4,"foldEvery":30}"#
        let step = try JSONDecoder().decode(StepTemplate.self, from: Data(json.utf8))
        #expect(step == .bulk(folds: 4, foldEvery: 30))
        let all: [StepTemplate] = [.scald, .mix(minutes: 1), .rest(minutes: 2), .bulk(folds: 3, foldEvery: 4),
                                   .shape(minutes: 5), .proof, .moldProof, .bake, .cool(minutes: 9)]
        let data = try JSONEncoder().encode(all)
        #expect(try JSONDecoder().decode([StepTemplate].self, from: data) == all)
    }

    @Test("un paso o un recipiente desconocido falla al leer") func unknownFails() {
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(StepTemplate.self, from: Data(#"{"step":"nope"}"#.utf8))
        }
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(Vessel.self, from: Data(#"{"type":"nope"}"#.utf8))
        }
    }
}
