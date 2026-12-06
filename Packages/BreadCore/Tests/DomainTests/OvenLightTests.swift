@testable import Domain
import Foundation
import Testing

/// El horno apagado con la luz encendida: para el segundo refresco (y los siguientes del mismo
/// día), el bloque y la fermentación final; nunca para el primer refresco; nada dentro mientras se
/// precalienta o se hornea; y nada si el plan dice que no se puede usar.
@Suite("Horno con la luz")
struct OvenLightTests {
    // El 2026-10-02 es viernes. Hora de verano (+2 h).
    private let offset = 7200
    private let sleep = Gap(weekdays: everyDay, start: TimeOfDay(hour: 23, minute: 30), end: TimeOfDay(hour: 7, minute: 30))

    private func at(_ date: LocalDate, _ hour: Int, _ minute: Int = 0) throws -> Instant {
        try instant(date, hour, minute, offset: offset)
    }

    /// Trigo con masa madre en olla, 2 × 960 g. `lastRefreshed` el 23 de septiembre: 9 días en la
    /// nevera, dos refrescos (el de arranque, de víspera, y el del mismo día); el 1 de octubre, uno.
    private func request(
        home: Home, lastRefreshed: LocalDate = "2026-09-23", grams: Double = 15, anchor: Anchor? = nil,
        ovenLightAllowed: Bool = true, pots: Int = 1, gaps: [Gap]? = nil, forced: Set<OvenLightUse> = []
    ) throws -> PlanRequest {
        PlanRequest(
            recipe: try recipe("wheat"), ferment: .wheatStarter, pieces: 2, pieceWeight: 960, vessel: .pot,
            anchor: try anchor ?? .readyBy(at("2026-10-03", 16)), earliestStart: try at("2026-10-02", 11, 30),
            home: home, gaps: gaps ?? [sleep], extraBlocked: [], equipment: Equipment(pots: pots, molds: []),
            starters: [StarterState(id: "trigo", kind: .wheatStarter, grams: grams, hydration: 1, lastRefreshed: lastRefreshed, factor: 1)],
            yeastFactor: 1, utcOffsets: UTCOffsets(fixed: offset), ovenLightAllowed: ovenLightAllowed,
            ovenLightForced: forced)
    }

    private func options(refreshPlace: Place = .ambient, proofPlace: Place = .ambient, bulkPlace: Place = .ambient) -> PlanOptions {
        PlanOptions(fermentRatio: 0.2, lastRefreshInoculum: 0.2, bulkPlace: bulkPlace, proofPlace: proofPlace, yeastBoost: false,
                    firstRefreshInoculum: 0.2, refreshPlace: refreshPlace)
    }

    private func chosen(_ result: PlanResult) throws -> Plan {
        switch result {
        case .plan(let plan): return plan
        case .noFit(let closest, _): return try #require(closest)
        }
    }

    private func step(_ plan: Plan, _ id: StepID) throws -> PlannedStep {
        try #require(plan.steps.first { $0.id == id })
    }

    /// Lo que está en el horno con la luz, de cuándo a cuándo: los refrescos y el bloque, su espera
    /// entera; la fermentación final, hasta que sale a la encimera para precalentar.
    private func ovenLightSpans(_ plan: Plan) -> [(id: StepID, from: Instant, to: Instant)] {
        let takeOut = plan.steps.first { $0.action == .preheat }
        return plan.steps.filter { $0.place == .ovenLight && ($0.kind == .wait || isRefresh($0)) }.map { step in
            var end = step.start.adding(minutes: step.minutes)
            if step.action == .proof || step.action == .moldProof, let takeOut { end = takeOut.start }
            return (step.id, step.start, end)
        }
    }

    private func isRefresh(_ step: PlannedStep) -> Bool {
        if case .refresh = step.action { true } else { false }
    }

    // MARK: - Refrescos

    @Test("el segundo refresco puede ir al horno con la luz; el primero, el de víspera, siempre fuera")
    func secondRefreshInOven() throws {
        let start = try at("2026-10-02", 11, 30)
        let request = try request(home: Home(day: 19, night: 17, ovenLight: 27))
        let plan = try #require(PlanBuilder.build(request, options: options(refreshPlace: .ovenLight), start: start, resume: nil))
        #expect(try step(plan, "refresh-1").place == .ambient)
        let second = try step(plan, "refresh-2")
        #expect(second.place == .ovenLight)
        let ambient = try #require(PlanBuilder.build(request, options: options(), start: start, resume: nil))
        let warm = try #require(second.meanCelsius)
        let cold = try #require(try step(ambient, "refresh-2").meanCelsius)
        #expect(warm > cold)
    }

    @Test("con un solo refresco (el de víspera) no hay refresco en el horno")
    func singleRefreshNeverInOven() throws {
        let start = try at("2026-10-02", 11, 30)
        let request = try request(home: Home(day: 19, night: 17, ovenLight: 27), lastRefreshed: "2026-10-01", grams: 50)
        #expect(PlanBuilder.build(request, options: options(refreshPlace: .ovenLight), start: start, resume: nil) == nil)
        let plan = try chosen(Planner.plan(request))
        #expect(plan.steps.filter(isRefresh).allSatisfy { $0.place == .ambient })
    }

    @Test("en casa fría el planificador lleva el segundo refresco al horno con la luz, para acercarse a 25–28 °C; en casa templada, no")
    func plannerChoosesOvenForSecondRefresh() throws {
        // Sin huecos: con el sueño, el segundo refresco cae de noche y en el horno llegaría a su punto
        // con todos dormidos.
        let cold = try chosen(Planner.plan(try request(home: Home(day: 19, night: 17, ovenLight: 27), gaps: [])))
        #expect(try step(cold, "refresh-1").place == .ambient)
        #expect(try step(cold, "refresh-2").place == .ovenLight)
        let mean = try #require(try step(cold, "refresh-2").meanCelsius)
        #expect(mean >= 25 && mean <= 28, "\(mean)")

        let warm = try chosen(Planner.plan(try request(home: Home(day: 26.5, night: 26.5, ovenLight: 27), gaps: [])))
        #expect(try step(warm, "refresh-2").place == .ambient)
    }

    // MARK: - Bloque

    @Test("el bloque va al horno con la luz solo con la casa de día por debajo de la temperatura de masa (24 °C el trigo)")
    func bulkOnlyInColdHouse() throws {
        let cold = try chosen(Planner.plan(try request(home: Home(day: 19, night: 17, ovenLight: 27))))
        #expect(try step(cold, "bulk").place == .ovenLight)
        for day in [24.0, 26.0] {
            let warm = try chosen(Planner.plan(try request(home: Home(day: day, night: 20, ovenLight: 27))))
            #expect(try step(warm, "bulk").place != .ovenLight, "casa a \(day) °C")
            #expect(try step(warm, "proof").place != .ovenLight, "casa a \(day) °C")
        }
    }

    // MARK: - Fermentación final

    @Test("fermentación final en el horno con la luz: sale a la encimera y se enciende el horno 45 min antes de hornear")
    func proofLeavesBeforePreheat() throws {
        let start = try at("2026-10-02", 11, 30)
        let request = try request(home: Home(day: 19, night: 17, ovenLight: 27), gaps: [])
        let plan = try #require(PlanBuilder.build(request, options: options(proofPlace: .ovenLight), start: start, resume: nil))
        let proof = try step(plan, "proof")
        #expect(proof.place == .ovenLight)
        let takeOut = try step(plan, "preheat")
        #expect(takeOut.action == .preheat)
        #expect(takeOut.kind == .hands)
        #expect(takeOut.start > proof.start)
        let bake = try step(plan, "bake-1")
        #expect(bake.start - takeOut.start >= 45)
        #expect(bake.start == proof.start.adding(minutes: proof.minutes))
        // Los 45 min del final, en la encimera: la media queda por debajo del horno con la luz.
        #expect(try #require(proof.meanCelsius) < 27)
        // La primera pieza va al horno desde la encimera; con tandas, la que espera sale también: a la nevera.
        #expect(bake.place == .ambient)
        #expect(try step(plan, "bake-2").place == .fridge)
    }

    @Test("la fermentación final fuera del horno no lleva paso de precalentar")
    func noTakeOutWithoutOven() throws {
        let start = try at("2026-10-02", 11, 30)
        let plan = try #require(PlanBuilder.build(try request(home: Home(day: 22, night: 20, ovenLight: 27)), options: options(),
                                                  start: start, resume: nil))
        #expect(!plan.steps.contains { $0.action == .preheat })
    }

    // MARK: - Un solo horno

    @Test("nada en el horno con la luz mientras se precalienta o se hornea", arguments: [16.0, 19.0, 22.0, 26.0])
    func nothingInOvenWhilePreheatingOrBaking(celsius: Double) throws {
        let home = Home(day: celsius, night: celsius - 2, ovenLight: 27)
        var plans = [try chosen(Planner.plan(try request(home: home)))]
        let start = try at("2026-10-02", 11, 30)
        for place in [Place.ambient, .ovenLight] {
            if let plan = PlanBuilder.build(try request(home: home, gaps: []), options: options(refreshPlace: .ovenLight, proofPlace: .ovenLight,
                                                                                                bulkPlace: place),
                                            start: start, resume: nil) {
                plans.append(plan)
            }
        }
        #expect(plans.count >= 2)
        for plan in plans {
            let ovens = plan.steps.filter { $0.kind == .oven }
            let firstBake = try step(plan, "bake-1")
            let busyFrom = plan.steps.first { $0.action == .preheat }?.start ?? firstBake.start
            let busyTo = try #require(ovens.map { $0.start.adding(minutes: $0.minutes) }.max())
            for span in ovenLightSpans(plan) {
                #expect(span.to <= busyFrom || span.from >= busyTo, "«\(span.id)» en el horno con la luz mientras se precalienta o se hornea")
            }
        }
    }

    // MARK: - La temperatura de la masa mientras fermenta

    @Test("con la casa fría, la app lleva la fermentación final al horno con la luz: cuenta a cuántos grados fermenta la masa, no solo al amasar")
    func proofInOvenInColdHouse() throws {
        let plan = try chosen(Planner.plan(try request(home: Home(day: 19, night: 17, ovenLight: 27))))
        #expect(try step(plan, "proof").place == .ovenLight)
        #expect(try step(plan, "bulk").place == .ovenLight)
    }

    @Test("la masa fría mientras fermenta cuenta en contra: 5 puntos por grado de media fuera de la temperatura de masa")
    func coldFermentationScores() throws {
        let start = try at("2026-10-02", 11, 30)
        let request = try request(home: Home(day: 19, night: 17, ovenLight: 27), gaps: [])
        let ambient = try #require(PlanBuilder.build(request, options: options(), start: start, resume: nil))
        let warm = try #require(PlanBuilder.build(request, options: options(bulkPlace: .ovenLight), start: start, resume: nil))
        let cold = try #require(try step(ambient, "bulk").meanCelsius)
        #expect(cold < 24)
        // Lo demás igual, el bloque en la encimera puntúa peor que en el horno con la luz.
        #expect(Planner.score(ambient, request: request) > Planner.score(warm, request: request))
    }

    @Test("la fermentación final en la nevera cuenta como si fermentara a la temperatura de casa de día: la nevera no gana por no tener grados")
    func fridgeProofCountsAsHome() throws {
        let start = try at("2026-10-02", 11, 30)
        let home = Home(day: 19, night: 17, ovenLight: 27)
        let request = try request(home: home, gaps: [])
        let fridge = try #require(PlanBuilder.build(
            request, options: PlanOptions(fermentRatio: 0.2, lastRefreshInoculum: 0.2, bulkPlace: .ambient, proofPlace: .fridge,
                                          yeastBoost: false, fridgeProofMinutes: 8 * 60, firstRefreshInoculum: 0.2),
            start: start, resume: nil))
        let proof = try step(fridge, "proof")
        #expect(proof.place == .fridge)
        // 24 °C (lo más bajo de la masa del trigo) − 19 °C de casa = 5 °C: 25 puntos.
        #expect(Planner.fermentationPenalty(proof, request: request) == 25)
    }

    // MARK: - Lo que enciende el usuario

    @Test("una fermentación encendida en «Tu plan» va al horno con la luz aunque la app no la elija", arguments: [OvenLightUse.bulk, .proof])
    func forcedGoesToOven(use: OvenLightUse) throws {
        // Casa a 25 °C: la app no usa el horno (la masa ya está a su temperatura), pero el horno calienta más.
        let home = Home(day: 25, night: 22, ovenLight: 27)
        let free = try chosen(Planner.plan(try request(home: home)))
        #expect(!free.steps.contains { $0.place == .ovenLight })
        let forced = try chosen(Planner.plan(try request(home: home, forced: [use])))
        let id: StepID = use == .bulk ? "bulk" : "proof"
        #expect(try step(forced, id).place == .ovenLight)
    }

    @Test("el segundo refresco encendido va al horno con la luz si cuadra con las horas")
    func forcedRefresh() throws {
        let home = Home(day: 25, night: 22, ovenLight: 27)
        let plan = try chosen(Planner.plan(try request(home: home, gaps: [], forced: [.refresh])))
        #expect(try step(plan, "refresh-1").place == .ambient)
        #expect(try step(plan, "refresh-2").place == .ovenLight)
    }

    @Test("el horno con la luz solo se ofrece si calienta: con la casa de día por debajo de su temperatura y pudiendo usarlo")
    func ovenLightWarms() throws {
        #expect(try request(home: Home(day: 25, night: 22, ovenLight: 27)).ovenLightWarms)
        #expect(!(try request(home: Home(day: 27, night: 22, ovenLight: 27)).ovenLightWarms))
        #expect(!(try request(home: Home(day: 19, night: 17, ovenLight: 27), ovenLightAllowed: false).ovenLightWarms))
        // Si no calienta, encenderla no cambia nada.
        let warm = try chosen(Planner.plan(try request(home: Home(day: 27, night: 25, ovenLight: 27), forced: [.bulk, .proof])))
        #expect(!warm.steps.contains { $0.place == .ovenLight })
    }

    // MARK: - Sin horno con la luz

    @Test("con «Puedo usar el horno con la luz» apagado, ningún paso va al horno con la luz")
    func notAllowed() throws {
        let home = Home(day: 19, night: 17, ovenLight: 27)
        let allowed = try chosen(Planner.plan(try request(home: home)))
        #expect(allowed.steps.contains { $0.place == .ovenLight })
        let forbidden = try chosen(Planner.plan(try request(home: home, ovenLightAllowed: false)))
        #expect(!forbidden.steps.contains { $0.place == .ovenLight })
    }

    @Test("una petición guardada sin el interruptor puede usar el horno; unas opciones sin sitio del refresco, a temperatura ambiente")
    func legacyDecoding() throws {
        let request = try request(home: Home(day: 21, night: 19, ovenLight: 27))
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? [String: Any])
        json["ovenLightAllowed"] = nil
        let decoded = try JSONDecoder().decode(PlanRequest.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.ovenLightAllowed)

        var options = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(options(refreshPlace: .ovenLight))) as? [String: Any])
        options["refreshPlace"] = nil
        let legacy = try JSONDecoder().decode(PlanOptions.self, from: JSONSerialization.data(withJSONObject: options))
        #expect(legacy.refreshPlace == .ambient)
    }
}
