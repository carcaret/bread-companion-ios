import Presentation
import Testing

@Suite("Textos de Hoy")
struct TodayTextTests {
    @Test("la pastilla de la cabecera: «en hora» o el retraso con «+»")
    func status() {
        #expect(TodayText.status(.onTime) == "en hora")
        #expect(TodayText.status(.late(minutes: 25)) == "+25 min")
        #expect(TodayText.status(.late(minutes: 70)) == "+1 h 10 min")
    }

    @Test("«Sin horno»: el botón y su pregunta, cortos")
    func withoutOvenLight() {
        #expect(TodayText.withoutOvenLight == "Sin horno")
        #expect(TodayText.withoutOvenLightTitle == "¿Sin horno?")
        #expect(TodayText.withoutOvenLightThisStep == "Este paso")
        #expect(TodayText.withoutOvenLightWholeBake == "Todo el pan")
    }

    @Test("un paso marcado dice a qué hora se hizo")
    func doneAt() {
        #expect(TodayText.doneAt("07:42") == "Hecho a las 07:42")
    }

    @Test("un paso con manos que aún no toca dice a qué hora toca")
    func dueAt() {
        #expect(TodayText.dueAt("07:30") == "Toca a las 07:30")
    }

    @Test("VoiceOver dice en qué punto está un paso y si está desplegado")
    func stepValue() {
        #expect(TodayText.stepValue(TodayText.stateNow, expanded: false) == "Ahora, plegado")
        #expect(TodayText.stepValue(TodayText.stateDone, expanded: true) == "Hecho, desplegado")
    }

    @Test("«¿Por qué?» dice si está plegado o desplegado")
    func expansion() {
        #expect(TodayText.expansion(false) == "plegado")
        #expect(TodayText.expansion(true) == "desplegado")
    }

    @Test("los botones y avisos de la pantalla")
    func labels() {
        #expect(TodayText.markDone == "Hecho")
        #expect(TodayText.look == "Mirar")
        #expect(TodayText.copyForClaude == "Copiar plan para Claude")
        #expect(TodayText.copied == "Copiado")
        #expect(TodayText.finish == "Terminar")
        #expect(TodayText.save == "Guardar")
        #expect(TodayText.ok == "Vale")
        #expect(TodayText.noBake == "Todavía no hay pan en marcha")
        #expect(TodayText.startBake == "Empezar un pan")
        #expect(TodayText.newPlan == "Nuevo plan")
    }
}
