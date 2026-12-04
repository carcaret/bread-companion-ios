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
            process, inoculum: inoculum, hydration: hydration, start: start,
            temperature: { _ in celsius }, factor: 1, coldStartDays: coldStartDays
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

    @Test("en la nevera a 4 °C, 12 h avanzan menos que 1 h a 21 °C")
    func neveraAvanzaPoco() {
        // finalProof(freshYeast) con 0,01: 0,54 × 3,1 = 1,67 h a 21 °C. Un paso a 21 °C avanza
        // 0,149; 2 h de enfriado a 12,5 °C (velocidad 0,331) otro 0,396; faltan 0,455 × 1,67 h
        // a velocidad 0,05 = 15,2 h. En total ≈ 17,5 h: más de 2 h de enfriado + 12 h a 4 °C.
        let inicio = start
        let minutos = FermentationModel.duration(
            .finalProof(.freshYeast), inoculum: 0.01, hydration: 0.65, start: inicio,
            temperature: { ($0 - inicio) < 15 ? 21 : 4 }, factor: 1, coldStartDays: nil)
        #expect(minutos == nil || minutos! > 14 * 60)
    }

    @Test("a 12 °C y a 31 °C la duración es finita; más de 48 h da nil")
    func finitaONil() throws {
        let frio = try #require(hours(.bulk(.wheatStarter), inoculum: 0.2, hydration: 0.8, celsius: 12))
        let calor = try #require(hours(.bulk(.wheatStarter), inoculum: 0.2, hydration: 0.8, celsius: 31))
        #expect(frio > calor)
        #expect(frio < 48)
    }

    @Test("al entrar en la nevera, las 2 primeras horas van a la media entre la entrada y 4 °C")
    func entradaEnLaNevera() throws {
        // Un paso a 25 °C y después nevera. La entrada es 25 °C: 2 h a la media de 14,5 °C
        // (velocidad 0,456) y el total sale en 1,75 h. Si la entrada se quedara en 21 °C (media
        // 12,5 °C) serían 2,5 h.
        let inicio = start
        let minutos = try #require(FermentationModel.duration(
            .finalProof(.freshYeast), inoculum: 0.02, hydration: 0.8, start: inicio,
            temperature: { ($0 - inicio) < 15 ? 25 : 4 }, factor: 1, coldStartDays: nil))
        #expect((1.5...2.0).contains(Double(minutos) / 60))
    }

    @Test("si empieza ya en la nevera, la temperatura de entrada es 21 °C")
    func empiezaEnLaNevera() throws {
        // 2 h a 12,5 °C y el resto a 4 °C ≈ 9,8 h.
        let h = try #require(hours(.finalProof(.freshYeast), inoculum: 0.02, hydration: 0.8, celsius: 4))
        #expect((9.0...10.7).contains(h))
    }

    @Test("la duración es múltiplo de 15 min y el factor la escala")
    func pasosYFactor() throws {
        let base = try #require(FermentationModel.duration(
            .bulk(.freshYeast), inoculum: 0.01, hydration: 0.8, start: start,
            temperature: { _ in 24 }, factor: 1, coldStartDays: nil))
        let lento = try #require(FermentationModel.duration(
            .bulk(.freshYeast), inoculum: 0.01, hydration: 0.8, start: start,
            temperature: { _ in 24 }, factor: 1.5, coldStartDays: nil))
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

    @Test("salir de la nevera y volver a entrar da otras 2 h de enfriado")
    func reentradaEnLaNevera() throws {
        // bulk(yeastPreferment) son 3 h a 21 °C. Temperatura: 21 °C el primer paso, nevera
        // hasta el minuto 255, un paso a 21 °C y otra vez nevera. Con enfriado en las dos
        // entradas acaba a las 28,25 h; si la segunda no enfriara, a las 39,5 h.
        let inicio = start
        let minutos = try #require(FermentationModel.duration(
            .bulk(.yeastPreferment), inoculum: 0.64, hydration: 0.65, start: inicio,
            temperature: { t in
                let m = t - inicio
                return m < 15 ? 21 : (m < 255 ? 4 : (m < 270 ? 21 : 4))
            }, factor: 1, coldStartDays: nil))
        #expect((28.0...28.5).contains(Double(minutos) / 60))
    }

    @Test("un inóculo no finito o menor o igual que 0 da nil, y las curvas no abortan")
    func inoculoInvalido() {
        for malo in [0.0, -1, Double.nan, Double.infinity] {
            #expect(FermentationModel.duration(
                .bulk(.wheatStarter), inoculum: malo, hydration: 0.65, start: start,
                temperature: { _ in 21 }, factor: 1, coldStartDays: nil) == nil)
            #expect(ReferenceCurves.hoursAt21(.bulk(.wheatStarter), inoculum: malo).isFinite)
        }
    }

    @Test("solo la masa madre de trigo y la de centeno son masa madre")
    func starterKinds() {
        #expect(FermentKind.wheatStarter.isStarter && FermentKind.ryeStarter.isStarter)
        #expect(![FermentKind.freshYeast, .dryYeast, .yeastPreferment].contains { $0.isStarter })
    }
}
