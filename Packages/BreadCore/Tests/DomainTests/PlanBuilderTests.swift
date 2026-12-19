@testable import Domain
import Foundation
import Testing

@Suite("Construir un plan con unas opciones")
struct PlanBuilderTests {
    // El 2026-12-04 es viernes. Todo en hora de invierno (+1 h).
    private let offset = 3600
    /// Casa a la misma temperatura de día y de noche: las duraciones no dependen de la hora.
    private let steadyHome = Home(day: 22, night: 22, ovenLight: 27)

    private func at(_ date: LocalDate, _ hour: Int, _ minute: Int = 0) throws -> Instant {
        try instant(date, hour, minute, offset: offset)
    }

    private func request(
        _ recipe: Recipe, ferment: FermentKind, pieces: Int = 2, earliest: Instant,
        home: Home = Home(day: 22, night: 19, ovenLight: 27), gaps: [Gap] = [], extra: [Span] = [],
        equipment: Equipment = Equipment(pots: 1, molds: [20, 20]), starters: [StarterState] = [],
        yeastFactor: Double = 1, vessel: Vessel? = nil
    ) -> PlanRequest {
        PlanRequest(
            recipe: recipe, ferment: ferment, pieces: pieces, pieceWeight: recipe.pieceWeight, vessel: vessel ?? classicVessel(recipe),
            anchor: .startAt(earliest), earliestStart: earliest, home: home, gaps: gaps, extraBlocked: extra,
            equipment: equipment, starters: starters, yeastFactor: yeastFactor, utcOffsets: UTCOffsets(fixed: 3600))
    }

    private func wheatStarter(grams: Double = 50, lastRefreshed: LocalDate = "2026-12-03") -> StarterState {
        StarterState(id: "trigo", kind: .wheatStarter, grams: grams, hydration: 1, lastRefreshed: lastRefreshed, factor: 1)
    }

    private func starterOptions(
        ratio: Double = 0.2, inoculum: Double = 0.2, proofPlace: Place = .ambient,
        yeastBoost: Bool = false, fridgeProofMinutes: Int? = nil, firstInoculum: Double? = nil
    ) -> PlanOptions {
        PlanOptions(fermentRatio: ratio, lastRefreshInoculum: inoculum, bulkPlace: .ambient, proofPlace: proofPlace,
                    yeastBoost: yeastBoost, fridgeProofMinutes: fridgeProofMinutes, firstRefreshInoculum: firstInoculum)
    }

    /// Trigo con masa madre refrescada ayer, 2 × 960 g, empezando el viernes a las 8:00.
    private func wheatPlan(
        pieces: Int = 2, home: Home = Home(day: 22, night: 19, ovenLight: 27), options: PlanOptions? = nil,
        starter: StarterState? = nil, resume: ResumePoint? = nil
    ) throws -> Plan? {
        try? wheatResult(pieces: pieces, home: home, options: options, starter: starter, resume: resume).get()
    }

    /// Como `wheatPlan`, con la causa si no hay plan.
    private func wheatResult(
        pieces: Int = 2, home: Home = Home(day: 22, night: 19, ovenLight: 27), options: PlanOptions? = nil,
        starter: StarterState? = nil, resume: ResumePoint? = nil
    ) throws -> Result<Plan, PlanFailure> {
        let start = try at("2026-12-04", 8)
        let request = request(try recipe("wheat"), ferment: .wheatStarter, pieces: pieces, earliest: start, home: home,
                              starters: [starter ?? wheatStarter()])
        return PlanBuilder.attempt(request, options: options ?? starterOptions(), start: start, resume: resume)
    }

    private func failure(_ result: Result<Plan, PlanFailure>) -> PlanFailure? {
        if case .failure(let failure) = result { return failure }
        return nil
    }

    /// Trigo con levadura fresca al 1 %, empezando el viernes a las 8:00.
    private func wheatYeastRequest(extra: [Span] = []) throws -> (PlanRequest, PlanOptions, Instant) {
        let start = try at("2026-12-04", 8)
        let options = PlanOptions(fermentRatio: 0.01, lastRefreshInoculum: nil, bulkPlace: .ambient, proofPlace: .ambient,
                                  yeastBoost: false)
        return (request(try recipe("wheat"), ferment: .freshYeast, earliest: start, extra: extra), options, start)
    }

    /// Centeno con 100 g de masa madre de ayer, al 50 % y último refresco 1:5.
    private func ryeRequest(extra: [Span] = []) throws -> (PlanRequest, PlanOptions, Instant) {
        let start = try at("2026-12-04", 8)
        let starter = StarterState(id: "centeno", kind: .ryeStarter, grams: 100, hydration: 1, lastRefreshed: "2026-12-03", factor: 1)
        let options = PlanOptions(fermentRatio: 0.5, lastRefreshInoculum: 0.2, bulkPlace: .ambient, proofPlace: .ambient,
                                  yeastBoost: false)
        return (request(try recipe("rye"), ferment: .ryeStarter, earliest: start, extra: extra, starters: [starter]), options, start)
    }

    private func step(_ plan: Plan, _ id: StepID) throws -> PlannedStep {
        try #require(plan.steps.first { $0.id == id })
    }

    private func end(_ step: PlannedStep) -> Instant { step.start.adding(minutes: step.minutes) }

    private func grams(_ step: PlannedStep, _ kind: IngredientKind) throws -> Double {
        try #require(step.ingredients.first { $0.kind == kind }).grams
    }

    /// Harina total de `pieces` piezas de trigo de 960 g.
    private func wheatFlour(pieces: Int = 2) -> Double { Double(pieces) * 960 / (1 + 0.65 + 0.02) }

    /// Masa madre del último refresco: (fermento + 10 g) × 1,05 con el inóculo dado.
    private func lastRefreshStarter(flour: Double, ratio: Double = 0.2, inoculum: Double = 0.2) -> Double {
        (ratio * flour + 20) * 1.05 / (1 + 2 / inoculum)
    }

    // MARK: - Los ocho del plan

    @Test("trigo, 2 × 960 g, masa madre al 20 %, sin huecos: pasos en orden y el último es enfriar")
    func wheatStepsInOrder() throws {
        let plan = try #require(try wheatPlan())
        #expect(plan.steps.map(\.id) == [
            "refresh-1", "control-refresh-1", "mix", "rest", "bulk", "fold-1", "fold-2", "fold-3", "fold-4",
            "control-bulk", "shape", "proof", "bake-1", "oven-1", "bake-2", "oven-2", "cool",
        ])
        #expect(plan.steps.first?.start == (try at("2026-12-04", 8)))
        for (a, b) in zip(plan.steps, plan.steps.dropFirst()) {
            #expect(a.start.secondsSinceEpoch <= b.start.secondsSinceEpoch, "\(b.id) empieza antes que \(a.id)")
        }
        let cool = try step(plan, "cool")
        #expect(plan.steps.last == cool)
        #expect(plan.ready == end(cool))
        // Sin huecos ninguna espera se alarga.
        for step in plan.steps {
            if let ideal = step.idealMinutes { #expect(step.minutes == ideal, "\(step.id) se alarga") }
        }
        // La masa llega al centro de 24–26 °C con agua de entre 4 y 35 °C.
        #expect(isClose(plan.doughCelsius, 25, digits: 1))
        let water = try #require(try step(plan, "mix").waterCelsius)
        #expect((4.0...35.0).contains(water))
    }

    @Test("la masa madre de hace 9 días lleva dos refrescos; la de hace 2 días, uno")
    func refreshesByDaysInFridge() throws {
        let starter = lastRefreshStarter(flour: wheatFlour())

        let old = try #require(try wheatPlan(starter: wheatStarter(lastRefreshed: "2026-11-25")))
        #expect(old.steps.filter { $0.id.refreshNumber != nil }.map(\.id) == ["refresh-1", "refresh-2"])
        let first = try step(old, "refresh-1")
        #expect(first.ingredients == [
            Ingredient(.starter, grams: 5), Ingredient(.flour, grams: 50), Ingredient(.water, grams: 30),
        ])
        let second = try step(old, "refresh-2")
        #expect(isClose(try grams(second, .refresh(1)), starter))
        #expect(isClose(try grams(second, .flour), starter / 0.2))
        #expect(isClose(try grams(second, .water), starter / 0.2))
        #expect(second.start == end(try step(old, "refresh-1")))

        let recent = try #require(try wheatPlan(starter: wheatStarter(lastRefreshed: "2026-12-02")))
        #expect(recent.steps.filter { $0.id.refreshNumber != nil }.map(\.id) == ["refresh-1"])
        #expect(isClose(try grams(try step(recent, "refresh-1"), .starter), starter))
    }

    @Test("refrescos según los días en la nevera (Ibán Yarza): 3 días, 1; 4 y 30, 2; 31, 3", arguments: [(3, 1), (4, 2), (30, 2), (31, 3)])
    func refreshCountByDays(days: Int, refreshes: Int) throws {
        #expect(StarterRefreshes.count(daysInFridge: days, jarGrams: 15) == refreshes)
        let lastRefreshed = try at("2026-12-04", 8).localDate.adding(days: -days)
        let plan = try #require(try wheatPlan(starter: wheatStarter(lastRefreshed: lastRefreshed)))
        #expect(plan.steps.filter { $0.kind == .hands && $0.id.refreshNumber != nil }.count == refreshes)
    }

    @Test("más de 30 días: dos refrescos de arranque, cada uno desde 5 g, y el último")
    func twoWakeUpsAfterAMonth() throws {
        let plan = try #require(try wheatPlan(starter: wheatStarter(lastRefreshed: "2026-10-30")))
        #expect(try step(plan, "refresh-1").ingredients == [
            Ingredient(.starter, grams: 5), Ingredient(.flour, grams: 50), Ingredient(.water, grams: 30),
        ])
        #expect(try step(plan, "refresh-2").ingredients == [
            Ingredient(.refresh(1), grams: 5), Ingredient(.flour, grams: 50), Ingredient(.water, grams: 30),
        ])
        #expect(isClose(try grams(try step(plan, "refresh-3"), .refresh(2)), lastRefreshStarter(flour: wheatFlour())))
        #expect(try step(plan, "refresh-2").start == end(try step(plan, "refresh-1")))
    }

    @Test("31 días y 3 g en el tarro: el 1:5 con todo, dos de arranque y el último")
    func littleStarterAfterAMonth() throws {
        #expect(StarterRefreshes.count(daysInFridge: 31, jarGrams: 3) == 4)
        let plan = try #require(try wheatPlan(starter: wheatStarter(grams: 3, lastRefreshed: "2026-11-03")))
        #expect(plan.steps.filter { $0.kind == .hands && $0.id.refreshNumber != nil }.map(\.id)
            == ["refresh-1", "refresh-2", "refresh-3", "refresh-4"])
        #expect(try step(plan, "refresh-1").ingredients == [
            Ingredient(.starter, grams: 3), Ingredient(.flour, grams: 15), Ingredient(.water, grams: 15),
        ])
        for id: StepID in ["refresh-2", "refresh-3"] {
            #expect(try grams(try step(plan, id), .flour) == 50)
            #expect(try step(plan, id).ingredients.first?.grams == 5)
        }
    }

    @Test("refresco de arranque 1:10 al 60 %: 5 g + 50 g de harina + 30 g de agua", arguments: [0.1, nil])
    func firstRefreshTenth(firstInoculum: Double?) throws {
        let plan = try #require(try wheatPlan(options: starterOptions(firstInoculum: firstInoculum),
                                              starter: wheatStarter(lastRefreshed: "2026-11-25")))
        #expect(try step(plan, "refresh-1").ingredients == [
            Ingredient(.starter, grams: 5), Ingredient(.flour, grams: 50), Ingredient(.water, grams: 30),
        ])
    }

    @Test("refresco de arranque 1:5 al 100 %: 5 g + 25 g de harina + 25 g de agua, y más corto que el 1:10")
    func firstRefreshFifth() throws {
        let old = wheatStarter(lastRefreshed: "2026-11-25")
        let plan = try #require(try wheatPlan(options: starterOptions(firstInoculum: 0.2), starter: old))
        let tenth = try #require(try wheatPlan(options: starterOptions(firstInoculum: 0.1), starter: old))
        let first = try step(plan, "refresh-1")
        #expect(first.ingredients == [
            Ingredient(.starter, grams: 5), Ingredient(.flour, grams: 25), Ingredient(.water, grams: 25),
        ])
        #expect(try #require(first.idealMinutes) < (try #require(try step(tenth, "refresh-1").idealMinutes)))
        // El último refresco sale del primero.
        #expect(isClose(try grams(try step(plan, "refresh-2"), .refresh(1)), lastRefreshStarter(flour: wheatFlour())))
    }

    @Test("refresco de arranque 1:2 al 100 %: 5 g + 10 g de harina + 10 g de agua, y más corto que el 1:5")
    func firstRefreshHalf() throws {
        let old = wheatStarter(lastRefreshed: "2026-11-25")
        let plan = try #require(try wheatPlan(options: starterOptions(firstInoculum: 0.5), starter: old))
        let fifth = try #require(try wheatPlan(options: starterOptions(firstInoculum: 0.2), starter: old))
        let first = try step(plan, "refresh-1")
        #expect(first.ingredients == [
            Ingredient(.starter, grams: 5), Ingredient(.flour, grams: 10), Ingredient(.water, grams: 10),
        ])
        #expect(try #require(first.idealMinutes) < (try #require(try step(fifth, "refresh-1").idealMinutes)))
    }

    @Test("sin plan si el último refresco pide más masa madre de la que da el de arranque")
    func firstRefreshTooSmall() throws {
        // El 1:2 da 25 g; un último refresco 1:1:1 para un 20 % pide unos 84 g.
        let options = starterOptions(inoculum: 1, firstInoculum: 0.5)
        #expect(failure(try wheatResult(options: options, starter: wheatStarter(lastRefreshed: "2026-11-25"))) == .notEnoughStarter)
    }

    @Test("un inóculo de arranque que no existe solo cuenta si hay refresco de arranque")
    func oddFirstRefreshOnlyWithWakeUp() throws {
        let odd = starterOptions(firstInoculum: 0.3)
        // Masa madre de ayer: no hay refresco de arranque y la opción no cuenta.
        #expect(try wheatPlan(options: odd) != nil)
        // Masa madre de hace 9 días: sí lo hay, y 0,3 no es un inóculo de arranque.
        #expect(failure(try wheatResult(options: odd, starter: wheatStarter(lastRefreshed: "2026-11-25"))) == .invalidOptions)
    }

    @Test("con 3 g en el tarro se añade un refresco 1:5; con 1 g no hay plan")
    func littleStarter() throws {
        let plan = try #require(try wheatPlan(starter: wheatStarter(grams: 3, lastRefreshed: "2026-11-25")))
        #expect(plan.steps.filter { $0.id.refreshNumber != nil }.map(\.id) == ["refresh-1", "refresh-2", "refresh-3"])
        #expect(try step(plan, "refresh-1").ingredients == [
            Ingredient(.starter, grams: 3), Ingredient(.flour, grams: 15), Ingredient(.water, grams: 15),
        ])
        #expect(try step(plan, "refresh-2").ingredients == [
            Ingredient(.refresh(1), grams: 5), Ingredient(.flour, grams: 50), Ingredient(.water, grams: 30),
        ])
        for step in plan.steps {
            for ingredient in step.ingredients { #expect(ingredient.grams >= 0) }
        }

        #expect(failure(try wheatResult(starter: wheatStarter(grams: 1, lastRefreshed: "2026-11-25"))) == .notEnoughStarter)
    }

    @Test("un pliegue que cae a las 2:00 espera a las 7:30 y la espera anterior se alarga")
    func foldWaitsForGapEnd() throws {
        let start = try at("2026-12-05", 0, 45)
        let night = Gap(weekdays: everyDay, start: TimeOfDay(hour: 2, minute: 0), end: TimeOfDay(hour: 7, minute: 30))
        let request = request(try recipe("wheat"), ferment: .freshYeast, earliest: start, gaps: [night])
        let options = PlanOptions(fermentRatio: 0.01, lastRefreshInoculum: nil, bulkPlace: .ambient, proofPlace: .ambient,
                                  yeastBoost: false)
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))

        let bulk = try step(plan, "bulk")
        #expect(bulk.start == (try at("2026-12-05", 1, 30)))
        // Sin el hueco el primer pliegue iría a las 2:00.
        #expect(try step(plan, "fold-1").start == (try at("2026-12-05", 7, 30)))
        #expect(try step(plan, "fold-2").start == (try at("2026-12-05", 8, 0)))
        #expect(try step(plan, "fold-4").start == (try at("2026-12-05", 9, 0)))
        let ideal = try #require(bulk.idealMinutes)
        #expect(bulk.minutes > ideal)
        #expect(end(bulk) == (try at("2026-12-05", 9, 35)))
    }

    @Test("3 piezas y 1 olla: tres horneados seguidos y el pan listo es el del tercero")
    func morePiecesThanPots() throws {
        let plan = try #require(try wheatPlan(pieces: 3))
        #expect(plan.steps.filter { switch $0.id { case .bake, .oven: true; default: false } }.map(\.id) == [
            "bake-1", "oven-1", "bake-2", "oven-2", "bake-3", "oven-3",
        ])
        for piece in 1...3 {
            let bake = try step(plan, .bake(piece: piece))
            let oven = try step(plan, .oven(piece: piece))
            #expect(bake.kind == .hands && bake.minutes == 5)
            #expect(oven.kind == .oven && oven.minutes == 40 && oven.ovenCelsius == [250, 200])
            #expect(oven.start == end(bake))
            if piece > 1 {
                // 10 min para recalentar la olla; mientras, la pieza espera en la nevera.
                #expect(bake.start == end(try step(plan, .oven(piece: piece - 1))).adding(minutes: 10))
                #expect(bake.place == .fridge)
            }
        }
        #expect(try step(plan, "bake-1").start == end(try step(plan, "proof")))
        let cool = try step(plan, "cool")
        #expect(cool.start == end(try step(plan, "oven-3")))
        #expect(plan.ready == end(cool))
    }

    @Test("centeno: el escaldado va al menos 8 h antes de mezclar, con agua a 90 °C")
    func ryeScald() throws {
        let start = try at("2026-12-04", 8)
        let rye = try recipe("rye")
        let starter = StarterState(id: "centeno", kind: .ryeStarter, grams: 200, hydration: 1, lastRefreshed: "2026-12-03", factor: 1)
        let request = request(rye, ferment: .ryeStarter, earliest: start, starters: [starter])
        // Un refresco 1:1 tarda menos de 8 h: la mezcla la manda el escaldado.
        let options = PlanOptions(fermentRatio: 0.5, lastRefreshInoculum: 1, bulkPlace: .ambient, proofPlace: .ambient,
                                  yeastBoost: false)
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))

        let scald = try step(plan, "scald")
        let mix = try step(plan, "mix")
        #expect(plan.steps.first == scald)
        #expect(scald.start == start && scald.kind == .hands && scald.minutes == 10)
        #expect(scald.waterCelsius == 90)
        #expect(mix.start - scald.start >= 480)
        let flour = 2 * 700 / (1 + 1.01 + 0.0207 + 0.047)
        #expect(isClose(try grams(scald, .flour), 0.15 * flour))
        #expect(isClose(try grams(scald, .water), 0.15 * flour * 2.25))
        #expect(isClose(try grams(mix, .scald), 0.15 * flour * 3.25))
        // La cadena de refrescos se retrasa para que el pico llegue cuando ya se puede mezclar.
        let refresh = try step(plan, "refresh-1")
        #expect(refresh.start.secondsSinceEpoch > end(scald).secondsSinceEpoch)
        #expect(Double(refresh.minutes) <= Double(try #require(refresh.idealMinutes)) * 1.25)
        #expect(try #require(mix.waterCelsius) <= 40)
    }

    @Test("los gramos de la mezcla final cuadran con FinalDough al gramo")
    func finalDoughGrams() throws {
        let plan = try #require(try wheatPlan())
        let flour = wheatFlour()
        let expected = FinalDough.solve(totalFlour: flour, hydration: 0.65, saltRatio: 0.02,
                                        parts: [Composition(weight: 0.2 * flour, hydration: 1)])
        let mix = try step(plan, "mix")
        #expect(mix.ingredients.map(\.kind) == [.starter, .flour, .water, .salt])
        #expect(try grams(mix, .starter).rounded() == (0.2 * flour).rounded())
        #expect(try grams(mix, .flour).rounded() == expected.addedFlour.rounded())
        #expect(try grams(mix, .water).rounded() == expected.addedWater.rounded())
        #expect(try grams(mix, .salt).rounded() == expected.salt.rounded())
        #expect(mix.ingredients.reduce(0) { $0 + $1.grams }.rounded() == 1920)
    }

    @Test("ResumePoint: los pasos hechos no cambian y lo que queda empieza en `at`")
    func resumeKeepsDoneSteps() throws {
        let full = try #require(try wheatPlan())
        let mixIndex = try #require(full.steps.firstIndex { $0.id == "mix" })
        var done = Array(full.steps[...mixIndex])
        // Horas reales distintas de las previstas: se copian tal cual.
        done[0].start = done[0].start.adding(minutes: 20)
        done[2].start = done[2].start.adding(minutes: 35)
        let at = end(done[2]).adding(minutes: 5)
        let resumed = try #require(try wheatPlan(resume: ResumePoint(done: done, at: at, remainingFraction: 1, factorOverride: [:])))

        #expect(Array(resumed.steps.prefix(done.count)) == done)
        #expect(resumed.steps.map(\.id) == full.steps.map(\.id))
        #expect(try step(resumed, "rest").start == at)
        #expect(try step(resumed, "bulk").start == at.adding(minutes: 25))
    }

    // MARK: - Decisiones del controlador

    @Test("ResumePoint: la espera que queda dura lo que tarda el modelo en hacer esa parte desde `at`")
    func resumeRemainingFraction() throws {
        let full = try #require(try wheatPlan(home: steadyHome))
        let bulkIndex = try #require(full.steps.firstIndex { $0.id == "bulk" })
        let bulk = full.steps[bulkIndex]
        let ideal = try #require(bulk.idealMinutes)
        let point = ResumePoint(done: Array(full.steps[..<bulkIndex]), at: bulk.start, remainingFraction: 0.5, factorOverride: [:])
        let resumed = try #require(try wheatPlan(home: steadyHome, resume: point))

        let resumedBulk = try step(resumed, "bulk")
        #expect(resumedBulk.start == bulk.start)
        // La masa empieza más templada que la casa y se va enfriando: la primera mitad va más deprisa
        // que la segunda, así que tarda algo menos de la mitad (y bastante más de una cuarta parte).
        let half = try #require(resumedBulk.idealMinutes)
        #expect(half <= Int((Double(ideal) * 0.5).rounded(.up)))
        #expect(half > ideal / 4)
    }

    @Test("ResumePoint: factorOverride sustituye al factor de ese proceso")
    func resumeFactorOverride() throws {
        let full = try #require(try wheatPlan(home: steadyHome))
        let bulkIndex = try #require(full.steps.firstIndex { $0.id == "bulk" })
        let bulk = full.steps[bulkIndex]
        let ideal = try #require(bulk.idealMinutes)
        let point = ResumePoint(done: Array(full.steps[..<bulkIndex]), at: bulk.start, remainingFraction: 1,
                                factorOverride: [.bulk(.wheatStarter): 2])
        let resumed = try #require(try wheatPlan(home: steadyHome, resume: point))

        // El doble de lento: bastante más de 1,5 veces lo previsto.
        #expect(try #require(try step(resumed, "bulk").idealMinutes) > ideal * 3 / 2)
        // Los otros procesos no cambian.
        #expect(try step(resumed, "proof").idealMinutes == (try step(full, "proof").idealMinutes))
    }

    @Test("ResumePoint: con el refresco hecho, su control va a `at` más lo que queda de la espera")
    func resumeControlAfterDoneRefresh() throws {
        let full = try #require(try wheatPlan(home: steadyHome))
        let refresh = try step(full, "refresh-1")
        let ideal = try #require(refresh.idealMinutes)
        let at = refresh.start.adding(minutes: 180)
        let point = ResumePoint(done: [refresh], at: at, remainingFraction: 0.3, factorOverride: [:])
        let resumed = try #require(try wheatPlan(home: steadyHome, resume: point))

        #expect(resumed.steps.first == refresh)
        let control = try step(resumed, "control-refresh-1")
        #expect(control.start.secondsSinceEpoch > at.secondsSinceEpoch)
        #expect(control.start - at <= ideal / 2)
        #expect(try step(resumed, "mix").start == control.start)
    }

    @Test("los refrescos y las esperas de fermentación llevan su proceso y el factor con el que se previeron")
    func fermentationStepsKeepProcessAndFactor() throws {
        let starter = StarterState(id: "trigo", kind: .wheatStarter, grams: 50, hydration: 1, lastRefreshed: "2026-12-03", factor: 1.2)
        let plan = try #require(try wheatPlan(starter: starter))
        #expect(try step(plan, "refresh-1").process == .refresh(.wheatStarter))
        #expect(try step(plan, "bulk").process == .bulk(.wheatStarter))
        #expect(try step(plan, "proof").process == .finalProof(.wheatStarter))
        for id: StepID in ["refresh-1", "bulk", "proof"] { #expect(try step(plan, id).factor == 1.2) }
        for id: StepID in ["mix", "rest", "shape", "control-bulk", "oven-1", "cool"] {
            #expect(try step(plan, id).process == nil)
            #expect(try step(plan, id).factor == nil)
        }

        // Con factorOverride, el factor que se apunta es el sustituto.
        let refresh = try step(plan, "refresh-1")
        let point = ResumePoint(done: [refresh], at: end(refresh), remainingFraction: 1, factorOverride: [.bulk(.wheatStarter): 2])
        let resumed = try #require(try wheatPlan(starter: starter, resume: point))
        #expect(try step(resumed, "bulk").factor == 2)
        #expect(try step(resumed, "proof").factor == 1.2)
    }

    @Test("ResumePoint: nextWaterTargetOffset baja el objetivo solo del primer paso con agua que no está hecho")
    func resumeWaterTargetOffset() throws {
        let full = try #require(try wheatPlan(home: steadyHome))
        let refresh = try step(full, "refresh-1")

        // Nada hecho: el refresco lleva el agua más fría; la mezcla, la de siempre.
        func fromStart(_ offset: Double) throws -> Plan {
            var point = ResumePoint(done: [], at: refresh.start, remainingFraction: 1, factorOverride: [:])
            point.nextWaterTargetOffset = offset
            return try #require(try wheatPlan(home: steadyHome, resume: point))
        }
        let normal = try fromStart(0)
        let cooler = try fromStart(-2)
        #expect(try #require(try step(cooler, "refresh-1").waterCelsius) < (try #require(try step(normal, "refresh-1").waterCelsius)) - 2)
        #expect(isClose(cooler.doughCelsius, normal.doughCelsius, digits: 6))

        // Con el refresco y su control hechos, el siguiente con agua es la mezcla: la masa queda 2 °C más fría.
        let controlIndex = try #require(full.steps.firstIndex { $0.id == "control-refresh-1" })
        func afterRefresh(_ offset: Double) throws -> Plan {
            var point = ResumePoint(done: Array(full.steps[...controlIndex]), at: full.steps[controlIndex].start, remainingFraction: 1,
                                    factorOverride: [:])
            point.nextWaterTargetOffset = offset
            return try #require(try wheatPlan(home: steadyHome, resume: point))
        }
        let warmMix = try afterRefresh(0)
        let coolMix = try afterRefresh(-2)
        #expect(isClose(coolMix.doughCelsius, warmMix.doughCelsius - 2, digits: 6))
        #expect(try #require(try step(coolMix, "mix").waterCelsius) < (try #require(try step(warmMix, "mix").waterCelsius)) - 2)
    }

    @Test("un paso lleva control solo si la receta lo define, con sus señales y al final de la espera")
    func controlsOnlyWhereRecipeDefinesThem() throws {
        let wheatRecipe = try recipe("wheat")
        let wheat = try #require(try wheatPlan())
        #expect(wheat.steps.filter { $0.kind == .control }.map(\.id) == ["control-refresh-1", "control-bulk"])
        let refreshControl = try step(wheat, "control-refresh-1")
        #expect(refreshControl.action == .control("refresh-1"))
        #expect(refreshControl.minutes == 0)
        #expect(refreshControl.signals == wheatRecipe.controls.first { $0.after == .refresh }?.signals)
        #expect(refreshControl.start == end(try step(wheat, "refresh-1")))
        #expect(try step(wheat, "control-bulk").start == end(try step(wheat, "bulk")))

        let start = try at("2026-12-04", 8)
        let ryeRecipe = try recipe("rye")
        let starter = StarterState(id: "centeno", kind: .ryeStarter, grams: 100, hydration: 1, lastRefreshed: "2026-12-03", factor: 1)
        let options = PlanOptions(fermentRatio: 0.5, lastRefreshInoculum: 0.2, bulkPlace: .ambient, proofPlace: .ambient,
                                  yeastBoost: false)
        let rye = try #require(PlanBuilder.build(request(ryeRecipe, ferment: .ryeStarter, earliest: start, starters: [starter]),
                                                 options: options, start: start, resume: nil))
        #expect(rye.steps.map(\.id) == [
            "scald", "refresh-1", "control-refresh-1", "mix", "rest", "shape", "moldProof", "control-moldProof",
            "bake-1", "bake-2", "oven-1", "oven-2", "control-oven-2", "cool",
        ])
        // El control de la masa madre de centeno, a la hora de la mezcla y con sus señales.
        #expect(try step(rye, "control-refresh-1").start == (try step(rye, "mix")).start)
        #expect(try step(rye, "control-refresh-1").signals == ryeRecipe.controls.first { $0.after == .refresh }?.signals)
        // Dos moldes: las dos piezas al horno a la vez, y el control tras el horno del último pan.
        #expect(try step(rye, "oven-1").start == (try step(rye, "oven-2").start))
        #expect(try step(rye, "control-oven-2").start == end(try step(rye, "oven-2")))
        #expect(try step(rye, "control-oven-2").signals == ["El centro llega a 98 °C"])
    }

    @Test("fermento de víspera: 200/120/1 por 500 g de harina, y la mezcla al acabar su espera")
    func yeastPreferment() throws {
        let start = try at("2026-12-04", 8)
        let request = request(try recipe("wheat"), ferment: .yeastPreferment, earliest: start)
        let options = PlanOptions(fermentRatio: 0.642, lastRefreshInoculum: nil, bulkPlace: .ambient, proofPlace: .ambient,
                                  yeastBoost: false)
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        let flour = wheatFlour()

        let preferment = try step(plan, "preferment")
        #expect(plan.steps.first == preferment)
        #expect(preferment.action == .preferment && preferment.kind == .hands)
        #expect(preferment.ingredients.map(\.kind) == [.flour, .water, .freshYeast])
        #expect(isClose(try grams(preferment, .flour), 0.4 * flour))
        #expect(isClose(try grams(preferment, .water), 0.24 * flour))
        #expect(isClose(try grams(preferment, .freshYeast), 0.002 * flour))
        #expect(preferment.idealMinutes != nil)

        let mix = try step(plan, "mix")
        #expect(mix.start == end(preferment))
        #expect(mix.ingredients.first?.kind == .preferment)
        #expect(isClose(try grams(mix, .preferment), 0.642 * flour))
    }

    @Test("yeastBoost: 2,5 g de levadura fresca por kilo de harina y bloque y fermentación final × 0,75")
    func yeastBoost() throws {
        let normal = try #require(try wheatPlan(home: steadyHome))
        let boosted = try #require(try wheatPlan(home: steadyHome, options: starterOptions(yeastBoost: true)))

        #expect(isClose(try grams(try step(boosted, "mix"), .freshYeast), 2.5 * wheatFlour() / 1000))
        #expect(try step(normal, "mix").ingredients.allSatisfy { $0.kind != .freshYeast })
        for id: StepID in ["bulk", "proof"] {
            let ideal = try #require(try step(normal, id).idealMinutes)
            #expect(try step(boosted, id).idealMinutes == Int((Double(ideal) * 0.75).rounded(.up)))
        }
    }

    @Test("fermentación final en la nevera: los minutos elegidos dentro del rango de la receta, o el mínimo")
    func fridgeProof() throws {
        let chosen = try #require(try wheatPlan(options: starterOptions(proofPlace: .fridge, fridgeProofMinutes: 600)))
        let proof = try step(chosen, "proof")
        #expect(proof.place == .fridge)
        #expect(proof.idealMinutes == 600)
        #expect(proof.minutes >= 600)

        let minimum = try #require(try wheatPlan(options: starterOptions(proofPlace: .fridge)))
        #expect(try step(minimum, "proof").idealMinutes == 8 * 60)

        // Fuera del rango de 8–14 h no hay plan; el centeno no admite la nevera.
        #expect(try wheatPlan(options: starterOptions(proofPlace: .fridge, fridgeProofMinutes: 15 * 60)) == nil)
        let start = try at("2026-12-04", 8)
        let starter = StarterState(id: "centeno", kind: .ryeStarter, grams: 100, hydration: 1, lastRefreshed: "2026-12-03", factor: 1)
        let options = PlanOptions(fermentRatio: 0.5, lastRefreshInoculum: 0.2, bulkPlace: .ambient, proofPlace: .fridge,
                                  yeastBoost: false)
        #expect(PlanBuilder.build(request(try recipe("rye"), ferment: .ryeStarter, earliest: start, starters: [starter]),
                                  options: options, start: start, resume: nil) == nil)
    }

    @Test("ningún paso con manos, control ni horno cae en un hueco")
    func handsNeverInGaps() throws {
        let start = try at("2026-12-04", 18)
        let sleep = Gap(weekdays: everyDay, start: TimeOfDay(hour: 23, minute: 30), end: TimeOfDay(hour: 7, minute: 30))
        let work = Gap(weekdays: [1, 2, 3, 4, 5], start: TimeOfDay(hour: 9, minute: 0), end: TimeOfDay(hour: 17, minute: 0))
        let request = request(try recipe("wheat"), ferment: .wheatStarter, pieces: 3, earliest: start, gaps: [sleep, work],
                              starters: [wheatStarter()])
        let plan = try #require(PlanBuilder.build(request, options: starterOptions(), start: start, resume: nil))
        let spans = blockedSpans([sleep, work], extra: [], from: start, to: start.adding(minutes: 72 * 60), utcOffset: { _ in 3600 })

        for step in plan.steps where step.kind != .wait {
            let presence = Span(start: step.start, end: step.start.adding(minutes: max(step.attendedMinutes, 1)))
            #expect(!spans.contains { $0.overlaps(presence) }, "\(step.id) cae en un hueco")
        }
        // Lo que no se puede hacer de noche se hace al acabar el hueco: la espera anterior se alarga.
        let refresh = try step(plan, "refresh-1")
        #expect(refresh.minutes > (try #require(refresh.idealMinutes)))
    }

    @Test("sin plan si las partes traen más harina que la masa entera")
    func negativeGrams() throws {
        // 250 % de masa madre trae más harina que toda la masa; el tarro sí tiene bastante.
        let options = starterOptions(ratio: 2.5, inoculum: 1)
        #expect(failure(try wheatResult(options: options, starter: wheatStarter(grams: 5000))) == .negativeGrams)
        #expect(try wheatPlan(options: options, starter: wheatStarter(grams: 5000)) == nil)
    }

    @Test("sin plan si una fermentación pasa de 48 h")
    func fermentationTooLong() throws {
        // Una levadura 30 veces más lenta de lo normal: el bloque pasa de 48 h.
        let start = try at("2026-12-04", 8)
        let request = request(try recipe("wheat"), ferment: .freshYeast, earliest: start, yeastFactor: 30)
        let options = PlanOptions(fermentRatio: 0.004, lastRefreshInoculum: nil, bulkPlace: .ambient, proofPlace: .ambient,
                                  yeastBoost: false)
        #expect(failure(PlanBuilder.attempt(request, options: options, start: start, resume: nil)) == .fermentationTooLong)
        #expect(PlanBuilder.build(request, options: options, start: start, resume: nil) == nil)
    }

    @Test("sin plan si el tarro no tiene la masa madre que pide el único refresco")
    func notEnoughStarter() throws {
        // Refrescada hace 2 días: un solo refresco de unos 23 g, y en el tarro hay 10.
        let starter = wheatStarter(grams: 10, lastRefreshed: "2026-12-02")
        #expect(failure(try wheatResult(starter: starter)) == .notEnoughStarter)
        #expect(try wheatPlan(starter: wheatStarter(grams: 30, lastRefreshed: "2026-12-02")) != nil)
    }

    @Test("un formado que no cabe antes del sueño retrasa el control y alarga el bloque")
    func controlWaitsWithNextHandsStep() throws {
        let (free, options, start) = try wheatYeastRequest()
        let unblocked = try #require(PlanBuilder.build(free, options: options, start: start, resume: nil))
        let control = try step(unblocked, "control-bulk").start
        // Un hueco 10 min después del control: el formado (30 min) ya no cabe.
        let gapEnd = control.adding(minutes: 8 * 60)
        let (request, _, _) = try wheatYeastRequest(extra: [Span(start: control.adding(minutes: 10), end: gapEnd)])
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))

        let bulk = try step(plan, "bulk")
        #expect(try step(plan, "shape").start == gapEnd)
        #expect(try step(plan, "control-bulk").start == gapEnd)
        #expect(end(bulk) == gapEnd)
        #expect(bulk.minutes > (try #require(bulk.idealMinutes)))
    }

    @Test("centeno: un horno que no cabe antes de un hueco retrasa el control del molde y alarga la espera")
    func ryeControlWaitsWithBake() throws {
        let (free, options, start) = try ryeRequest()
        let unblocked = try #require(PlanBuilder.build(free, options: options, start: start, resume: nil))
        let control = try step(unblocked, "control-moldProof").start
        // Meter dos piezas y hornear 70 min no cabe antes del hueco.
        let gapEnd = control.adding(minutes: 6 * 60)
        let (request, _, _) = try ryeRequest(extra: [Span(start: control.adding(minutes: 30), end: gapEnd)])
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))

        let proof = try step(plan, "moldProof")
        #expect(try step(plan, "bake-1").start == gapEnd)
        #expect(try step(plan, "control-moldProof").start == gapEnd)
        #expect(end(proof) == gapEnd)
        #expect(proof.minutes > (try #require(proof.idealMinutes)))
    }

    @Test("la fermentación final parte de como acabó el bloque, no de la temperatura de la mezcla")
    func proofStartsWhereBulkEnded() throws {
        // Casa a 22 °C y masa a 25 °C: el bloque se va enfriando; la fermentación final sigue desde
        // donde quedó (algo por encima de 22 °C), más fría que la media del bloque.
        let plan = try #require(try wheatPlan(home: steadyHome))
        let bulk = try #require(try step(plan, "bulk").meanCelsius)
        let proof = try #require(try step(plan, "proof").meanCelsius)
        #expect(bulk > 22)
        #expect(proof > 22 && proof < bulk)
    }

    @Test("un plan de más de 72 h tampoco pone manos en el sueño del tercer día")
    func gapsBeyondThreeDays() throws {
        let start = try at("2026-12-04", 18)
        let sleep = Gap(weekdays: everyDay, start: TimeOfDay(hour: 23, minute: 30), end: TimeOfDay(hour: 7, minute: 30))
        // Dos refrescos de una masa madre lenta, 14 h en la nevera y 18 piezas con una olla: el
        // horneado empieza el lunes a las 7:30 y llega a la noche del lunes, pasadas las 72 h.
        let slow = StarterState(id: "trigo", kind: .wheatStarter, grams: 50, hydration: 1, lastRefreshed: "2026-11-25", factor: 1.5)
        let request = request(try recipe("wheat"), ferment: .wheatStarter, pieces: 18, earliest: start, gaps: [sleep],
                              starters: [slow])
        let options = starterOptions(ratio: 0.15, inoculum: 0.1, proofPlace: .fridge, fridgeProofMinutes: 14 * 60)
        let result = PlanBuilder.attempt(request, options: options, start: start, resume: nil)
        let plan = try #require(try? result.get(), "\(String(describing: failure(result)))")
        #expect(plan.ready - start > 72 * 60, "\(plan.ready - start) min")
        // La última pieza se hornea tras el sueño del lunes al martes.
        #expect(try step(plan, "bake-18").start.localDate == "2026-12-08")

        let spans = blockedSpans([sleep], extra: [], from: start, to: start.adding(minutes: 7 * 24 * 60), utcOffset: { _ in 3600 })
        for step in plan.steps where step.kind != .wait {
            let presence = Span(start: step.start, end: step.start.adding(minutes: max(step.attendedMinutes, 1)))
            #expect(!spans.contains { $0.overlaps(presence) }, "\(step.id) cae en un hueco")
        }
    }

    @Test("ResumePoint: con la pieza ya en el horno, lo siguiente espera a que salga")
    func resumeDuringOven() throws {
        let full = try #require(try wheatPlan(home: steadyHome))
        let bakeIndex = try #require(full.steps.firstIndex { $0.id == "bake-1" })
        let oven = try step(full, "oven-1")
        let point = ResumePoint(done: Array(full.steps[...bakeIndex]), at: oven.start.adding(minutes: 20),
                                remainingFraction: 1, factorOverride: [:])
        let resumed = try #require(try wheatPlan(home: steadyHome, resume: point))

        #expect(try step(resumed, "oven-1") == oven)
        #expect(try step(resumed, "bake-2").start == end(oven).adding(minutes: 10))
        #expect(resumed.ready == full.ready)
    }

    @Test("centeno con el escaldado hecho: el refresco empieza en `at` o después y no se alarga más de un 25 %",
          arguments: [6 * 60, 2 * 60])
    func ryeResumeAfterScald(hoursAfterScaldInMinutes: Int) throws {
        let start = try at("2026-12-04", 8)
        let starter = StarterState(id: "centeno", kind: .ryeStarter, grams: 200, hydration: 1, lastRefreshed: "2026-12-03", factor: 1)
        let request = request(try recipe("rye"), ferment: .ryeStarter, earliest: start, starters: [starter])
        let options = PlanOptions(fermentRatio: 0.5, lastRefreshInoculum: 1, bulkPlace: .ambient, proofPlace: .ambient,
                                  yeastBoost: false)
        let full = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        let scald = try step(full, "scald")
        let resumeAt = end(scald).adding(minutes: hoursAfterScaldInMinutes)
        let point = ResumePoint(done: [scald], at: resumeAt, remainingFraction: 1, factorOverride: [:])
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: point))

        #expect(plan.steps.first == scald)
        let refresh = try step(plan, "refresh-1")
        let ideal = try #require(refresh.idealMinutes)
        #expect(refresh.start.secondsSinceEpoch >= resumeAt.secondsSinceEpoch)
        #expect(Double(refresh.minutes) <= Double(ideal) * 1.25)
        // El pico llega cuando ya se puede mezclar, con el margen de la rejilla de 15 min.
        #expect(refresh.minutes - ideal <= 30, "se alarga \(refresh.minutes - ideal) min")
        #expect(try step(plan, "mix").start - scald.start >= 480)
    }

    @Test("una fermentación con factor 0 no es «más de 48 h»: es entrada inválida")
    func invalidFermentationInput() throws {
        let start = try at("2026-12-04", 8)
        let request = request(try recipe("wheat"), ferment: .freshYeast, earliest: start, yeastFactor: 0)
        let options = PlanOptions(fermentRatio: 0.01, lastRefreshInoculum: nil, bulkPlace: .ambient, proofPlace: .ambient,
                                  yeastBoost: false)
        #expect(failure(PlanBuilder.attempt(request, options: options, start: start, resume: nil)) == .invalidInput)
        #expect(PlanBuilder.build(request, options: options, start: start, resume: nil) == nil)
    }

    // MARK: - Cambio de hora

    /// España en 2026: verano (+2 h) desde el 29 de marzo, invierno (+1 h) desde el 25 de octubre.
    private let spain2026 = UTCOffsets([(from: "2026-03-29", seconds: 7200), (from: "2026-10-25", seconds: 3600)])

    @Test("noche del 24 al 25 de octubre: el sueño 23:30–7:30 local se respeta y el plan dice las horas locales de cada día")
    func daylightSavingPlan() throws {
        // Levadura al 1 % el sábado 24 a las 20:00 (+2 h): el bloque acaba de noche y el formado
        // espera al final del sueño, que el domingo es a las 7:30 de invierno.
        let start = try instant("2026-10-24", 20, offset: 7200)
        let sleep = Gap(weekdays: everyDay, start: TimeOfDay(hour: 23, minute: 30), end: TimeOfDay(hour: 7, minute: 30))
        let wheat = try recipe("wheat")
        let request = PlanRequest(
            recipe: wheat, ferment: .freshYeast, pieces: 2, pieceWeight: wheat.pieceWeight, vessel: .pot, anchor: .startAt(start),
            earliestStart: start, home: Home(day: 22, night: 19, ovenLight: 27), gaps: [sleep], extraBlocked: [],
            equipment: Equipment(pots: 1, molds: []), starters: [], yeastFactor: 1, utcOffsets: spain2026)
        let options = PlanOptions(fermentRatio: 0.01, lastRefreshInoculum: nil, bulkPlace: .ambient, proofPlace: .ambient,
                                  yeastBoost: false)
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))

        // Cada hora va con la diferencia con UTC de su día.
        for step in plan.steps {
            #expect(step.start.utcOffsetSeconds == spain2026.seconds(on: step.start.localDate),
                    "\(step.id) a las \(step.start.localTime) con \(step.start.utcOffsetSeconds)")
        }
        let shape = try step(plan, "shape")
        #expect(shape.start == (try instant("2026-10-25", 7, 30, offset: 3600)))
        #expect(shape.start.localTime == (hour: 7, minute: 30, second: 0))
        let spans = blockedSpans([sleep], extra: [], from: start, to: start.adding(minutes: 48 * 60), utcOffset: spain2026.seconds(on:))
        for step in plan.steps where step.kind != .wait {
            let presence = Span(start: step.start, end: step.start.adding(minutes: max(step.attendedMinutes, 1)))
            #expect(!spans.contains { $0.overlaps(presence) }, "\(step.id) cae en el sueño")
        }
    }

    @Test("la noche del cambio de hora la casa está a la temperatura de noche de 22:00 a 8:00 locales")
    func daylightSavingNightTemperature() throws {
        let fermentation = Fermentation(process: .bulk(.freshYeast), inoculum: 0.01, hydration: 0.65, place: .ambient,
                                        initialCelsius: 25, initialAt: try instant("2026-10-24", 12, offset: 7200), grams: 1000,
                                        factor: 1, coldStartDays: nil)
        let home = Home(day: 22, night: 19, ovenLight: 27)
        let temperature = fermentation.surroundings(home: home, offsets: spain2026)
        // Instantes escritos con la diferencia de verano, como los da `adding(minutes:)` desde el sábado.
        #expect(temperature(try instant("2026-10-24", 21, 59, offset: 7200)) == 22)
        #expect(temperature(try instant("2026-10-24", 22, offset: 7200)) == 19)
        // 8:59 de verano son las 7:59 de invierno: todavía de noche.
        #expect(temperature(try instant("2026-10-25", 8, 59, offset: 7200)) == 19)
        // 9:00 de verano son las 8:00 de invierno: ya de día.
        #expect(temperature(try instant("2026-10-25", 9, offset: 7200)) == 22)
    }

    @Test("un plan se guarda y se lee en JSON sin perder nada")
    func codableRoundTrip() throws {
        let plan = try #require(try wheatPlan())
        let data = try JSONEncoder().encode(plan)
        #expect(try JSONDecoder().decode(Plan.self, from: data) == plan)
    }
}
