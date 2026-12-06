@testable import Domain
import Presentation
import RecipeCatalog
import Testing

@Suite("Texto para Claude")
struct ClaudeTextTests {
    private func startedBake(factor: Double = 1) throws -> Bake {
        var req = try request()
        req = PlanRequest(
            recipe: req.recipe, ferment: req.ferment, pieces: req.pieces, pieceWeight: req.pieceWeight, vessel: req.vessel, anchor: req.anchor,
            earliestStart: req.earliestStart, home: req.home, gaps: req.gaps, extraBlocked: req.extraBlocked,
            equipment: req.equipment,
            starters: [StarterState(id: "trigo", kind: .wheatStarter, grams: 50, hydration: 1, lastRefreshed: "2026-10-01", factor: factor)],
            yeastFactor: 1, utcOffsets: req.utcOffsets)
        // Lo que se prueba es el texto: vale el plan o, si no llega, el más cercano.
        switch Planner.plan(req) {
        case .plan(let plan), .noFit(.some(let plan), _): return Bake(id: "b", request: req, plan: plan)
        case .noFit(nil, _): throw Failure()
        }
    }

    /// Una horneada con dos pasos hechos (el refresco 1 y el control, con un «todavía no»).
    private func progressed() throws -> (Bake, now: Instant) {
        var bake = try startedBake(factor: 1.25)
        let first = try #require(bake.plan.steps.first { $0.action == .refresh(1) })
        (bake, _) = BakeEngine.markDone(bake, stepID: first.id, at: first.start)
        let control = try #require(bake.plan.steps.first { $0.action == .control(first.id) })
        let answeredAt = control.start.adding(minutes: 5)
        (bake, _) = BakeEngine.answer(bake, stepID: control.id, .notYet, at: answeredAt)
        return (bake, answeredAt.adding(minutes: 1))
    }

    @Test("sin poder usar el horno con la luz, lo dice en la casa")
    func noOvenLightInText() throws {
        let base = try startedBake()
        let req = base.request
        let off = PlanRequest(
            recipe: req.recipe, ferment: req.ferment, pieces: req.pieces, pieceWeight: req.pieceWeight, vessel: req.vessel, anchor: req.anchor,
            earliestStart: req.earliestStart, home: req.home, gaps: req.gaps, extraBlocked: req.extraBlocked, equipment: req.equipment,
            starters: req.starters, yeastFactor: req.yeastFactor, utcOffsets: req.utcOffsets, ovenLightAllowed: false)
        let text = ClaudeText.plan(Bake(id: "b", request: off, plan: base.plan), now: req.earliestStart)
        #expect(text.contains("Casa 24 °C de día, 20 °C de noche; sin usar el horno con la luz."), "\(text)")
        #expect(ClaudeText.plan(base, now: req.earliestStart).contains("27 °C en el horno con la luz."))
    }

    @Test("una espera que salió del horno con luz dice hasta cuándo estuvo")
    func outOfOvenLight() throws {
        var bake = try startedBake()
        let index = try #require(bake.plan.steps.firstIndex { $0.id == "bulk" })
        bake.plan.steps[index].place = .ovenLight
        let out = bake.plan.steps[index].start.adding(minutes: 60)
        bake.ovenLightOut = ["bulk": out]
        let text = ClaudeText.plan(bake, now: bake.plan.steps[0].start)
        #expect(text.contains("Horno con luz hasta las \(TimeText.hourMinute(out))"), "\(text)")
    }

    @Test("la cabecera dice el recipiente elegido, y el horno sus fases")
    func vesselInText() throws {
        let base = try startedBake()
        let req = base.request
        let loose = PlanRequest(
            recipe: req.recipe, ferment: req.ferment, pieces: req.pieces, pieceWeight: req.pieceWeight, vessel: .loose, anchor: req.anchor,
            earliestStart: req.earliestStart, home: req.home, gaps: req.gaps, extraBlocked: req.extraBlocked, equipment: req.equipment,
            starters: req.starters, yeastFactor: req.yeastFactor, utcOffsets: req.utcOffsets)
        guard case .plan(let plan) = Planner.plan(loose) else { throw Failure() }
        let text = ClaudeText.plan(Bake(id: "b", request: loose, plan: plan), now: req.earliestStart)
        #expect(text.hasPrefix("Pan de trigo con masa madre de trigo · 2 × 960 g · suelto\n"))
        #expect(text.contains("10 min a 250 °C con vapor"), "\(text)")
        #expect(!text.contains("olla"))
    }

    @Test("el texto para Claude lleva fórmula, hechos con su hora, el paso actual, pendientes y controles")
    func fullText() throws {
        let (bake, now) = try progressed()
        let text = ClaudeText.plan(bake, now: now)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        #expect(lines[0] == "Pan de trigo con masa madre de trigo · 2 × 960 g · olla")
        #expect(text.contains("Objetivo: listo sáb 3 oct 14:00."))
        #expect(text.contains("Casa 24 °C de día, 20 °C de noche"))
        #expect(text.contains("Fórmula: harina 1.150 g (100 %), agua 747 g (65 %), sal 23 g (2 %)."))
        #expect(text.contains("Masa madre de trigo: 50 g, último refresco el 1 oct."))
        #expect(text.contains("La app la considera un 25 % más lenta que la referencia."))

        let first = try #require(bake.plan.steps.first { $0.action == .refresh(1) })
        let doneHour = "vie " + TimeText.hourMinute(first.start)
        let done = try #require(lines.firstIndex(of: "Hecho:"))
        #expect(lines[done + 1].hasPrefix("- \(doneHour) Refrescar la masa madre"))

        let now1 = try #require(lines.firstIndex { $0.hasPrefix("Ahora (") })
        #expect(lines[now1].hasPrefix("Ahora (vie "))
        #expect(lines[now1 + 1].hasPrefix("- "))

        let pending = try #require(lines.firstIndex(of: "Pendiente:"))
        #expect(pending > now1)
        #expect(lines[pending + 1].hasPrefix("- "))
        #expect(lines.last { $0.hasPrefix("- ") }?.contains("Enfriar") == true)

        let controls = try #require(lines.firstIndex(of: "Controles:"))
        #expect(lines[controls + 1].hasSuffix(" · ¿Está lista la masa madre? · Todavía no"))
    }

    @Test("sin controles respondidos ni pasos hechos no salen esas secciones")
    func emptySections() throws {
        let bake = try startedBake()
        let text = ClaudeText.plan(bake, now: bake.plan.steps[0].start)
        #expect(!text.contains("Hecho:"))
        #expect(!text.contains("Controles:"))
        #expect(text.contains("Ahora ("))
        #expect(!text.contains("más lenta"))
        #expect(!text.contains("más rápida"))
    }

    @Test("el factor de la masa madre: más lenta, más rápida, o nada cerca de 1")
    func starterFactor() throws {
        func text(_ factor: Double) throws -> String {
            let bake = try startedBake(factor: factor)
            return ClaudeText.plan(bake, now: bake.plan.steps[0].start)
        }
        #expect(try text(0.8).contains("La app la considera un 20 % más rápida que la referencia."))
        #expect(try text(1.25).contains("un 25 % más lenta"))
        #expect(try !text(1.04).contains("referencia"))
        #expect(try !text(0.96).contains("referencia"))
    }

    @Test("una espera en marcha sale como «En curso», con su hora de fin, y no como el paso actual")
    func runningWait() throws {
        var bake = try startedBake()
        let wait = try #require(bake.plan.steps.first { $0.kind == .wait })
        for step in bake.plan.steps where step.kind == .hands || step.kind == .control {
            if step.start <= wait.start { bake.done[step.id] = step.start }
        }
        let now = wait.start.adding(minutes: 1)
        let text = ClaudeText.plan(bake, now: now)
        let end = TimeText.hourMinute(wait.start.adding(minutes: wait.minutes))
        #expect(text.contains("En curso: \(StepText.title(wait, in: bake.plan)), hasta las \(end)"))
        let lines = text.split(separator: "\n").map(String.init)
        let current = try #require(lines.firstIndex { $0.hasPrefix("Ahora (") })
        #expect(!lines[current + 1].contains(StepText.title(wait, in: bake.plan) + ":"))
    }

    @Test("con todo hecho, ahora dice que no queda nada")
    func allDone() throws {
        var bake = try startedBake()
        for step in bake.plan.steps { bake.done[step.id] = step.start }
        let text = ClaudeText.plan(bake, now: bake.plan.ready)
        #expect(text.contains("Ahora: no queda nada por hacer."))
        #expect(!text.contains("Pendiente:"))
    }

    private struct Failure: Error {}
}
