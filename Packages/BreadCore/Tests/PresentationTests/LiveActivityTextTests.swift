import Domain
import Presentation
import Testing

@Suite("Textos de la actividad en directo")
struct LiveActivityTextTests {
    @Test("la hora de listo, con el día corto")
    func ready() {
        #expect(LiveActivityText.ready(friday(15, 40)) == "Listo vie 15:40")
    }

    @Test("el siguiente paso con su hora; sin siguiente, que solo falta el horno")
    func next() {
        #expect(LiveActivityText.next("Pliegue 1", at: friday(22, 15)) == "Pliegue 1 · 22:15")
        #expect(LiveActivityText.nothingLeft == "Solo falta el horno")
    }

    @Test("lo que sale cuando ya es la hora del paso")
    func now() {
        #expect(LiveActivityText.now == "Ahora")
    }
}
