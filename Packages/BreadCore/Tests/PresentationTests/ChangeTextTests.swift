@testable import Domain
import Presentation
import Testing

@Suite("Textos de los cambios")
struct ChangeTextTests {
    private let plan = makePlan([makeStep("refresh-2", .refresh(2)), makeStep("mix", .mix), makeStep("fold-3", .fold(3))])

    @Test("una fila por cambio con el título del paso y qué cambia")
    func rows() {
        let changes = [
            PlanChange(stepID: "refresh-2", field: .start, old: "22:00", new: "07:30"),
            PlanChange(stepID: "mix", field: .grams("Levadura fresca"), old: "0 g", new: "3 g"),
            PlanChange(stepID: "refresh-2", field: .waterCelsius, old: "29 °C", new: "27 °C"),
            PlanChange(stepID: "fold-3", field: .added, old: "", new: "12:15"),
        ]
        #expect(ChangeText.rows(changes, plan: plan) == [
            ChangeText.Row(step: "Refrescar otra vez", what: "Hora", old: "22:00", new: "07:30"),
            ChangeText.Row(step: "Amasar", what: "Levadura fresca", old: "0 g", new: "3 g"),
            ChangeText.Row(step: "Refrescar otra vez", what: "Temperatura del agua", old: "29 °C", new: "27 °C"),
            ChangeText.Row(step: "Pliegue 3", what: "Paso nuevo", old: "", new: "12:15"),
        ])
    }

    @Test("los gramos de agua y su temperatura no se llaman igual")
    func waterGramsAndTemperature() {
        let rows = ChangeText.rows([
            PlanChange(stepID: "mix", field: .grams("Agua"), old: "575 g", new: "661 g"),
            PlanChange(stepID: "mix", field: .waterCelsius, old: "30 °C", new: "28 °C"),
        ], plan: plan)
        #expect(rows.map(\.what) == ["Agua", "Temperatura del agua"])
    }

    @Test("un paso que no está en el plan se nombra por su id")
    func unknownStep() {
        let rows = ChangeText.rows([PlanChange(stepID: "raro", field: .start, old: "1", new: "2")], plan: plan)
        #expect(rows.map(\.step) == ["raro"])
    }

    @Test("sin cambios, sigue el plan; con cambios, se ha cambiado")
    func summary() {
        #expect(ChangeText.summary([]) == "Sigue el plan")
        #expect(ChangeText.summary([PlanChange(stepID: "mix", field: .start, old: "1", new: "2")]) == "He cambiado el plan")
        #expect(ChangeText.rows([], plan: plan).isEmpty)
    }
}
