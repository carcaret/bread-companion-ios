@testable import Domain
import Testing

/// La temperatura de la masa no salta a la del sitio: se acerca poco a poco, más despacio cuanta más
/// masa (ley de enfriamiento de Newton).
@Suite("Temperatura de la masa")
struct DoughTemperatureTests {
    @Test("1 kg tarda 2 h en recorrer el 63 % de la diferencia; la inercia crece con la raíz cúbica del peso")
    func inertia() {
        #expect(isClose(DoughTemperature.inertiaMinutes(grams: 1000), 120, digits: 6))
        #expect(isClose(DoughTemperature.inertiaMinutes(grams: 125), 60, digits: 6))
        #expect(isClose(DoughTemperature.inertiaMinutes(grams: 8000), 240, digits: 6))
        // Sin masa (o con un peso que no es un peso) no hay inercia que valga: la mínima.
        #expect(DoughTemperature.inertiaMinutes(grams: 0) == DoughTemperature.minimumInertiaMinutes)
        #expect(DoughTemperature.inertiaMinutes(grams: .nan) == DoughTemperature.minimumInertiaMinutes)
    }

    @Test("tras la inercia, la masa ha recorrido el 63 % del camino; tras 3 veces, el 95 %")
    func approach() {
        // De 27 °C (horno con luz) a la encimera a 21 °C: 6 °C de diferencia.
        let one = DoughTemperature.after(minutes: 120, from: 27, surroundings: 21, inertia: 120)
        #expect(isClose(one, 21 + 6 * 0.36787944, digits: 6))
        let three = DoughTemperature.after(minutes: 360, from: 27, surroundings: 21, inertia: 120)
        #expect(isClose(three, 21 + 6 * 0.04978707, digits: 6))
        // Sin tiempo no cambia; en un sitio a su misma temperatura, tampoco.
        #expect(DoughTemperature.after(minutes: 0, from: 27, surroundings: 21, inertia: 120) == 27)
        #expect(DoughTemperature.after(minutes: 90, from: 21, surroundings: 21, inertia: 120) == 21)
    }

    @Test("exp y raíz cúbica sin Foundation")
    func math() {
        #expect(isClose(expValue(0), 1, digits: 12))
        #expect(isClose(expValue(-1), 0.36787944117144233, digits: 12))
        #expect(isClose(expValue(-20), 2.061153622438558e-9, digits: 15))
        #expect(isClose(expValue(2.5), 12.182493960703473, digits: 9))
        #expect(isClose(cubeRootValue(8), 2, digits: 12))
        #expect(isClose(cubeRootValue(0.125), 0.5, digits: 12))
        #expect(isClose(cubeRootValue(2), 1.2599210498948732, digits: 12))
    }
}
