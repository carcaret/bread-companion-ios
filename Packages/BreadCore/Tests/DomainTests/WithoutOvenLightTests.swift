@testable import Domain
import Foundation
import Testing

/// «Sin horno»: poder usar el horno con la luz no quiere decir poder usarlo cuando toca. Antes de
/// empezar se quita por espera (`PlanRequest.ovenLightRefused`); con el pan en marcha, de una espera
/// («Este paso») o de todo lo que queda («Todo el pan»), también con la masa ya dentro: sale en ese
/// momento y lo que falta va enfriándose en la encimera.
@Suite("Sin horno")
struct WithoutOvenLightTests {
    // El 2026-10-02 es viernes. Hora de verano (+2 h).
    private let offset = 7200
    private let sleep = Gap(weekdays: everyDay, start: TimeOfDay(hour: 23, minute: 30), end: TimeOfDay(hour: 7, minute: 30))

    private func at(_ date: LocalDate, _ hour: Int, _ minute: Int = 0) throws -> Instant {
        try instant(date, hour, minute, offset: offset)
    }

    /// Trigo con masa madre en olla, 2 × 960 g, en una casa fría (19 °C de día, 17 °C de noche):
    /// dos refrescos (9 días en la nevera), listo el sábado a las 16:00.
    private func request(refused: Set<OvenLightUse> = [], forced: Set<OvenLightUse> = []) throws -> PlanRequest {
        PlanRequest(
            recipe: try recipe("wheat"), ferment: .wheatStarter, pieces: 2, pieceWeight: 960, vessel: .pot,
            anchor: .readyBy(try at("2026-10-03", 16)), earliestStart: try at("2026-10-02", 11, 30),
            home: Home(day: 19, night: 17, ovenLight: 27), gaps: [sleep], extraBlocked: [], equipment: Equipment(pots: 1, molds: []),
            starters: [StarterState(id: "trigo", kind: .wheatStarter, grams: 15, hydration: 1, lastRefreshed: "2026-09-23", factor: 1)],
            yeastFactor: 1, utcOffsets: UTCOffsets(fixed: offset), ovenLightRefused: refused, ovenLightForced: forced)
    }

    /// El bloque y la fermentación final en el horno con la luz.
    private func ovenOptions() -> PlanOptions {
        PlanOptions(fermentRatio: 0.2, lastRefreshInoculum: 0.2, bulkPlace: .ovenLight, proofPlace: .ovenLight, yeastBoost: false,
                    firstRefreshInoculum: 0.2)
    }

    private func step(_ plan: Plan, _ id: StepID) throws -> PlannedStep {
        try #require(plan.steps.first { $0.id == id })
    }

    /// La horneada con esas opciones, seguida al pie de la letra hasta la mezcla (incluida).
    private func bakeUpToMix() throws -> Bake {
        let request = try request()
        let plan = try #require(PlanBuilder.build(request, options: ovenOptions(), start: try at("2026-10-02", 11, 30), resume: nil))
        var bake = Bake(id: "horneada", request: request, plan: plan)
        for id in plan.steps.map(\.id) {
            let step = try step(bake.plan, id)
            switch step.kind {
            case .hands: bake = BakeEngine.markDone(bake, stepID: id, at: step.start.adding(minutes: step.attendedMinutes)).0
            case .control: bake = BakeEngine.answer(bake, stepID: id, .ready, at: step.start).0
            case .wait, .oven: break
            }
            if id == .mix { break }
        }
        return bake
    }

    // MARK: - Qué esperas van al horno

    @Test("los refrescos del día, el bloque y la fermentación (final o en molde) pueden ir al horno; nada más")
    func uses() {
        #expect(OvenLightUse(.refresh(2)) == .refresh)
        #expect(OvenLightUse(.bulk) == .bulk)
        #expect(OvenLightUse(.proof) == .proof && OvenLightUse(.moldProof) == .proof)
        #expect(OvenLightUse(.mix) == nil && OvenLightUse(.cool) == nil && OvenLightUse(.control(.bulk)) == nil)
    }

    // MARK: - Antes de empezar

    @Test("una espera quitada en la petición no va al horno; las demás sí pueden")
    func refusedInRequest() throws {
        let start = try at("2026-10-02", 11, 30)
        let plan = try #require(PlanBuilder.build(try request(refused: [.bulk]), options: ovenOptions(), start: start, resume: nil))
        #expect(try step(plan, "bulk").place == .ambient)
        #expect(try step(plan, "proof").place == .ovenLight)
        guard case .plan(let chosen) = Planner.plan(try request(refused: [.bulk, .refresh, .proof])) else { return }
        #expect(!chosen.steps.contains { $0.place == .ovenLight })
    }

    @Test("una petición guardada sin esperas quitadas no quita ninguna; una horneada sin salidas del horno, tampoco")
    func decodesOldFiles() throws {
        let request = try request(refused: [.bulk])
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? [String: Any])
        json["ovenLightRefused"] = nil
        let old = try JSONDecoder().decode(PlanRequest.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.ovenLightRefused.isEmpty)
        #expect(try JSONDecoder().decode(PlanRequest.self, from: JSONEncoder().encode(request)).ovenLightRefused == [.bulk])

        let bake = try bakeUpToMix()
        var bakeJSON = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(bake)) as? [String: Any])
        bakeJSON["ovenLightOut"] = nil
        let oldBake = try JSONDecoder().decode(Bake.self, from: JSONSerialization.data(withJSONObject: bakeJSON))
        #expect(oldBake.ovenLightOut.isEmpty)
    }

    // MARK: - Con el pan en marcha

    @Test("«Sin horno» solo en una espera en el horno con la luz que no ha acabado")
    func availability() throws {
        let bake = try bakeUpToMix()
        let bulk = try step(bake.plan, "bulk")
        #expect(BakeEngine.canGoWithoutOvenLight(bake, stepID: "bulk", at: bulk.start))
        #expect(BakeEngine.canGoWithoutOvenLight(bake, stepID: "proof", at: bulk.start))
        #expect(!BakeEngine.canGoWithoutOvenLight(bake, stepID: "refresh-1", at: bulk.start))
        #expect(!BakeEngine.canGoWithoutOvenLight(bake, stepID: "shape", at: bulk.start))
        // Ya fuera, no se vuelve a ofrecer.
        let (out, _) = BakeEngine.withoutOvenLight(bake, stepID: "bulk", wholeBake: false, at: bulk.start.adding(minutes: 60))
        #expect(!BakeEngine.canGoWithoutOvenLight(out, stepID: "bulk", at: bulk.start.adding(minutes: 61)))
        // Con el formado hecho, el bloque ha acabado.
        let shape = try step(bake.plan, "shape")
        var shaped = bake
        for id: StepID in ["fold-1", "fold-2", "fold-3", "fold-4"] {
            shaped = BakeEngine.markDone(shaped, stepID: id, at: try step(shaped.plan, id).start).0
        }
        shaped = BakeEngine.answer(shaped, stepID: "control-bulk", .ready, at: try step(shaped.plan, "control-bulk").start).0
        shaped = BakeEngine.markDone(shaped, stepID: "shape", at: shape.start.adding(minutes: shape.minutes)).0
        #expect(!BakeEngine.canGoWithoutOvenLight(shaped, stepID: "bulk", at: shape.start.adding(minutes: 40)))
    }

    @Test("«Este paso» antes de que empiece: esa espera va a la encimera; las demás pueden seguir yendo al horno")
    func thisStepBeforeItStarts() throws {
        let bake = try bakeUpToMix()
        let mix = try step(bake.plan, "mix")
        let (after, changes) = BakeEngine.withoutOvenLight(bake, stepID: "bulk", wholeBake: false, at: mix.start.adding(minutes: 15))
        #expect(after.request.ovenLightRefused == [.bulk])
        #expect(after.ovenLightOut.isEmpty)
        #expect(try step(after.plan, "bulk").place == .ambient)
        #expect(!after.request.ovenLightRefused.contains(.proof))
        // En una casa a 19 °C, el bloque fuera del horno tarda más.
        #expect(try step(after.plan, "control-bulk").start > (try step(bake.plan, "control-bulk").start))
        #expect(!changes.isEmpty)
    }

    @Test("«Este paso» con la masa dentro: sale ahora, lo que falta va enfriándose y no vuelve a empezar")
    func thisStepWhileInside() throws {
        let bake = try bakeUpToMix()
        let bulk = try step(bake.plan, "bulk")
        let now = bulk.start.adding(minutes: 60)
        let (after, changes) = BakeEngine.withoutOvenLight(bake, stepID: "bulk", wholeBake: false, at: now)
        #expect(after.ovenLightOut == ["bulk": now])
        // El bloque sigue siendo el mismo (empezó en el horno), pero acaba más tarde que si siguiera dentro.
        let newBulk = try step(after.plan, "bulk")
        #expect(newBulk.start == bulk.start && newBulk.place == .ovenLight)
        let oldControl = try step(bake.plan, "control-bulk").start
        let newControl = try step(after.plan, "control-bulk").start
        #expect(newControl > oldControl)
        // Lo que falta no vuelve a empezar de cero: acaba antes que un bloque entero a temperatura ambiente desde ahora.
        let ambient = try #require(PlanBuilder.build(
            try request(refused: [.bulk]), options: ovenOptions(), start: try at("2026-10-02", 11, 30), resume: nil))
        let wholeAmbient = try step(ambient, "bulk")
        #expect(newControl < now.adding(minutes: try #require(wholeAmbient.idealMinutes)))
        // La fermentación final puede seguir yendo al horno; lo previsto para el bloque pasa a ser lo nuevo.
        #expect(!after.request.ovenLightRefused.contains(.proof))
        #expect(try #require(newBulk.idealMinutes) > (try #require(bulk.idealMinutes)))
        #expect(!changes.isEmpty)
    }

    @Test("«Sin horno» en una fermentación que encendió el usuario: deja de estar encendida")
    func withoutOvenLightUnforces() throws {
        var bake = try bakeUpToMix()
        bake.request.ovenLightForced = [.bulk, .proof]
        let mix = try step(bake.plan, "mix")
        let (one, _) = BakeEngine.withoutOvenLight(bake, stepID: "bulk", wholeBake: false, at: mix.start.adding(minutes: 15))
        #expect(one.request.ovenLightForced == [.proof])
        #expect(try step(one.plan, "bulk").place == .ambient)
        let (all, _) = BakeEngine.withoutOvenLight(bake, stepID: "bulk", wholeBake: true, at: mix.start.adding(minutes: 15))
        #expect(all.request.ovenLightForced.isEmpty)
    }

    @Test("«Todo el pan»: lo que queda tampoco va al horno")
    func wholeBake() throws {
        let bake = try bakeUpToMix()
        let bulk = try step(bake.plan, "bulk")
        let (after, _) = BakeEngine.withoutOvenLight(bake, stepID: "bulk", wholeBake: true, at: bulk.start.adding(minutes: 60))
        #expect(after.request.ovenLightRefused == [.refresh, .bulk, .proof])
        #expect(try step(after.plan, "proof").place != .ovenLight)
        #expect(!after.plan.steps.contains { $0.action == .preheat })
        // Y sigue así en los replanes siguientes (la masa sigue fuera del horno).
        let fold = try step(after.plan, "fold-2")
        let (later, _) = BakeEngine.markDone(after, stepID: "fold-2", at: fold.start.adding(minutes: 45))
        #expect(later.ovenLightOut == after.ovenLightOut)
        #expect(try step(later.plan, "proof").place != .ovenLight)
        let ended = try step(later.plan, "control-bulk").start
        print("DBG bulk start \(try step(after.plan, "bulk").start.localTime) ideal after=\(String(describing: try step(after.plan, "bulk").idealMinutes)) later=\(String(describing: try step(later.plan, "bulk").idealMinutes)) ctl after=\(try step(after.plan, "control-bulk").start.localTime) later=\(ended.localTime) fold2 \(fold.start.localTime) orig ctl \(try step(bake.plan, "control-bulk").start.localTime) orig ideal \(String(describing: try step(bake.plan, "bulk").idealMinutes))")
        #expect(ended >= (try step(after.plan, "control-bulk").start))
    }

    @Test("en un paso que no va al horno, o ya acabado, no hace nada")
    func ignoredWhenNotApplicable() throws {
        let bake = try bakeUpToMix()
        let now = try step(bake.plan, "bulk").start
        let (same, changes) = BakeEngine.withoutOvenLight(bake, stepID: "refresh-1", wholeBake: true, at: now)
        #expect(same == bake && changes.isEmpty)
    }
}
