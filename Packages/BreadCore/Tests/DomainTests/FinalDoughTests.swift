@testable import Domain
import Testing

@Suite("FinalDough")
struct FinalDoughTests {
    @Test("los 615 g del 3 de octubre: dos refrescos, 300 g de masa madre al 87 %")
    func case615() {
        let start = Composition(flour: 2.5, water: 2.5)
        let r1 = start.refreshed(flour: 60, water: 36)
        #expect(r1 == Composition(flour: 62.5, water: 38.5))
        let r2 = r1.refreshed(flour: 122, water: 122)
        #expect(abs(r2.hydration - 0.87) < 0.005)
        let dough = FinalDough.solve(parts: [r2.portion(300)], addedFlour: 1000, hydration: 0.65, saltRatio: 0.02)
        #expect(dough.addedWater.rounded() == 615)
        #expect(dough.salt.rounded() == 23)
    }

    @Test("la receta sencilla de la hoja: 500 g de harina al 65 % y 2 %")
    func simple() {
        let dough = FinalDough.solve(totalFlour: 500, hydration: 0.65, saltRatio: 0.02, parts: [])
        #expect(isClose(dough.addedWater, 325))
        #expect(isClose(dough.salt, 10))
    }

    @Test("la harina y el agua de las partes cuentan en los totales")
    func partsCount() {
        let dough = FinalDough.solve(totalFlour: 1000, hydration: 0.7, saltRatio: 0.02,
                                     parts: [Composition(weight: 200, hydration: 1)])
        #expect(isClose(dough.addedFlour, 900))
        #expect(isClose(dough.addedWater, 600))
        #expect(isClose(dough.totalWater, 700))
        #expect(isClose(dough.totalFlour, 1000))
    }

    @Test("composición: peso, hidratación, suma y porción")
    func composition() {
        let c = Composition(weight: 300, hydration: 0.5)
        #expect(isClose(c.flour, 200))
        #expect(isClose(c.water, 100))
        #expect(isClose(c.weight, 300))
        #expect(isClose(c.hydration, 0.5))
        let sum = c + Composition(flour: 10, water: 5)
        #expect(isClose(sum.flour, 210))
        #expect(isClose(sum.water, 105))
        let p = c.portion(30)
        #expect(isClose(p.flour, 20))
        #expect(isClose(p.water, 10))
        #expect(Composition(flour: 0, water: 0).hydration == 0)
        #expect(Composition(flour: 0, water: 0).portion(10) == Composition(flour: 0, water: 0))
    }

    @Test("si las partes ya aportan más agua de la objetivo, el agua añadida queda en 0")
    func negativeWater() {
        let dough = FinalDough.solve(totalFlour: 100, hydration: 0.5, saltRatio: 0.02,
                                     parts: [Composition(flour: 50, water: 80)])
        #expect(dough.addedWater == 0)
        #expect(isClose(dough.totalWater, 80))
    }

    @Test("si las partes ya aportan más harina de la objetivo, la harina añadida queda en 0")
    func negativeFlour() {
        let dough = FinalDough.solve(totalFlour: 100, hydration: 0.5, saltRatio: 0.02,
                                     parts: [Composition(flour: 150, water: 10)])
        #expect(dough.addedFlour == 0)
        #expect(isClose(dough.totalFlour, 150))
    }
}
