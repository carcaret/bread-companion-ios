@testable import Domain
import Foundation
import Testing

/// Cuándo está la masa en el horno con la luz (para tener el horno a su temperatura mientras tanto)
/// y a cuántos grados estuvo de media (lo que midió el termómetro).
@Suite("Estancias en el horno con luz")
struct OvenLightStayTests {
    // El 2026-10-02 es viernes. Hora de verano (+2 h).
    private let offset = 7200
    private let sleep = Gap(weekdays: everyDay, start: TimeOfDay(hour: 23, minute: 30), end: TimeOfDay(hour: 7, minute: 30))

    private func at(_ date: LocalDate, _ hour: Int, _ minute: Int = 0) throws -> Instant {
        try instant(date, hour, minute, offset: offset)
    }

    /// Trigo con masa madre en olla en una casa fría, con el bloque y la fermentación final en el
    /// horno con la luz a 27 °C (como en «Sin horno»).
    private func bake() throws -> Bake {
        let request = PlanRequest(
            recipe: try recipe("wheat"), ferment: .wheatStarter, pieces: 2, pieceWeight: 960, vessel: .pot,
            anchor: .readyBy(try at("2026-10-03", 16)), earliestStart: try at("2026-10-02", 11, 30),
            home: Home(day: 19, night: 17, ovenLight: 27), gaps: [sleep], extraBlocked: [], equipment: Equipment(pots: 1, molds: []),
            starters: [StarterState(id: "trigo", kind: .wheatStarter, grams: 15, hydration: 1, lastRefreshed: "2026-09-23", factor: 1)],
            yeastFactor: 1, utcOffsets: UTCOffsets(fixed: offset))
        let options = PlanOptions(fermentRatio: 0.2, lastRefreshInoculum: 0.2, bulkPlace: .ovenLight, proofPlace: .ovenLight,
                                  yeastBoost: false, firstRefreshInoculum: 0.2)
        let plan = try #require(PlanBuilder.build(request, options: options, start: try at("2026-10-02", 11, 30), resume: nil))
        return Bake(id: "horneada", request: request, plan: plan)
    }

    private func step(_ bake: Bake, _ id: StepID) throws -> PlannedStep {
        try #require(bake.plan.steps.first { $0.id == id })
    }

    /// La horneada seguida al pie de la letra hasta `last` (incluido): cada paso con manos marcado al
    /// acabar sus manos y cada control respondido «Sí» a su hora.
    private func followed(_ bake: Bake, through last: StepID) throws -> Bake {
        var bake = bake
        for id in bake.plan.steps.map(\.id) {
            let step = try step(bake, id)
            switch step.kind {
            case .hands: bake = BakeEngine.markDone(bake, stepID: id, at: step.start.adding(minutes: step.attendedMinutes)).0
            case .control: bake = BakeEngine.answer(bake, stepID: id, .ready, at: step.start).0
            case .wait, .oven: break
            }
            if id == last { break }
        }
        return bake
    }

    private func stay(_ bake: Bake, _ id: StepID) -> OvenLightStay? {
        BakeEngine.ovenLightStays(bake).first { $0.stepID == id }
    }

    // MARK: - Cuándo está dentro

    @Test("el bloque entra al marcar «Amasar» y, mientras está dentro, el horno tiene que estar a la temperatura del plan")
    func bulkEntersWhenMixed() throws {
        let planned = try bake()
        #expect(BakeEngine.ovenLightStays(planned).isEmpty)
        #expect(BakeEngine.ovenLightTarget(planned) == nil)
        #expect(BakeEngine.ovenLightTarget(nil) == nil)

        let mixIndex = try #require(planned.plan.steps.firstIndex { $0.id == .mix })
        let beforeMix = try followed(planned, through: planned.plan.steps[mixIndex - 1].id)
        #expect(stay(beforeMix, "bulk") == nil)

        let mixed = try followed(planned, through: "mix")
        let mix = try step(mixed, "mix")
        let marked = try #require(mixed.done["mix"])
        #expect(marked == mix.start.adding(minutes: mix.attendedMinutes))
        #expect(stay(mixed, "bulk") == OvenLightStay(stepID: "bulk", from: marked, until: nil))
        #expect(stay(mixed, "proof") == nil)
        #expect(BakeEngine.ovenLightTarget(mixed) == 27)
    }

    @Test("los pliegues no sacan el bloque; responder que está lista, sí")
    func bulkLeavesWhenReady() throws {
        let folded = try followed(try bake(), through: "fold-4")
        #expect(stay(folded, "bulk")?.until == nil)
        #expect(BakeEngine.ovenLightTarget(folded) == 27)

        let ready = try followed(try bake(), through: "control-bulk")
        let answered = try #require(ready.done["control-bulk"])
        #expect(stay(ready, "bulk")?.until == answered)
        #expect(BakeEngine.ovenLightTarget(ready) == nil)
    }

    @Test("«Sin horno» con la masa dentro la saca en ese momento")
    func withoutOvenLightTakesItOut() throws {
        let mixed = try followed(try bake(), through: "mix")
        let out = try step(mixed, "bulk").start.adding(minutes: 60)
        let (taken, _) = BakeEngine.withoutOvenLight(mixed, stepID: "bulk", wholeBake: false, at: out)
        #expect(stay(taken, "bulk")?.until == out)
        #expect(BakeEngine.ovenLightTarget(taken) == nil)
    }

    @Test("la fermentación final entra al formar y sale al sacarla a la encimera para precalentar")
    func proofFromShapeToPreheat() throws {
        let shaped = try followed(try bake(), through: "shape")
        let formed = try #require(shaped.done["shape"])
        #expect(stay(shaped, "proof") == OvenLightStay(stepID: "proof", from: formed, until: nil))
        #expect(BakeEngine.ovenLightTarget(shaped) == 27)

        let preheating = try followed(try bake(), through: "preheat")
        let takenOut = try #require(preheating.done["preheat"])
        #expect(stay(preheating, "proof")?.until == takenOut)
        #expect(BakeEngine.ovenLightTarget(preheating) == nil)
    }

    // MARK: - La media

    private func reading(_ hour: Int, _ minute: Int, _ celsius: Double) throws -> TemperatureReading {
        // El termómetro da la hora en UTC.
        let local = try at("2026-10-02", hour, minute)
        return TemperatureReading(at: Instant(secondsSinceEpoch: local.secondsSinceEpoch, utcOffsetSeconds: 0), celsius: celsius)
    }

    @Test("la media pesa cada lectura por lo que duró: la de antes de entrar desde que entra, la última hasta que sale")
    func timeWeightedMean() throws {
        let stay = OvenLightStay(stepID: "bulk", from: try at("2026-10-02", 10), until: try at("2026-10-02", 12))
        // 25 °C de 10:00 a 10:30, 27 °C de 10:30 a 11:30 y 26 °C de 11:30 a 12:00; lo de después no cuenta.
        let readings = [try reading(11, 30, 26), try reading(9, 40, 25), try reading(10, 30, 27), try reading(12, 30, 30)]
        let mean = try #require(stay.meanCelsius(readings))
        let expected: Double = (25.0 * 30 + 27.0 * 60 + 26.0 * 30) / 120
        #expect(isClose(mean, expected))
    }

    @Test("sin lectura de antes de entrar, la media empieza en la primera de dentro")
    func meanFromFirstReadingInside() throws {
        let stay = OvenLightStay(stepID: "bulk", from: try at("2026-10-02", 10), until: try at("2026-10-02", 12))
        let mean = try #require(stay.meanCelsius([try reading(11, 0, 28), try reading(11, 30, 26)]))
        #expect(isClose(mean, 27))
    }

    @Test("sin lecturas de ese rato, o con la masa aún dentro, no hay media")
    func noMean() throws {
        let from = try at("2026-10-02", 10)
        #expect(OvenLightStay(stepID: "bulk", from: from, until: try at("2026-10-02", 12)).meanCelsius([try reading(12, 30, 26)]) == nil)
        #expect(OvenLightStay(stepID: "bulk", from: from, until: try at("2026-10-02", 12)).meanCelsius([]) == nil)
        #expect(OvenLightStay(stepID: "bulk", from: from, until: nil).meanCelsius([try reading(9, 0, 26)]) == nil)
    }

    // MARK: - Lo guardado

    @Test("la media se guarda con la horneada; una horneada guardada sin medias no tiene ninguna")
    func recordsAndDecodes() throws {
        var bake = try followed(try bake(), through: "control-bulk")
        bake.recordOvenLight(26.4, for: "bulk")
        #expect(bake.ovenLightCelsius == ["bulk": 26.4])
        let decoded = try JSONDecoder().decode(Bake.self, from: JSONEncoder().encode(bake))
        #expect(decoded.ovenLightCelsius == ["bulk": 26.4])

        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(bake)) as? [String: Any])
        json["ovenLightCelsius"] = nil
        let old = try JSONDecoder().decode(Bake.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.ovenLightCelsius.isEmpty)
    }
}
