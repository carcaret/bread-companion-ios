@testable import Domain
import Testing

@Suite("Elegir el plan")
struct PlannerTests {
    // El 2026-10-02 es viernes. Todo en hora de verano (+2 h).
    private let offset = 7200
    private let sleep = Gap(weekdays: everyDay, start: TimeOfDay(hour: 23, minute: 30), end: TimeOfDay(hour: 7, minute: 30))
    private let work = Gap(weekdays: [1, 2, 3, 4, 5], start: TimeOfDay(hour: 9, minute: 0), end: TimeOfDay(hour: 17, minute: 0))

    private func at(_ date: LocalDate, _ hour: Int, _ minute: Int = 0) throws -> Instant {
        try instant(date, hour, minute, offset: offset)
    }

    /// Los datos del 3 de octubre: trigo con masa madre, 2 × 960 g, una olla, la masa madre
    /// refrescada el 23 de septiembre, listo el sábado a las 14:00 y se puede empezar el viernes a
    /// las 11:30, con la casa a 24 °C de día y 20 °C de noche y el sueño de 23:30 a 7:30.
    private func october3(
        home: Home = Home(day: 24, night: 20, ovenLight: 27), anchor: Anchor? = nil, earliest: Instant? = nil,
        gaps: [Gap]? = nil, grams: Double = 15
    ) throws -> PlanRequest {
        PlanRequest(
            recipe: try recipe("wheat"), ferment: .wheatStarter, pieces: 2, pieceWeight: 960, vessel: .pot,
            anchor: try anchor ?? .readyBy(at("2026-10-03", 14)), earliestStart: try earliest ?? at("2026-10-02", 11, 30),
            home: home, gaps: gaps ?? [sleep], extraBlocked: [], equipment: Equipment(pots: 1, molds: []),
            starters: [StarterState(id: "trigo", kind: .wheatStarter, grams: grams, hydration: 1, lastRefreshed: "2026-09-23", factor: 1)],
            yeastFactor: 1, utcOffsets: UTCOffsets(fixed: 7200))
    }

    /// El mismo fin de semana con la masa madre en forma: 50 g refrescados el jueves (un solo
    /// refresco), listo el sábado a las 14:00 salvo que se diga otra cosa.
    private func weekend(
        home: Home = Home(day: 24, night: 20, ovenLight: 27), anchor: Anchor? = nil, gaps: [Gap]? = nil, starterFactor: Double = 1,
        grams: Double = 50, ovenLightAllowed: Bool = true
    ) throws -> PlanRequest {
        PlanRequest(
            recipe: try recipe("wheat"), ferment: .wheatStarter, pieces: 2, pieceWeight: 960, vessel: .pot,
            anchor: try anchor ?? .readyBy(at("2026-10-03", 14)), earliestStart: try at("2026-10-02", 11, 30),
            home: home, gaps: gaps ?? [sleep], extraBlocked: [], equipment: Equipment(pots: 1, molds: []),
            starters: [StarterState(id: "trigo", kind: .wheatStarter, grams: grams, hydration: 1, lastRefreshed: "2026-10-01",
                                    factor: starterFactor)],
            yeastFactor: 1, utcOffsets: UTCOffsets(fixed: 7200), ovenLightAllowed: ovenLightAllowed)
    }

    private func chosen(_ result: PlanResult) throws -> Plan {
        guard case .plan(let plan) = result else {
            Issue.record("se esperaba un plan y no hay: \(result)")
            throw NoPlan()
        }
        return plan
    }

    private func noFit(_ result: PlanResult) throws -> (closest: Plan?, conflicts: [Conflict]) {
        guard case .noFit(let closest, let conflicts) = result else {
            Issue.record("se esperaba noFit y hay plan")
            throw NoPlan()
        }
        return (closest, conflicts)
    }

    private struct NoPlan: Error {}

    // El 3 de octubre real se pasó: 26 % de masa madre con el bloque en el horno con luz (diseño,
    // §7.5). Además no se llegó a las 14:00: se amasó a las 9:00 y el primer pan se cortó hacia las
    // 15:00–16:00. Por eso el plan se pide para las 16:00 y lo que se exige es que no repita lo que
    // se pasó; con las 14:00 lo que toca es `noFit` (test siguiente).
    @Test("3 oct (casa 24 °C de día y 20 °C de noche, listo sáb 16:00): no elige el plan que se pasó: fermento ≤ 25 %, bloque a temperatura ambiente, masa ≤ 26 °C y ninguna espera alargada más de un 25 %")
    func october3Plan() throws {
        let ready = try at("2026-10-03", 16)
        let request = try october3(anchor: .readyBy(ready))
        let plan = try chosen(Planner.plan(request))

        #expect(plan.options.fermentRatio <= 0.25 + 1e-9, "fermento \(plan.options.fermentRatio)")
        #expect(plan.options.bulkPlace == .ambient)
        #expect(plan.doughCelsius <= 26, "masa a \(plan.doughCelsius) °C")
        for step in plan.steps {
            guard let ideal = step.idealMinutes else { continue }
            #expect(Double(step.minutes) <= Double(ideal) * 1.25, "\(step.id): \(step.minutes) min frente a \(ideal)")
        }
        #expect(plan.ready <= ready)
        #expect(plan.ready.adding(minutes: 180) >= ready)
        #expect(try #require(plan.steps.first).start >= (try at("2026-10-02", 11, 30)))
    }

    @Test("3 oct con el pan para las 14:00: noFit, entre 60 y 120 min tarde, con el plan más cercano")
    func october3AtTwoIsLate() throws {
        let (closest, conflicts) = try noFit(Planner.plan(try october3()))
        #expect(closest != nil)
        let late = conflicts.compactMap { conflict -> Int? in
            if case .lateBy(let minutes) = conflict { return minutes }
            return nil
        }
        #expect(late.count == 1)
        #expect(late.allSatisfy { (60...120).contains($0) }, "\(late)")
    }

    @Test("pan con levadura para el sábado a las 7:00 con el sueño hasta las 7:30: hay plan, que empieza el viernes")
    func yeastReadyBeforeWakingUp() throws {
        // El pan se hace el viernes y se enfría de noche: listo mucho antes de las 7:00 (no hay
        // otra forma, y por eso vale aunque llegar antes penalice mucho), pero ningún paso con manos cae en el sueño.
        let base = try october3(anchor: .readyBy(try at("2026-10-03", 7)), earliest: try at("2026-10-02", 8))
        let request = PlanRequest(
            recipe: base.recipe, ferment: .freshYeast, pieces: base.pieces, pieceWeight: base.pieceWeight, vessel: base.vessel, anchor: base.anchor,
            earliestStart: base.earliestStart, home: base.home, gaps: base.gaps, extraBlocked: [], equipment: base.equipment,
            starters: [], yeastFactor: 1, utcOffsets: base.utcOffsets)
        let plan = try chosen(Planner.plan(request))
        #expect(try #require(plan.steps.first).start.localDate == "2026-10-02")
        #expect(plan.ready.secondsSinceEpoch <= (try at("2026-10-03", 7)).secondsSinceEpoch)
    }

    @Test("3 oct con el pan para el sábado a las 20:00: ninguna espera alargada más de un 50 %")
    func october3AtEightNoLongStretch() throws {
        let plan = try chosen(Planner.plan(try october3(anchor: .readyBy(try at("2026-10-03", 20)))))
        for step in plan.steps {
            guard let ideal = step.idealMinutes else { continue }
            #expect(Double(step.minutes) <= Double(ideal) * 1.5, "\(step.id): \(step.minutes) min frente a \(ideal)")
        }
    }

    @Test("la rejilla de cantidades de fermento sale exacta a 3 decimales y con el extremo de arriba")
    func ratioGrid() throws {
        #expect(Planner.grid(0.1...0.3, by: 0.05) == [0.1, 0.15, 0.2, 0.25, 0.3])
        #expect(Planner.grid(0.004...0.02, by: 0.002) == [0.004, 0.006, 0.008, 0.01, 0.012, 0.014, 0.016, 0.018, 0.02])
        // Un extremo fuera de la rejilla también entra.
        #expect(Planner.grid(0.1...0.32, by: 0.05) == [0.1, 0.15, 0.2, 0.25, 0.3, 0.32])
        #expect(Planner.grid(0.642...0.642, by: 0.05) == [0.642])
        // Lo que elige el planificador es uno de esos valores.
        let ratio = try chosen(Planner.plan(try weekend(anchor: .readyBy(try at("2026-10-03", 20))))).options.fermentRatio
        #expect(ratio == (ratio * 1000).rounded() / 1000, "fermento \(ratio)")
    }

    @Test("refresco de noche con la casa a 19 °C: suma 5 puntos por cada °C de media por debajo de 25")
    func coldRefreshPenalty() throws {
        let start = try at("2026-10-02", 21)
        let request = try october3(home: Home(day: 19, night: 19, ovenLight: 27), anchor: .startAt(start), earliest: start, gaps: [])
        let options = PlanOptions(fermentRatio: 0.2, lastRefreshInoculum: 0.2, bulkPlace: .ambient, proofPlace: .ambient, yeastBoost: false)
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))

        let refreshes = plan.steps.filter { if case .refresh = $0.action { true } else { false } }
        #expect(refreshes.count == 2)
        var expected = 0.0
        for refresh in refreshes {
            let mean = try #require(refresh.meanCelsius)
            #expect(mean < 25, "\(refresh.id) a \(mean) °C de media")
            expected += 5 * (25 - mean)
        }

        // El mismo plan con los refrescos dentro de 25–28 °C no suma nada por ellos.
        var warm = plan
        for index in warm.steps.indices where warm.steps[index].id.refreshNumber != nil { warm.steps[index].meanCelsius = 26 }
        #expect(isClose(Planner.score(plan, request: request) - Planner.score(warm, request: request), expected, digits: 6))

        // Un grado más frío en un solo refresco suma 5 puntos.
        var colder = plan
        let first = try #require(colder.steps.firstIndex { $0.id == "refresh-1" })
        colder.steps[first].meanCelsius = try #require(colder.steps[first].meanCelsius) - 1
        #expect(isClose(Planner.score(colder, request: request) - Planner.score(plan, request: request), 5, digits: 6))
    }

    @Test("una espera alargada un 50 % sobre lo ideal suma 60 × (0,5 − 0,25) = 15 puntos")
    func stretchPenalty() throws {
        let start = try at("2026-10-02", 12)
        let request = try october3(home: Home(day: 22, night: 22, ovenLight: 27), anchor: .startAt(start), earliest: start, gaps: [])
        let options = PlanOptions(fermentRatio: 0.2, lastRefreshInoculum: 0.2, bulkPlace: .ambient, proofPlace: .ambient, yeastBoost: false)
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        let index = try #require(plan.steps.firstIndex { $0.id == "proof" })
        let ideal = try #require(plan.steps[index].idealMinutes)
        #expect(plan.steps[index].minutes == ideal)

        var stretched = plan
        stretched.steps[index].minutes = ideal * 3 / 2
        let excess = Double(ideal * 3 / 2 - ideal) / Double(ideal)
        #expect(isClose(Planner.score(stretched, request: request) - Planner.score(plan, request: request), 60 * (excess - 0.25), digits: 6))
    }

    @Test("con la casa a 25 °C, la fermentación final va a la nevera")
    func warmHouseProofsInFridge() throws {
        let plan = try chosen(Planner.plan(try weekend(home: Home(day: 25, night: 25, ovenLight: 27))))
        #expect(plan.options.proofPlace == .fridge)
        #expect(try #require(plan.steps.first { $0.id == "proof" }).place == .fridge)
    }

    @Test("con la casa a 19 °C y sin el horno con la luz, la fermentación final va a temperatura ambiente")
    func coolHouseProofsAtAmbient() throws {
        // Para las 17:00: la masa recién amasada se enfría hacia los 19 °C y antes no llega ningún
        // plan sin dejar el bloque pasado de noche. Sin el horno con la luz (con él: test siguiente).
        let plan = try chosen(Planner.plan(try weekend(home: Home(day: 19, night: 19, ovenLight: 27),
                                                       anchor: .readyBy(try at("2026-10-03", 17)), ovenLightAllowed: false)))
        #expect(plan.options.proofPlace == .ambient)
        #expect(try #require(plan.steps.first { $0.id == "proof" }).place == .ambient)
    }

    @Test("con la casa a 19 °C y el horno con la luz, la masa se templa en el horno y la fermentación final no va a la nevera")
    func coolHouseUsesOvenLight() throws {
        // El bloque va al horno con la luz y la masa sale de él caliente: la fermentación final
        // aprovecha ese calor en la encimera, en vez de ir a la nevera.
        let plan = try chosen(Planner.plan(try weekend(home: Home(day: 19, night: 19, ovenLight: 27),
                                                       anchor: .readyBy(try at("2026-10-03", 16)))))
        #expect(plan.options.bulkPlace == .ovenLight || plan.options.proofPlace == .ovenLight)
        #expect(plan.options.proofPlace != .fridge)
        let proof = try #require(plan.steps.first { $0.id == "proof" })
        #expect(try #require(proof.meanCelsius) > 19.5)
    }

    @Test("ningún paso con manos cae en dormir 23:30–7:30 ni en trabajo L–V 9–17")
    func handsOutsideSleepAndWork() throws {
        // Se puede empezar el viernes a las 11:30, en horas de trabajo, y listo el sábado a las 18:00.
        let request = try weekend(anchor: .readyBy(try at("2026-10-03", 18)), gaps: [sleep, work])
        let plan = try chosen(Planner.plan(request))
        let from = try #require(plan.steps.first).start
        let spans = blockedSpans([sleep, work], extra: [], from: from, to: from.adding(minutes: 72 * 60), utcOffset: { _ in 7200 })
        #expect(!spans.isEmpty)

        for step in plan.steps where step.attendedMinutes > 0 || step.kind == .control {
            let presence = Span(start: step.start, end: step.start.adding(minutes: max(step.attendedMinutes, 1)))
            #expect(!spans.contains { $0.overlaps(presence) }, "\(step.id) cae en un hueco")
        }
    }

    /// Comprueba que ningún paso con manos, control ni horno del plan cae en un hueco de la petición.
    private func expectHandsOutsideGaps(_ plan: Plan, _ request: PlanRequest) throws {
        let from = try #require(plan.steps.first).start
        let spans = blockedSpans(request.gaps, extra: request.extraBlocked, from: from, to: from.adding(minutes: 7 * 24 * 60),
                                 utcOffset: request.utcOffsets.seconds(on:))
        #expect(!spans.isEmpty)
        for step in plan.steps where step.attendedMinutes > 0 || step.kind == .control {
            let presence = Span(start: step.start, end: step.start.adding(minutes: max(step.attendedMinutes, 1)))
            #expect(!spans.contains { $0.overlaps(presence) }, "\(step.id) cae en un hueco")
        }
    }

    /// El fin de semana con otro fermento, el sueño y el trabajo L–V, listo el sábado a las 18:00.
    private func weekend(_ ferment: FermentKind) throws -> PlanRequest {
        let base = try weekend(anchor: .readyBy(try at("2026-10-03", 18)), gaps: [sleep, work])
        return PlanRequest(
            recipe: base.recipe, ferment: ferment, pieces: base.pieces, pieceWeight: base.pieceWeight, vessel: base.vessel, anchor: base.anchor,
            earliestStart: base.earliestStart, home: base.home, gaps: base.gaps, extraBlocked: [], equipment: base.equipment,
            starters: [], yeastFactor: 1, utcOffsets: base.utcOffsets)
    }

    @Test("levadura fresca: elige un plan sin manos en los huecos")
    func freshYeastPlan() throws {
        let request = try weekend(.freshYeast)
        let plan = try chosen(Planner.plan(request))
        #expect(plan.steps.contains { $0.id == "mix" } && !plan.steps.contains { $0.id.refreshNumber != nil })
        try expectHandsOutsideGaps(plan, request)
    }

    @Test("fermento de víspera: elige un plan sin manos en los huecos")
    func yeastPrefermentPlan() throws {
        let request = try weekend(.yeastPreferment)
        let plan = try chosen(Planner.plan(request))
        #expect(plan.steps.first?.id == "preferment")
        try expectHandsOutsideGaps(plan, request)
    }

    @Test("centeno con masa madre: elige un plan sin manos en los huecos, con el escaldado 8 h antes de mezclar")
    func ryePlan() throws {
        let rye = StarterState(id: "centeno", kind: .ryeStarter, grams: 200, hydration: 1, lastRefreshed: "2026-10-01", factor: 1)
        let request = PlanRequest(
            recipe: try recipe("rye"), ferment: .ryeStarter, pieces: 2, pieceWeight: 740, vessel: .mold(cm: 20),
            anchor: .readyBy(try at("2026-10-04", 20)), earliestStart: try at("2026-10-02", 11, 30),
            home: Home(day: 22, night: 19, ovenLight: 27), gaps: [sleep, work], extraBlocked: [],
            equipment: Equipment(pots: 1, molds: [20, 20]), starters: [rye], yeastFactor: 1, utcOffsets: UTCOffsets(fixed: offset))
        let plan = try chosen(Planner.plan(request))
        let scald = try #require(plan.steps.first { $0.id == "scald" })
        let mix = try #require(plan.steps.first { $0.id == "mix" })
        #expect(mix.start - scald.start >= 480)
        try expectHandsOutsideGaps(plan, request)
    }

    @Test("regla 4: con la misma puntuación gana el plan con menos pasos con manos; con distinta, la puntuación")
    func tieBreaksOnHandsSteps() throws {
        let plan = Plan(options: PlanOptions(fermentRatio: 0.2, lastRefreshInoculum: 0.2, bulkPlace: .ambient, proofPlace: .ambient,
                                             yeastBoost: false), steps: [], doughCelsius: 25)
        let fewer = Candidate(plan: plan, conflicts: [], score: 3, handsSteps: 8)
        let more = Candidate(plan: plan, conflicts: [], score: 3, handsSteps: 9)
        #expect(fewer.isBetter(than: more))
        #expect(!more.isBetter(than: fewer))
        #expect(!fewer.isBetter(than: fewer))
        let better = Candidate(plan: plan, conflicts: [], score: 2.5, handsSteps: 12)
        #expect(better.isBetter(than: fewer))
    }

    @Test("listo antes de lo que se puede empezar: noFit con startsBeforeEarliest")
    func readyBeforeEarliestStart() throws {
        let earliest = try at("2026-10-02", 11, 30)
        let request = try october3(anchor: .readyBy(earliest.adding(minutes: -60)), earliest: earliest)
        let (closest, conflicts) = try noFit(Planner.plan(request))

        #expect(conflicts.contains(.startsBeforeEarliest))
        let plan = try #require(closest)
        #expect(!plan.steps.isEmpty)
        #expect(try #require(plan.steps.first).start >= earliest)
    }

    @Test("listo dentro de 2 h: noFit, no un plan vacío")
    func readyInTwoHours() throws {
        let earliest = try at("2026-10-02", 11, 30)
        let readyBy = earliest.adding(minutes: 120)
        let request = try october3(anchor: .readyBy(readyBy), earliest: earliest)
        let (closest, conflicts) = try noFit(Planner.plan(request))

        #expect(conflicts.contains(.startsBeforeEarliest))
        let plan = try #require(closest)
        #expect(!plan.steps.isEmpty)
        #expect(conflicts.contains(.lateBy(minutes: plan.ready - readyBy)))
    }

    @Test("casa a 12 °C y a 31 °C: hay plan o noFit, en menos de 2 s", arguments: [12.0, 31.0])
    func extremeTemperatures(celsius: Double) throws {
        // La masa madre de 9 días lleva refresco de arranque: es la búsqueda más grande (fermento,
        // los dos inóculos, sitio del bloque y nevera).
        let request = try october3(home: Home(day: celsius, night: celsius, ovenLight: 27))
        let clock = ContinuousClock()
        var result: PlanResult?
        let elapsed = clock.measure { result = Planner.plan(request) }

        #expect(elapsed < .seconds(2), "\(elapsed)")
        switch try #require(result) {
        case .plan(let plan):
            #expect(!plan.steps.isEmpty)
            #expect(plan.ready <= (try at("2026-10-03", 14)))
            for step in plan.steps {
                if let water = step.waterCelsius, step.action != .scald { #expect((4.0...35.0).contains(water), "\(step.id): \(water) °C") }
            }
        case .noFit(let closest, let conflicts):
            #expect(!conflicts.isEmpty)
            if let closest { #expect(!closest.steps.isEmpty) }
        }
    }

    @Test("startAt: el plan empieza a esa hora")
    func startAtAnchor() throws {
        let start = try at("2026-10-02", 12)
        let plan = try chosen(Planner.plan(try october3(anchor: .startAt(start), earliest: try at("2026-10-02", 11, 30))))
        #expect(try #require(plan.steps.first).start == start)
    }

    @Test("si todas las opciones tienen una fermentación de más de 48 h: noFit sin plan y con fermentationTooLong")
    func everyOptionTooLong() throws {
        let (closest, conflicts) = try noFit(Planner.plan(try weekend(starterFactor: 30)))
        #expect(closest == nil)
        #expect(conflicts == [.fermentationTooLong])
    }

    @Test("al replanificar con la mezcla hecha, el fermento y el inóculo fijados no cambian y el inicio es el del plan")
    func resumeKeepsPinnedOptions() throws {
        let request = try weekend()
        // Un 25 % de masa madre, fuera del rango preferido: libre, el planificador no lo elegiría.
        let options = PlanOptions(fermentRatio: 0.25, lastRefreshInoculum: 0.2, bulkPlace: .ambient, proofPlace: .ambient, yeastBoost: false)
        // A las 11:30: empezando más tarde, con estas opciones el bloque se pasa de noche y no hay plan.
        let start = try at("2026-10-02", 11, 30)
        let original = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        let mixIndex = try #require(original.steps.firstIndex { $0.id == "mix" })
        let done = Array(original.steps[...mixIndex])
        let mix = original.steps[mixIndex]
        let resume = ResumePoint(done: done, at: mix.start.adding(minutes: mix.minutes), remainingFraction: 1, factorOverride: [:])

        let plan = try chosen(Planner.plan(request, resume: resume, pinned: options))
        #expect(plan.options.fermentRatio == 0.25)
        #expect(plan.options.lastRefreshInoculum == 0.2)
        #expect(Array(plan.steps.prefix(done.count)) == done)
        #expect(try #require(plan.steps.first).start == start)
    }

    @Test("sin plan que llegue, el más cercano es el que menos se retrasa, no el de mejor pan")
    func closestIsLeastLate() throws {
        // Los datos del 3 de octubre con el pan para las 10:00: nada llega.
        let readyBy = try at("2026-10-03", 10)
        let request = try october3(anchor: .readyBy(readyBy))
        let (closest, conflicts) = try noFit(Planner.plan(request))
        let plan = try #require(closest)

        // Lo antes que se puede tener el pan, empezando en `earliestStart` con cualquier opción que
        // admite la receta.
        let earliest = try at("2026-10-02", 11, 30)
        let wheat = request.recipe
        let allowed = try #require(wheat.ferments.first { $0.kind == .wheatStarter }).allowed
        let ratios = stride(from: allowed.lowerBound, through: allowed.upperBound + 1e-9, by: 0.05).map { $0 }
        let hours = try #require(wheat.rules.fridgeProofHours)
        let proofs: [(Place, Int?)] = [(.ambient, nil)]
            + stride(from: Int(hours.lowerBound * 60), through: Int(hours.upperBound * 60), by: 60).map { (.fridge, $0) }
        // El bloque solo va al horno con la luz con la casa de día por debajo de la temperatura de
        // masa (24 °C): el 3 de octubre, con 24 °C, no.
        let bulkPlaces: [Place] = request.home.day < wheat.rules.doughCelsius.lowerBound ? [.ambient, .ovenLight] : [.ambient]
        var soonest: Instant?
        for ratio in ratios {
            for first in StarterRefreshes.wakeUpInoculums {
                for last in Planner.lastRefreshInoculums {
                    for bulk in bulkPlaces {
                        for (proof, minutes) in proofs {
                            let options = PlanOptions(
                                fermentRatio: ratio, lastRefreshInoculum: last, bulkPlace: bulk, proofPlace: proof, yeastBoost: false,
                                fridgeProofMinutes: minutes, firstRefreshInoculum: first)
                            guard let built = PlanBuilder.build(request, options: options, start: earliest, resume: nil) else { continue }
                            if soonest.map({ built.ready < $0 }) ?? true { soonest = built.ready }
                        }
                    }
                }
            }
        }
        #expect(ratios.count == 5)
        let late = try #require(soonest) - readyBy
        #expect(late > 0)
        #expect(conflicts.contains(.lateBy(minutes: late)))
        #expect(plan.ready - readyBy == late)
    }

    @Test("al replanificar con el refresco de arranque hecho, su inóculo no cambia", arguments: [0.1, 0.5])
    func resumeKeepsFirstRefresh(firstInoculum: Double) throws {
        // A las 13:00: a las 11:30, con el de arranque 1:2:2 el refresco siguiente se pasa de noche.
        let start = try at("2026-10-02", 13)
        let request = try october3(anchor: .startAt(start))
        let options = PlanOptions(fermentRatio: 0.15, lastRefreshInoculum: 0.2, bulkPlace: .ambient, proofPlace: .ambient,
                                  yeastBoost: false, firstRefreshInoculum: firstInoculum)
        let original = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        let first = try #require(original.steps.first { $0.id == "refresh-1" })
        let resume = ResumePoint(done: [first], at: first.start.adding(minutes: 10), remainingFraction: 1, factorOverride: [:])

        let plan = try chosen(Planner.plan(request, resume: resume, pinned: options))
        #expect(plan.options.firstRefreshInoculum == firstInoculum)
        #expect(plan.steps.first == first)
    }

    @Test("con el refresco de arranque hecho y el último pendiente, la cantidad de fermento no se fija")
    func fermentRatioFreeUntilLastRefresh() throws {
        let start = try at("2026-10-02", 11, 30)
        let request = try october3(anchor: .startAt(start))
        // Un 25 %, fuera del rango preferido: libre, el planificador no lo elegiría.
        let options = PlanOptions(fermentRatio: 0.25, lastRefreshInoculum: 0.2, bulkPlace: .ambient, proofPlace: .ambient,
                                  yeastBoost: false, firstRefreshInoculum: 0.1)
        let original = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        let first = try #require(original.steps.first { $0.id == "refresh-1" })
        let resume = ResumePoint(done: [first], at: first.start.adding(minutes: 10), remainingFraction: 1, factorOverride: [:])

        let free = try chosen(Planner.plan(request, resume: resume, pinned: options))
        #expect(free.options.fermentRatio <= 0.2 + 1e-9, "fermento \(free.options.fermentRatio)")
        #expect(free.options.firstRefreshInoculum == 0.1)

        // Con el último refresco hecho, sí se fija.
        let lastIndex = try #require(original.steps.firstIndex { $0.id == "refresh-2" })
        let last = original.steps[lastIndex]
        let lastResume = ResumePoint(done: Array(original.steps[...lastIndex]), at: last.start.adding(minutes: 10),
                                     remainingFraction: 1, factorOverride: [:])
        #expect(try chosen(Planner.plan(request, resume: lastResume, pinned: options)).options.fermentRatio == 0.25)
    }

    @Test("con menos de 5 g en el tarro el de arranque es refresh-2: su inóculo se fija con refresh-2 hecho, no con refresh-1")
    func resumeKeepsFirstRefreshWithBoostRefresh() throws {
        let start = try at("2026-10-02", 11, 30)
        let request = try october3(anchor: .startAt(start), grams: 3)
        func replan(pinnedFirst: Double, doneIDs: [StepID]) throws -> Plan {
            let options = PlanOptions(fermentRatio: 0.15, lastRefreshInoculum: 0.2, bulkPlace: .ambient, proofPlace: .ambient,
                                      yeastBoost: false, firstRefreshInoculum: pinnedFirst)
            let original = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
            #expect(original.steps.filter { $0.id.refreshNumber != nil }.count == 3)
            let done = original.steps.filter { doneIDs.contains($0.id) }
            let last = try #require(done.last)
            let resume = ResumePoint(done: done, at: last.start.adding(minutes: 10), remainingFraction: 1, factorOverride: [:])
            return try chosen(Planner.plan(request, resume: resume, pinned: options))
        }

        // Con el de arranque (refresh-2) hecho, su inóculo no cambia.
        for first in [0.1, 0.5] {
            #expect(try replan(pinnedFirst: first, doneIDs: ["refresh-1", "refresh-2"]).options.firstRefreshInoculum == first)
        }
        // Con solo el refresco 1:5 previo hecho, el de arranque sigue libre: lo fijado no cuenta.
        let fromTenth = try replan(pinnedFirst: 0.1, doneIDs: ["refresh-1"])
        let fromHalf = try replan(pinnedFirst: 0.5, doneIDs: ["refresh-1"])
        #expect(fromTenth.options.firstRefreshInoculum == fromHalf.options.firstRefreshInoculum)
    }

    @Test("si todos los intentos fallan por entrada inválida (levadura con factor 0): noFit sin plan y con invalidInput")
    func everyOptionInvalidInput() throws {
        let base = try weekend()
        let request = PlanRequest(
            recipe: base.recipe, ferment: .freshYeast, pieces: base.pieces, pieceWeight: base.pieceWeight, vessel: base.vessel, anchor: base.anchor,
            earliestStart: base.earliestStart, home: base.home, gaps: base.gaps, extraBlocked: [], equipment: base.equipment,
            starters: [], yeastFactor: 0, utcOffsets: base.utcOffsets)
        let (closest, conflicts) = try noFit(Planner.plan(request))
        #expect(closest == nil)
        #expect(conflicts == [.invalidInput])
    }

    @Test("si todos los intentos fallan por masa madre insuficiente: noFit sin plan y con notEnoughStarter")
    func everyOptionLacksStarter() throws {
        let (closest, conflicts) = try noFit(Planner.plan(try weekend(grams: 1)))
        #expect(closest == nil)
        #expect(conflicts == [.notEnoughStarter])
    }

    @Test("un «todavía no» con el refresco hecho y la mezcla pendiente: con levadura de apoyo permitida, la lleva para llegar")
    func yeastBoostAfterRefresh() throws {
        // «Todavía no» a las 23:00 del viernes, con el refresco, el bloque y la fermentación final el
        // doble de lentos de lo previsto: se amasa el sábado a las 7:30 y, sin ayuda, el pan llega a las
        // 23:15 como pronto, tarde para las 21:00; con levadura de apoyo, a las 20:16.
        let start = try at("2026-10-02", 11, 30)
        let request = try weekend(anchor: .readyBy(try at("2026-10-03", 21)))
        let options = PlanOptions(fermentRatio: 0.15, lastRefreshInoculum: 0.5, bulkPlace: .ambient, proofPlace: .ambient, yeastBoost: false)
        let original = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        let refresh = try #require(original.steps.first { $0.id == "refresh-1" })
        let slow: [FermentationProcess: Double] = [.refresh(.wheatStarter): 2, .bulk(.wheatStarter): 2, .finalProof(.wheatStarter): 2]
        let resume = ResumePoint(done: [refresh], at: try at("2026-10-02", 23), remainingFraction: 0.3, factorOverride: slow)

        _ = try noFit(Planner.plan(request, resume: resume, pinned: options, allowYeastBoost: false))
        let plan = try chosen(Planner.plan(request, resume: resume, pinned: options, allowYeastBoost: true))
        #expect(plan.options.yeastBoost)
        #expect(plan.options.fermentRatio == 0.15)
    }

    // MARK: - La primera prueba en el iPhone (sáb 5 dic 2026, hora de invierno, +1 h)

    /// El pan de la primera prueba: trigo con masa madre, 2 × 700 g, listo el domingo a las 14:00
    /// (lo que propone «Nuevo plan») y empezando el sábado a las 15:00, con la casa a 21 °C de día y
    /// 19 °C de noche, dormir de 23:30 a 7:30, «No puedes» de 18:00 a 21:00 y la masa madre en la
    /// nevera, refrescada ese mismo día.
    private func december5(anchor: Anchor? = nil, grams: Double = 15) throws -> PlanRequest {
        func at(_ date: LocalDate, _ hour: Int) throws -> Instant { try instant(date, hour, offset: 3600) }
        return PlanRequest(
            recipe: try recipe("wheat"), ferment: .wheatStarter, pieces: 2, pieceWeight: 700, vessel: .pot,
            anchor: try anchor ?? .readyBy(at("2026-12-06", 14)), earliestStart: try at("2026-12-05", 15),
            home: Home(day: 21, night: 19, ovenLight: 27), gaps: [sleep],
            extraBlocked: [Span(start: try at("2026-12-05", 18), end: try at("2026-12-05", 21))],
            equipment: Equipment(pots: 1, molds: [20, 20]),
            starters: [StarterState(id: "trigo", kind: .wheatStarter, grams: grams, hydration: 1, lastRefreshed: "2026-12-05", factor: 1)],
            yeastFactor: 1, utcOffsets: UTCOffsets(fixed: 3600))
    }

    /// Las esperas de fermentación fuera de la nevera que se alargan más del margen
    /// (`Planner.stretchAllowance`) mientras no se puede atender: la masa madre o la masa pasadas.
    private func overfermented(_ plan: Plan, _ request: PlanRequest) -> [StepID] {
        let spans = blockedSpans(request.gaps, extra: request.extraBlocked, from: plan.steps[0].start, to: plan.ready,
                                 utcOffset: request.utcOffsets.seconds(on:))
        return plan.steps.compactMap { step in
            guard let ideal = step.idealMinutes, ideal > 0, step.place != .fridge,
                  Double(step.minutes) > Double(ideal) * (1 + Planner.stretchAllowance) else { return nil }
            let overrun = Span(start: step.start.adding(minutes: ideal), end: step.start.adding(minutes: step.minutes))
            return spans.contains { $0.overlaps(overrun) } ? step.id : nil
        }
    }

    // El plan que salió: el refresco de las 15:00 (13 g + 131 g + 131 g) llega a su punto hacia las
    // 2:15 y nadie lo mira hasta las 7:30, más de 5 h pasado. Ningún plan llega a las 14:00 y el más
    // cercano era el que antes acababa, sin mirar si la masa madre se pasaba.
    @Test("5 dic: ninguna masa madre ni masa se pasa mientras se duerme; el plan más cercano llega al control dentro de su margen")
    func december5StarterNotPastPeakWhileAsleep() throws {
        let request = try december5()
        let (closest, conflicts) = try noFit(Planner.plan(request))
        let plan = try #require(closest)
        #expect(overfermented(plan, request) == [], "\(plan.steps.map { "\($0.id) \($0.minutes)/\($0.idealMinutes ?? 0)" })")
        #expect(!conflicts.contains { if case .overfermentsInGap = $0 { true } else { false } })
        #expect(conflicts.contains { if case .lateBy = $0 { true } else { false } })
        // Lo que menos cambia: el refresco empieza más tarde y lo demás sigue igual (se amasa a las
        // 7:30 y el pan está a las 15:30: el plan que salió acababa a las 15:40 con 45 min de horno
        // por pieza; con los 40 que pide ahora el usuario, las dos piezas de la olla acaban 10 min antes).
        #expect(try #require(plan.steps.first { $0.id == "mix" }).start == (try instant("2026-12-06", 7, 30, offset: 3600)))
        #expect(plan.ready == (try instant("2026-12-06", 15, 30, offset: 3600)))
    }

    @Test("sin plan que llegue, el más cercano es uno sin nada pasado aunque llegue más tarde que uno que deja la masa sola de noche")
    func closestAvoidsOverfermenting() throws {
        // Levadura fresca desde el viernes a las 23:00 para el sábado a las 14:00: amasar a las 23:00
        // llegaría, pero con la masa sola toda la noche; el más cercano amasa a las 7:30.
        let base = try october3(home: Home(day: 21, night: 19, ovenLight: 27), earliest: try at("2026-10-02", 23))
        let request = PlanRequest(
            recipe: base.recipe, ferment: .freshYeast, pieces: base.pieces, pieceWeight: base.pieceWeight, vessel: base.vessel, anchor: base.anchor,
            earliestStart: base.earliestStart, home: base.home, gaps: base.gaps, extraBlocked: [], equipment: base.equipment,
            starters: [], yeastFactor: 1, utcOffsets: base.utcOffsets)
        let (closest, conflicts) = try noFit(Planner.plan(request))
        let plan = try #require(closest)
        #expect(overfermented(plan, request) == [])
        #expect(try #require(plan.steps.first { $0.id == "mix" }).start == (try at("2026-10-03", 7, 30)))
        #expect(conflicts.contains { if case .lateBy = $0 { true } else { false } })
    }

    @Test("una espera que se alarga en un hueco más del margen es un conflicto (regla 1): con la hora de empezar fija, noFit")
    func overfermentingInGapIsAConflict() throws {
        // Empezando sí o sí a las 15:00, todas las opciones dejan algo pasado de noche.
        let request = try december5(anchor: .startAt(try instant("2026-12-05", 15, offset: 3600)))
        let (closest, conflicts) = try noFit(Planner.plan(request))
        let plan = try #require(closest)
        let marked = conflicts.compactMap { conflict -> StepID? in
            if case .overfermentsInGap(let id) = conflict { id } else { nil }
        }
        #expect(!marked.isEmpty)
        #expect(marked == overfermented(plan, request))
    }

    // MARK: - Listo a la hora pedida (mar 22 dic 2026, hora de invierno, +1 h)

    /// Trigo con masa madre, 2 × 700 g sueltos, pudiendo empezar el martes a las 20:00, con la casa a
    /// 20 °C de día y 19 °C de noche, dormir de 23:30 a 8:00 y la masa madre refrescada el día 18.
    private func december22(readyBy: Instant, forced: Set<OvenLightUse> = []) throws -> PlanRequest {
        PlanRequest(
            recipe: try recipe("wheat"), ferment: .wheatStarter, pieces: 2, pieceWeight: 700, vessel: .loose,
            anchor: .readyBy(readyBy), earliestStart: try instant("2026-12-22", 20, offset: 3600),
            home: Home(day: 20, night: 19, ovenLight: 27),
            gaps: [Gap(weekdays: everyDay, start: TimeOfDay(hour: 23, minute: 30), end: TimeOfDay(hour: 8, minute: 0))],
            extraBlocked: [], equipment: Equipment(pots: 1, molds: [20, 20]),
            starters: [StarterState(id: "trigo", kind: .wheatStarter, grams: 15, hydration: 1, lastRefreshed: "2026-12-18", factor: 1)],
            yeastFactor: 1, utcOffsets: UTCOffsets(fixed: 3600), ovenLightForced: forced)
    }

    // El plan que salió para el jueves a las 14:00 acababa a las 00:10, casi 14 h antes, por no usar la nevera.
    @Test("22 dic, listo el jueves o el domingo a las 14:00: el pan está a esa hora, no la noche de antes, con la fermentación final en la nevera",
          arguments: ["2026-12-24", "2026-12-27"] as [LocalDate])
    func readyAtTheRequestedTime(day: LocalDate) throws {
        let ready = try instant(day, 14, offset: 3600)
        let request = try december22(readyBy: ready)
        let plan = try chosen(Planner.plan(request))
        #expect(plan.ready <= ready)
        #expect(ready - plan.ready <= 30, "listo \(ready - plan.ready) min antes")
        #expect(plan.options.proofPlace == .fridge)
        try expectHandsOutsideGaps(plan, request)
    }

    @Test("la fermentación final encendida en el horno con luz va al horno aunque con la nevera se clave la hora")
    func forcedProofBeatsReadyTime() throws {
        let request = try december22(readyBy: try instant("2026-12-24", 14, offset: 3600), forced: [.proof])
        let plan = try chosen(Planner.plan(request))
        #expect(plan.options.proofPlace == .ovenLight)
    }

    @Test("listo a las 9:00 durmiendo hasta las 8:00: no hay otra forma, así que el pan se hace la víspera")
    func readyEarlyMorningBakesTheEveningBefore() throws {
        let ready = try instant("2026-12-24", 9, offset: 3600)
        let plan = try chosen(Planner.plan(try december22(readyBy: ready)))
        #expect(plan.ready < ready)
        #expect(try #require(plan.steps.first { $0.id == "bake-1" }).start.localDate == "2026-12-23")
    }
}
