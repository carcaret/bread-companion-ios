@testable import Domain
import Testing

@Suite("WaterTemperature")
struct WaterTemperatureTests {
    @Test("3 oct: 1.000 g de harina a 19 °C, 300 g de masa madre a 20 °C, 615 g de agua, masa a 25,5 °C → agua a unos 30 °C")
    func conversation() {
        let r = WaterTemperature.forDough(target: 25.5, flour: (1000, 19),
            parts: [(Composition(flour: 160.4, water: 139.6), 20)], water: 615, friction: 1)
        #expect(abs(r.celsius - 30) < 1)
        // Sin límite, la masa queda justo en la temperatura buscada.
        #expect(isClose(r.reachedDough, 25.5))
    }

    @Test("si hace falta más de 35 °C, el agua se queda en 35 y dice a qué temperatura queda la masa")
    func clamp() {
        let r = WaterTemperature.forDough(target: 28, flour: (1000, 12), parts: [], water: 650, friction: 1)
        #expect(r.celsius == 35)
        #expect(r.reachedDough < 28)
    }

    @Test("si hace falta agua por debajo de 4 °C, se queda en 4 y la masa sale más caliente de lo buscado")
    func lowerClamp() {
        let r = WaterTemperature.forDough(target: 15, flour: (1000, 30), parts: [], water: 650, friction: 1)
        #expect(r.celsius == 4)
        #expect(r.reachedDough > 15)
    }

    @Test("con maxWater de 40 el límite superior sube a 40")
    func customMax() {
        let r = WaterTemperature.forDough(target: 30, flour: (1000, 5), parts: [], water: 650, friction: 1, maxWater: 40)
        #expect(r.celsius == 40)
        #expect(r.reachedDough < 30)
        let byDefault = WaterTemperature.forDough(target: 30, flour: (1000, 5), parts: [], water: 650, friction: 1)
        #expect(byDefault.celsius == 35)
    }

    @Test("la fricción se suma a la media ponderada: sin fricción el agua tiene que ir más caliente")
    func friction() {
        let with = WaterTemperature.forDough(target: 25, flour: (1000, 20), parts: [], water: 650, friction: 1)
        let without = WaterTemperature.forDough(target: 25, flour: (1000, 20), parts: [], water: 650, friction: 0)
        #expect(without.celsius > with.celsius)
        #expect(isClose(without.reachedDough, 25))
    }
}
