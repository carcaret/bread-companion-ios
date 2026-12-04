@testable import Domain
import Presentation
import Testing

@Suite("Textos del historial")
struct HistoryTextTests {
    /// Una horneada con un refresco controlado dos veces («Todavía no» y «Sí») y su nota.
    private func bake() throws -> Bake {
        let steps = [
            makeStep("refresh-1", .refresh(1), .hands, start: friday(10, 0), minutes: 600, ideal: 600),
            makeStep("control-refresh-1", .control("refresh-1"), .control, start: friday(20, 0), minutes: 0),
            makeStep("cool", .cool, .wait, start: friday(21, 0), minutes: 60),
        ]
        var bake = Bake(id: "b", request: try request(), plan: makePlan(steps))
        bake.controls = [
            ControlRecord(stepID: "control-refresh-1", answer: .notYet, at: friday(20, 0), process: .refresh(.wheatStarter),
                          predictedMinutes: 600, elapsedMinutes: 600),
            ControlRecord(stepID: "control-refresh-1", answer: .ready, at: friday(23, 15), process: .refresh(.wheatStarter),
                          predictedMinutes: 600, elapsedMinutes: 795),
        ]
        bake.note = "\n  Quedó bien  \nMenos sal la próxima"
        return bake
    }

    @Test("por cada control respondido: su pregunta, previsto y real, y la respuesta")
    func controls() throws {
        #expect(HistoryText.controls(try bake()) == [
            HistoryText.ControlRow(step: "¿Está lista la masa madre?", times: "previsto 10 h · real 10 h", answer: "Todavía no"),
            HistoryText.ControlRow(step: "¿Está lista la masa madre?", times: "previsto 10 h · real 13 h 15 min", answer: "Sí"),
        ])
    }

    @Test("la primera línea con texto de la nota, sin espacios alrededor; sin nota o vacía, nada")
    func firstLine() {
        #expect(HistoryText.firstLine("\n  Quedó bien  \nMenos sal") == "Quedó bien")
        #expect(HistoryText.firstLine(nil) == nil)
        #expect(HistoryText.firstLine("  \n ") == nil)
    }

    @Test("la fecha es el día en que quedó listo: «2 oct»; con el año, «2 oct 2026»")
    func date() throws {
        let bake = try bake()
        #expect(HistoryText.date(bake) == "2 oct")
        #expect(HistoryText.fullDate(bake) == "2 oct 2026")
    }
}

@Suite("Textos de la pantalla del historial")
struct HistoryScreenTextTests {
    @Test("las secciones del detalle y la lista vacía")
    func labels() {
        #expect(HistoryText.noteSection == "Tu nota")
        #expect(HistoryText.controlsSection == "Previsto y real")
        #expect(HistoryText.noControls == "No respondiste ningún control.")
        #expect(HistoryText.empty == "Todavía no hay horneadas")
    }
}
