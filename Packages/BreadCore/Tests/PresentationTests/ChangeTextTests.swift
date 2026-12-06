@testable import Domain
import Presentation
import Testing

@Suite("Textos de los cambios")
struct ChangeTextTests {
    private let plan = makePlan([makeStep("refresh-2", .refresh(2)), makeStep("mix", .mix), makeStep("fold-3", .fold(3))])

    @Test("una fila por cambio con el título del paso y qué cambia")
    func rows() {
        let changes = [
            PlanChange(stepID: .refresh(2), field: .start(old: friday(22, 0), new: friday(7, 30, plusDays: 1))),
            PlanChange(stepID: .mix, field: .grams(.freshYeast, old: 0, new: 2.6)),
            PlanChange(stepID: .refresh(2), field: .waterCelsius(old: 28.6, new: 27.2)),
            PlanChange(stepID: .fold(3), field: .added(at: friday(12, 15))),
        ]
        #expect(ChangeText.rows(changes, plan: plan) == [
            ChangeText.Row(step: "Segundo refresco", what: "Hora", old: "22:00", new: "07:30"),
            ChangeText.Row(step: "Amasar", what: "Levadura fresca", old: "0 g", new: "3 g"),
            ChangeText.Row(step: "Segundo refresco", what: "Temperatura del agua", old: "29 °C", new: "27 °C"),
            ChangeText.Row(step: "Pliegue 3", what: "Paso nuevo", old: "", new: "12:15"),
        ])
    }

    @Test("los gramos de agua y su temperatura no se llaman igual")
    func waterGramsAndTemperature() {
        let rows = ChangeText.rows([
            PlanChange(stepID: .mix, field: .grams(.water, old: 575, new: 661)),
            PlanChange(stepID: .mix, field: .waterCelsius(old: 30, new: 28)),
        ], plan: plan)
        #expect(rows.map(\.what) == ["Agua", "Temperatura del agua"])
    }

    @Test("los gramos de un extra se llaman como en la receta")
    func extraGrams() {
        let rows = ChangeText.rows([PlanChange(stepID: .mix, field: .grams(.extra("sirope"), old: 40, new: 52))], plan: plan)
        #expect(rows == [ChangeText.Row(step: "Amasar", what: "sirope", old: "40 g", new: "52 g")])
    }

    @Test("un paso que no está en el plan se nombra por su id")
    func unknownStep() {
        let rows = ChangeText.rows([PlanChange(stepID: .cool, field: .start(old: friday(), new: friday(8)))], plan: plan)
        #expect(rows.map(\.step) == ["cool"])
    }

    @Test("sin cambios, sigue el plan; con cambios, se ha cambiado")
    func summary() {
        #expect(ChangeText.summary([]) == "Sigue el plan")
        #expect(ChangeText.summary([PlanChange(stepID: .mix, field: .start(old: friday(), new: friday(8)))]) == "He cambiado el plan")
        #expect(ChangeText.rows([], plan: plan).isEmpty)
    }
}
