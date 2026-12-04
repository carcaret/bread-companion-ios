@testable import Domain
import Presentation
import Testing

@Suite("Textos de los controles")
struct ControlTextTests {
    @Test("la pregunta según el paso controlado")
    func titles() {
        #expect(ControlText.title(controlling: makeStep("refresh-1", .refresh(1))) == "¿Está lista la masa madre?")
        #expect(ControlText.title(controlling: makeStep("refresh-2", .refresh(2))) == "¿Está lista la masa madre?")
        #expect(ControlText.title(controlling: makeStep("preferment", .preferment)) == "¿Está listo el fermento?")
        #expect(ControlText.title(controlling: makeStep("bulk", .bulk, .wait)) == "¿Ha terminado la primera fermentación?")
        #expect(ControlText.title(controlling: makeStep("proof", .proof, .wait)) == "¿Está lista para el horno?")
        #expect(ControlText.title(controlling: makeStep("moldProof", .moldProof, .wait)) == "¿Ha llegado casi al borde?")
        #expect(ControlText.title(controlling: makeStep("oven-1", .bake(piece: 1), .oven)) == "¿Está hecho?")
    }

    @Test("las respuestas y la pista de «Se ha pasado»")
    func answers() {
        #expect(ControlText.answerLabel(.ready) == "Sí")
        #expect(ControlText.answerLabel(.notYet) == "Todavía no")
        #expect(ControlText.answerLabel(.overdone) == "Se ha pasado")
        #expect(ControlText.answerHint(.overdone) == "hundida o arrugada")
        #expect(ControlText.answerHint(.ready) == nil)
        #expect(ControlText.answerHint(.notYet) == nil)
    }
}
