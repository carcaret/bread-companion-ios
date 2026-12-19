@testable import Domain
import Foundation
import Testing

/// Llevar una espera a otro sitio con el pan en marcha: «Al horno con luz» en una espera a
/// temperatura ambiente y «A la nevera» en la fermentación final. Lo contrario de «Sin horno»
/// (`WithoutOvenLightTests`), con el mismo mecanismo: la petición lo pide desde ahora y, si la masa
/// ya estaba esperando fuera, entra en ese momento (`Bake.placeFrom`).
@Suite("Al horno con luz y a la nevera")
struct PlaceChangeTests {
    // El 2026-10-02 es viernes. Hora de verano (+2 h).
    private let offset = 7200
    private let sleep = Gap(weekdays: everyDay, start: TimeOfDay(hour: 23, minute: 30), end: TimeOfDay(hour: 7, minute: 30))

    private func at(_ date: LocalDate, _ hour: Int, _ minute: Int = 0) throws -> Instant {
        try instant(date, hour, minute, offset: offset)
    }

    /// Trigo con masa madre en olla, 2 × 960 g, en una casa fría (19 °C de día, 17 °C de noche):
    /// dos refrescos (9 días en la nevera), listo el sábado a las 20:00. Con levadura fresca, todo
    /// el viernes de día: amasar a las 7:30 y la fermentación final a mediodía.
    private func request(recipeID: String = "wheat", ferment: FermentKind? = nil, fridgeProofForced: Bool = false) throws -> PlanRequest {
        let rye = recipeID == "rye"
        let ferment = ferment ?? (rye ? .ryeStarter : .wheatStarter)
        let earliest = ferment.isStarter ? try at("2026-10-02", 11, 30) : try at("2026-10-02", 7, 30)
        return PlanRequest(
            recipe: try recipe(recipeID), ferment: ferment, pieces: 2, pieceWeight: rye ? 700 : 960,
            vessel: rye ? .mold(cm: 20) : .pot, anchor: .readyBy(try at("2026-10-03", 20)), earliestStart: earliest,
            home: Home(day: 19, night: 17, ovenLight: 27), gaps: [sleep], extraBlocked: [],
            equipment: Equipment(pots: 1, molds: [20, 20]),
            starters: [StarterState(id: "masa", kind: rye ? .ryeStarter : .wheatStarter, grams: 15, hydration: 1,
                                    lastRefreshed: "2026-09-23", factor: 1)],
            yeastFactor: 1, utcOffsets: UTCOffsets(fixed: offset), fridgeProofForced: fridgeProofForced)
    }

    /// Todo a temperatura ambiente, aunque la casa esté fría.
    private func ambientOptions(_ ferment: FermentKind) -> PlanOptions {
        guard ferment.isStarter else {
            return PlanOptions(fermentRatio: 0.01, lastRefreshInoculum: nil, bulkPlace: .ambient, proofPlace: .ambient, yeastBoost: false)
        }
        return PlanOptions(fermentRatio: 0.2, lastRefreshInoculum: 0.2, bulkPlace: .ambient, proofPlace: .ambient, yeastBoost: false,
                           firstRefreshInoculum: 0.2)
    }

    private func step(_ plan: Plan, _ id: StepID) throws -> PlannedStep {
        try #require(plan.steps.first { $0.id == id })
    }

    /// La horneada con todo fuera, empezada lo antes posible y seguida al pie de la letra hasta
    /// `last` (incluido).
    private func bake(upTo last: StepID, ferment: FermentKind = .wheatStarter) throws -> Bake {
        let request = try self.request(ferment: ferment)
        let plan = try #require(PlanBuilder.build(request, options: ambientOptions(ferment), start: request.earliestStart, resume: nil))
        var bake = Bake(id: "horneada", request: request, plan: plan)
        for id in plan.steps.map(\.id) {
            let step = try step(bake.plan, id)
            switch step.kind {
            case .hands: bake = BakeEngine.markDone(bake, stepID: id, at: step.start.adding(minutes: step.attendedMinutes)).0
            case .control: bake = BakeEngine.answer(bake, stepID: id, .ready, at: step.start).0
            case .wait, .oven: break
            }
            if id == last { break }
        }
        return bake
    }

    // MARK: - Al horno con luz

    @Test("«Al horno con luz» solo en una espera fuera que admite el horno, con el horno calentando y sin acabar")
    func canGoToOvenLight() throws {
        let bake = try bake(upTo: "mix")
        let now = try step(bake.plan, "bulk").start.adding(minutes: 30)
        #expect(BakeEngine.canGoToOvenLight(bake, stepID: "bulk", at: now))
        #expect(BakeEngine.canGoToOvenLight(bake, stepID: "proof", at: now))
        // El refresco de víspera nunca va al horno; los pasos que no son esperas, tampoco.
        #expect(!BakeEngine.canGoToOvenLight(bake, stepID: "refresh-1", at: now))
        for id: StepID in ["mix", "shape", "rest", "fold-1", "bake-1", "control-bulk"] {
            #expect(!BakeEngine.canGoToOvenLight(bake, stepID: id, at: now), "\(id)")
        }
        // Acabado el bloque (formado hecho), ya no.
        let shaped = try self.bake(upTo: "shape")
        #expect(!BakeEngine.canGoToOvenLight(shaped, stepID: "bulk", at: now))
        // Si el horno no calienta más que la casa, no se ofrece.
        var warm = bake
        warm.request = PlanRequest(
            recipe: bake.request.recipe, ferment: bake.request.ferment, pieces: 2, pieceWeight: 960, vessel: .pot,
            anchor: bake.request.anchor, earliestStart: bake.request.earliestStart, home: Home(day: 28, night: 24, ovenLight: 27),
            gaps: [sleep], extraBlocked: [], equipment: bake.request.equipment, starters: bake.request.starters, yeastFactor: 1,
            utcOffsets: bake.request.utcOffsets)
        #expect(!BakeEngine.canGoToOvenLight(warm, stepID: "bulk", at: now))
    }

    @Test("«Al horno con luz» a mitad del bloque: entra ahora, acaba antes y mueve lo que va detrás")
    func bulkIntoOvenLightHalfway() throws {
        let bake = try bake(upTo: "mix")
        let bulk = try step(bake.plan, "bulk")
        let now = bulk.start.adding(minutes: 60)
        let (after, changes) = BakeEngine.toOvenLight(bake, stepID: "bulk", at: now)

        #expect(after.placeFrom == ["bulk": now])
        #expect(after.request.ovenLightForced.contains(.bulk))
        let moved = try step(after.plan, "bulk")
        #expect(moved.start == bulk.start && moved.place == .ovenLight)
        // Más corto que fuera, pero no tanto como entero en el horno: la masa se templa poco a poco.
        #expect(try #require(moved.idealMinutes) < (try #require(bulk.idealMinutes)))
        #expect(try step(after.plan, "control-bulk").start < (try step(bake.plan, "control-bulk").start))
        #expect(try step(after.plan, "shape").start < (try step(bake.plan, "shape").start))
        #expect(!changes.isEmpty)
        // Desde ahora está en el horno: el aviso de Home Assistant cuenta desde que entra.
        #expect(BakeEngine.ovenLightStays(after) == [OvenLightStay(stepID: "bulk", from: now, until: nil)])
        #expect(!BakeEngine.canGoToOvenLight(after, stepID: "bulk", at: now))
    }

    @Test("«Sí» a la hora que da el plan tras meterlo al horno no enseña nada: lo previsto cuenta los minutos de cada sitio")
    func learningAfterOvenLight() throws {
        let bake = try bake(upTo: "mix")
        let now = try step(bake.plan, "bulk").start.adding(minutes: 60)
        let (moved, _) = BakeEngine.toOvenLight(bake, stepID: "bulk", at: now)
        let control = try step(moved.plan, "control-bulk")
        let (answered, changes) = BakeEngine.answer(moved, stepID: "control-bulk", .ready, at: control.start)

        #expect(changes.isEmpty)
        #expect(answered.factorOverride.isEmpty)
        #expect(SpeedLearning.learn(from: answered).starters[0].factor == 1)
    }

    @Test("«Al horno con luz» antes de que empiece: esa espera va al horno desde el principio, sin entrar a mitad")
    func proofIntoOvenLightBeforeItStarts() throws {
        let bake = try bake(upTo: "mix", ferment: .freshYeast)
        let now = try step(bake.plan, "bulk").start.adding(minutes: 30)
        let (after, changes) = BakeEngine.toOvenLight(bake, stepID: "proof", at: now)

        #expect(after.placeFrom.isEmpty)
        #expect(try step(after.plan, "proof").place == .ovenLight)
        // El bloque, que va por la mitad, no vuelve a empezar.
        #expect(try step(after.plan, "bulk").start == (try step(bake.plan, "bulk").start))
        #expect(after.plan.steps.contains { $0.action == .preheat })
        #expect(!changes.isEmpty)
    }

    @Test("«Al horno con luz» en el segundo refresco ya mezclado: entra ahora y su control se adelanta")
    func refreshIntoOvenLight() throws {
        let bake = try bake(upTo: "refresh-2")
        let refresh = try step(bake.plan, "refresh-2")
        let now = refresh.start.adding(minutes: 30)
        #expect(BakeEngine.canGoToOvenLight(bake, stepID: "refresh-2", at: now))
        let (after, _) = BakeEngine.toOvenLight(bake, stepID: "refresh-2", at: now)

        #expect(after.placeFrom == ["refresh-2": now])
        #expect(try step(after.plan, "refresh-2").place == .ovenLight)
        #expect(try step(after.plan, "control-refresh-2").start < (try step(bake.plan, "control-refresh-2").start))
    }

    // MARK: - A la nevera

    @Test("pedir la nevera al crear el plan da la fermentación final en la nevera")
    func fridgeAtPlanTime() throws {
        let request = try request(fridgeProofForced: true)
        let plan: Plan
        switch Planner.plan(request) {
        case .plan(let chosen): plan = chosen
        case .noFit(let closest, _): plan = try #require(closest)
        }
        #expect(try step(plan, "proof").place == .fridge)
        #expect(plan.options.proofPlace == .fridge)
        // Sin pedirla, la app no la elige en esta casa.
        if case .plan(let free) = Planner.plan(try self.request()) { #expect(try step(free, "proof").place != .fridge) }
    }

    @Test("«A la nevera» a mitad de la fermentación final: entra ahora y el horno va a las horas que tocan en la nevera")
    func proofIntoFridgeHalfway() throws {
        let bake = try bake(upTo: "shape", ferment: .freshYeast)
        let proof = try step(bake.plan, "proof")
        let now = proof.start.adding(minutes: 30)
        #expect(BakeEngine.canGoToFridge(bake, stepID: "proof", at: now))
        let (after, changes) = BakeEngine.toFridge(bake, stepID: "proof", at: now)

        #expect(after.placeFrom == ["proof": now])
        #expect(after.request.fridgeProofForced)
        let moved = try step(after.plan, "proof")
        #expect(moved.start == proof.start && moved.place == .fridge)
        let hours = try #require(bake.request.recipe.rules.fridgeProofHours)
        let inFridge = try step(after.plan, "bake-1").start - now
        #expect(Double(inFridge) >= hours.lowerBound * 60, "\(inFridge) min en la nevera")
        #expect(try step(after.plan, "bake-1").place == .fridge)
        #expect(!after.plan.steps.contains { $0.action == .preheat })
        #expect(!changes.isEmpty)
        #expect(!BakeEngine.canGoToFridge(after, stepID: "proof", at: now))
    }

    @Test("«A la nevera» solo en la fermentación final de una receta que la admite y que no ha acabado")
    func canGoToFridge() throws {
        let bake = try bake(upTo: "mix")
        let now = try step(bake.plan, "bulk").start
        #expect(BakeEngine.canGoToFridge(bake, stepID: "proof", at: now))
        #expect(!BakeEngine.canGoToFridge(bake, stepID: "bulk", at: now))
        let baked = try self.bake(upTo: "bake-1")
        #expect(!BakeEngine.canGoToFridge(baked, stepID: "proof", at: now))
        // El centeno no fermenta en la nevera.
        let rye = try self.request(recipeID: "rye")
        let rule = rye.recipe.rules.fridgeProofHours
        #expect(rule == nil)
        #expect(!rye.allowsFridgeProof)
        if case .plan(let plan) = Planner.plan(rye) {
            let ryeBake = Bake(id: "centeno", request: rye, plan: plan)
            for step in plan.steps { #expect(!BakeEngine.canGoToFridge(ryeBake, stepID: step.id, at: now)) }
        }
    }
}
