import Testing
@testable import Domain

@Suite("Modelo de tiempo y temperatura")
struct FermentationModelTests {
    let start = Instant(secondsSinceEpoch: 1_800_000_000, utcOffsetSeconds: 3600)

    /// Horas que tarda con temperatura constante y `factor` 1; `nil` si pasa de 48 h.
    private func hours(
        _ process: FermentationProcess, inoculum: Double, hydration: Double, celsius: Double,
        coldStartDays: Int? = nil
    ) -> Double? {
        FermentationModel.duration(
            process, inoculum: inoculum, hydration: hydration, start: start, celsius: celsius,
            surroundings: { _ in celsius }, inertiaMinutes: 120, factor: 1, coldStartDays: coldStartDays
        ).map { Double($0) / 60 }
    }

    @Test("refresco 1:10:6 de víspera a 22 °C: 8–12 h")
    func refrescoDeVispera() throws {
        let h = try #require(hours(.refresh(.wheatStarter), inoculum: 0.1, hydration: 0.6, celsius: 22))
        #expect((8.0...12.0).contains(h))
    }

    @Test("refresco 1:1:1 a 26,5 °C: 1,5–4 h")
    func refrescoRapido() throws {
        let h = try #require(hours(.refresh(.wheatStarter), inoculum: 1, hydration: 1, celsius: 26.5))
        #expect((1.5...4.0).contains(h))
    }

    @Test("refresco firme 1:12 recién salido de la nevera (9 días) a 23 °C: 10–14 h")
    func refrescoFirmeDeLaNevera() throws {
        let h = try #require(hours(
            .refresh(.wheatStarter), inoculum: 1.0 / 12, hydration: 0.5, celsius: 23, coldStartDays: 9))
        #expect((10.0...14.0).contains(h))
    }

    @Test("masa madre de centeno 1:5 a 20,5 °C: 10–12 h")
    func centenoUnoCinco() throws {
        let h = try #require(hours(.refresh(.ryeStarter), inoculum: 0.2, hydration: 1, celsius: 20.5))
        #expect((10.0...12.0).contains(h))
    }

    @Test("bloque de trigo con 26 % de masa madre a 26,5 °C: el punto ideal llega antes de 3 h")
    func bloqueDeTrigo() throws {
        let h = try #require(hours(.bulk(.wheatStarter), inoculum: 0.26, hydration: 0.65, celsius: 26.5))
        #expect((0.0...3.0).contains(h))
    }

    @Test("fermentación final de trigo con 20 % a 26 °C: 50–80 min")
    func finalDeTrigo() throws {
        let h = try #require(hours(.finalProof(.wheatStarter), inoculum: 0.2, hydration: 0.65, celsius: 26))
        #expect((50.0 / 60...80.0 / 60).contains(h))
    }

    @Test("centeno en molde, 540 g de madre por 1.065 g de harina, a 20,5 °C: 2,5–3,2 h")
    func centenoEnMolde() throws {
        let h = try #require(hours(.moldProof(.ryeStarter), inoculum: 540.0 / 1065, hydration: 0.9, celsius: 20.5))
        #expect((2.5...3.2).contains(h))
    }

    @Test("en la nevera a 4 °C, una masa que entra a 21 °C tarda más del triple que a 21 °C")
    func neveraAvanzaPoco() throws {
        // finalProof(freshYeast) con 0,01: 0,54 × 3,1 = 1,67 h a 21 °C. En la nevera la masa se
        // enfría poco a poco, así que el principio aún avanza, pero cada vez más despacio.
        let fuera = try #require(hours(.finalProof(.freshYeast), inoculum: 0.01, hydration: 0.65, celsius: 21))
        let minutos = try #require(FermentationModel.duration(
            .finalProof(.freshYeast), inoculum: 0.01, hydration: 0.65, start: start, celsius: 21,
            surroundings: { _ in 4 }, inertiaMinutes: 120, factor: 1, coldStartDays: nil))
        #expect(Double(minutos) / 60 > 3 * fuera)
    }

    @Test("a 12 °C y a 31 °C la duración es finita; más de 48 h da nil")
    func finitaONil() throws {
        let frio = try #require(hours(.bulk(.wheatStarter), inoculum: 0.2, hydration: 0.8, celsius: 12))
        let calor = try #require(hours(.bulk(.wheatStarter), inoculum: 0.2, hydration: 0.8, celsius: 31))
        #expect(frio > calor)
        #expect(frio < 48)
    }

    @Test("al cambiar de sitio la masa se templa poco a poco: entre quedarse donde estaba y saltar de golpe")
    func cambioDeSitioGradual() throws {
        // Masa a 27 °C (horno con la luz) que sale a la encimera a 21 °C.
        func minutes(celsius: Double, surroundings: Double, inertia: Double) throws -> Int {
            try #require(FermentationModel.duration(
                .bulk(.wheatStarter), inoculum: 0.2, hydration: 0.65, start: start, celsius: celsius,
                surroundings: { _ in surroundings }, inertiaMinutes: inertia, factor: 1, coldStartDays: nil))
        }
        let warm = try minutes(celsius: 27, surroundings: 27, inertia: 120)
        let cold = try minutes(celsius: 21, surroundings: 21, inertia: 120)
        let cooling = try minutes(celsius: 27, surroundings: 21, inertia: 120)
        #expect(warm < cooling && cooling < cold)
        // Con más masa (más inercia) guarda el calor más tiempo y acaba antes.
        #expect(try minutes(celsius: 27, surroundings: 21, inertia: 240) < cooling)
        // Y al revés: una masa a 21 °C que entra en el horno con la luz no va a 27 °C desde el principio.
        let heating = try minutes(celsius: 21, surroundings: 27, inertia: 120)
        #expect(warm < heating && heating < cold)
    }

    @Test("el arranque en frío no avanza, pero la masa se va templando mientras")
    func arranqueEnFrioTempla() throws {
        // Una masa madre a 10 °C en una cocina a 24 °C: con arranque en frío, cuando empieza a avanzar
        // ya está templada, así que lo que avanza tarda menos que si empezara a 10 °C.
        let con = try #require(FermentationModel.duration(
            .refresh(.wheatStarter), inoculum: 0.1, hydration: 1, start: start, celsius: 10, surroundings: { _ in 24 },
            inertiaMinutes: 60, factor: 1, coldStartDays: 9))
        let sin = try #require(FermentationModel.duration(
            .refresh(.wheatStarter), inoculum: 0.1, hydration: 1, start: start, celsius: 10, surroundings: { _ in 24 },
            inertiaMinutes: 60, factor: 1, coldStartDays: nil))
        let frio = FermentationModel.coldStartMinutes(days: 9)
        #expect(con - frio < sin)
    }

    @Test("la duración es múltiplo de 15 min y el factor la escala")
    func pasosYFactor() throws {
        let base = try #require(FermentationModel.duration(
            .bulk(.freshYeast), inoculum: 0.01, hydration: 0.8, start: start, celsius: 24,
            surroundings: { _ in 24 }, inertiaMinutes: 120, factor: 1, coldStartDays: nil))
        let lento = try #require(FermentationModel.duration(
            .bulk(.freshYeast), inoculum: 0.01, hydration: 0.8, start: start, celsius: 24,
            surroundings: { _ in 24 }, inertiaMinutes: 120, factor: 1.5, coldStartDays: nil))
        #expect(base % 15 == 0 && lento % 15 == 0)
        #expect(lento > base)
    }

    @Test("las curvas de referencia: fermento de víspera, levadura seca y log2")
    func curvas() {
        #expect(ReferenceCurves.hoursAt21(.bulk(.yeastPreferment), inoculum: 0.3) == 3)
        #expect(isClose(ReferenceCurves.hoursAt21(.finalProof(.yeastPreferment), inoculum: 0.64), 1.05))
        #expect(isClose(ReferenceCurves.hoursAt21(.bulk(.dryYeast), inoculum: 0.0033333333333333335),
                        ReferenceCurves.hoursAt21(.bulk(.freshYeast), inoculum: 0.01)))
        #expect(isClose(ReferenceCurves.hoursAt21(.bulk(.wheatStarter), inoculum: 0.2), 5.2))
        #expect(isClose(log2Value(8), 3, digits: 9) && isClose(log2Value(0.3), -1.736965594, digits: 8))
        #expect(isClose(relativeRate(at: 22), 1.125) && relativeRate(at: 0) == 0.05 && relativeRate(at: 50) == 1.5)
    }

    @Test("la hidratación de la masa no cambia el bloque; la de la masa madre sí cambia el refresco")
    func hidratacionSoloEnElRefresco() throws {
        let seco = try #require(hours(.bulk(.wheatStarter), inoculum: 0.26, hydration: 0.65, celsius: 24))
        let humedo = try #require(hours(.bulk(.wheatStarter), inoculum: 0.26, hydration: 1, celsius: 24))
        #expect(seco == humedo)
        let firme = try #require(hours(.refresh(.wheatStarter), inoculum: 0.2, hydration: 0.6, celsius: 24))
        let liquida = try #require(hours(.refresh(.wheatStarter), inoculum: 0.2, hydration: 1, celsius: 24))
        #expect(firme > liquida)
    }

    @Test("un inóculo no finito o menor o igual que 0 da nil, y las curvas no abortan")
    func inoculoInvalido() {
        for malo in [0.0, -1, Double.nan, Double.infinity] {
            #expect(FermentationModel.duration(
                .bulk(.wheatStarter), inoculum: malo, hydration: 0.65, start: start, celsius: 21,
                surroundings: { _ in 21 }, inertiaMinutes: 120, factor: 1, coldStartDays: nil) == nil)
            #expect(ReferenceCurves.hoursAt21(.bulk(.wheatStarter), inoculum: malo).isFinite)
        }
    }

    @Test("solo la masa madre de trigo y la de centeno son masa madre")
    func starterKinds() {
        #expect(FermentKind.wheatStarter.isStarter && FermentKind.ryeStarter.isStarter)
        #expect(![FermentKind.freshYeast, .dryYeast, .yeastPreferment].contains { $0.isStarter })
    }
}
