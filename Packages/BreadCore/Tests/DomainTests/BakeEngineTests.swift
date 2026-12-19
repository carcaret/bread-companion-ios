@testable import Domain
import Foundation
import Testing

@Suite("Horneada en curso y ajuste automático")
struct BakeEngineTests {
    // El 2026-10-02 es viernes. Todo en hora de verano (+2 h).
    private let offset = 7200
    private let sleep = Gap(weekdays: everyDay, start: TimeOfDay(hour: 23, minute: 30), end: TimeOfDay(hour: 7, minute: 30))

    private func at(_ date: LocalDate, _ hour: Int, _ minute: Int = 0) throws -> Instant {
        try instant(date, hour, minute, offset: offset)
    }

    /// Los datos del 3 de octubre (los de `PlannerTests`) con el pan para el sábado a las 16:00,
    /// empezando el viernes a las 11:30 como pronto, salvo que se diga otra cosa.
    private func october3(
        earliest: Instant? = nil, readyBy: Instant? = nil, home: Home = Home(day: 24, night: 20, ovenLight: 27), gaps: [Gap]? = nil
    ) throws -> PlanRequest {
        PlanRequest(
            recipe: try recipe("wheat"), ferment: .wheatStarter, pieces: 2, pieceWeight: 960, vessel: .pot,
            anchor: .readyBy(try readyBy ?? at("2026-10-03", 16)), earliestStart: try earliest ?? at("2026-10-02", 11, 30),
            home: home, gaps: gaps ?? [sleep], extraBlocked: [], equipment: Equipment(pots: 1, molds: []),
            starters: [StarterState(id: "trigo", kind: .wheatStarter, grams: 15, hydration: 1, lastRefreshed: "2026-09-23", factor: 1)],
            yeastFactor: 1, utcOffsets: UTCOffsets(fixed: 7200))
    }

    /// El fin de semana de `PlannerTests.yeastBoostAfterRefresh`: 50 g de masa madre refrescados el
    /// jueves (un solo refresco).
    private func weekend(readyBy: Instant) throws -> PlanRequest {
        PlanRequest(
            recipe: try recipe("wheat"), ferment: .wheatStarter, pieces: 2, pieceWeight: 960, vessel: .pot,
            anchor: .readyBy(readyBy), earliestStart: try at("2026-10-02", 11, 30),
            home: Home(day: 24, night: 20, ovenLight: 27), gaps: [sleep], extraBlocked: [], equipment: Equipment(pots: 1, molds: []),
            starters: [StarterState(id: "trigo", kind: .wheatStarter, grams: 50, hydration: 1, lastRefreshed: "2026-10-01", factor: 1)],
            yeastFactor: 1, utcOffsets: UTCOffsets(fixed: 7200))
    }

    /// Una horneada recién empezada con el plan que elige el planificador.
    private func plannedBake(_ request: PlanRequest) throws -> Bake {
        guard case .plan(let plan) = Planner.plan(request) else {
            Issue.record("se esperaba un plan")
            throw NoPlan()
        }
        return Bake(id: "horneada", request: request, plan: plan)
    }

    private struct NoPlan: Error {}

    private func step(_ plan: Plan, _ id: StepID) throws -> PlannedStep {
        try #require(plan.steps.first { $0.id == id })
    }

    private func grams(_ step: PlannedStep, _ kind: IngredientKind) -> Double {
        step.ingredients.first { $0.kind == kind }?.grams ?? 0
    }

    /// La hora de antes y la de ahora («HH:MM») del primer cambio de hora de ese paso, si lo hay.
    private func startChange(_ changes: [PlanChange], _ id: StepID) -> [String]? {
        for change in changes where change.stepID == id {
            if case .start(let old, let new) = change.field { return [clock(old), clock(new)] }
        }
        return nil
    }

    /// "HH:MM" en hora local.
    private func clock(_ instant: Instant) -> String {
        let time = instant.localTime
        return (time.hour < 10 ? "0" : "") + "\(time.hour):" + (time.minute < 10 ? "0" : "") + "\(time.minute)"
    }

    /// Cuántos pasos del principio del plan cuentan como hechos: hasta el último marcado.
    private func doneCount(_ bake: Bake) -> Int {
        (bake.plan.steps.lastIndex { bake.done[$0.id] != nil } ?? -1) + 1
    }

    /// La horneada del 3 de octubre con el refresco 1 marcado a su hora (al acabar de mezclarlo).
    private func october3WithFirstRefresh() throws -> Bake {
        let request = try october3()
        let bake = try plannedBake(request)
        let refresh = try step(bake.plan, "refresh-1")
        let (marked, changes) = BakeEngine.markDone(bake, stepID: "refresh-1", at: refresh.start.adding(minutes: 10))
        #expect(changes.isEmpty)
        return marked
    }

    /// Como el 3 de octubre, pero empezando el viernes a las 8:00 con las opciones que eligió el
    /// planificador para las 16:00 y el pan para el sábado a las 20:00: el refresco 1 va de 8:00 a
    /// 15:30, a media tarde y lejos del sueño, y hay margen de sobra.
    private func october3AfternoonWithFirstRefresh() throws -> Bake {
        let start = try at("2026-10-02", 8)
        let request = try october3(earliest: start, readyBy: try at("2026-10-03", 20))
        let options = PlanOptions(fermentRatio: 0.25, lastRefreshInoculum: 0.1, bulkPlace: .ambient, proofPlace: .ambient,
                                  yeastBoost: false, firstRefreshInoculum: 0.5)
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        let refresh = try step(plan, "refresh-1")
        let (marked, changes) = BakeEngine.markDone(Bake(id: "horneada", request: request, plan: plan), stepID: "refresh-1",
                                                    at: refresh.start.adding(minutes: 10))
        #expect(changes.isEmpty)
        #expect(try step(marked.plan, "control-refresh-1").start == (try at("2026-10-02", 15, 30)))
        return marked
    }

    // MARK: - Los del brief

    @Test("una horneada recién planificada no ha empezado; con el primer paso marcado, sí")
    func hasStarted() throws {
        let bake = try plannedBake(try october3())
        #expect(!bake.hasStarted)
        let first = try #require(bake.plan.steps.first)
        #expect(BakeEngine.markDone(bake, stepID: first.id, at: first.start).0.hasStarted)
    }

    @Test("lo último hecho en la horneada: el paso marcado o el control respondido más reciente; sin nada, nil")
    func lastActed() throws {
        #expect(try plannedBake(try october3()).lastActed == nil)
        let bake = try october3WithFirstRefresh()
        let refreshDone = try #require(bake.done["refresh-1"])
        #expect(bake.lastActed == refreshDone)
        let answeredAt = try at("2026-10-02", 22, 55)
        let (after, _) = BakeEngine.answer(bake, stepID: "control-refresh-1", .notYet, at: answeredAt)
        #expect(after.lastActed == answeredAt)
    }

    @Test("marcar un paso 5 min tarde no cambia nada; 40 min tarde mueve las horas siguientes 40 min")
    func markDoneLate() throws {
        let request = try october3()
        let bake = try plannedBake(request)
        let shapeIndex = try #require(bake.plan.steps.firstIndex { $0.id == "shape" })
        let shape = bake.plan.steps[shapeIndex]
        // El formado se marca al acabarlo: a su hora es al cabo de sus minutos con manos.
        let onTime = shape.start.adding(minutes: shape.attendedMinutes)

        let (slightly, none) = BakeEngine.markDone(bake, stepID: "shape", at: onTime.adding(minutes: 5))
        #expect(none.isEmpty)
        #expect(slightly.plan == bake.plan)
        #expect(slightly.done == ["shape": onTime.adding(minutes: 5)])

        let (late, changes) = BakeEngine.markDone(bake, stepID: "shape", at: onTime.adding(minutes: 40))
        #expect(late.done == ["shape": onTime.adding(minutes: 40)])
        // El formado empezó 40 min tarde; lo de antes no se mueve.
        #expect(try step(late.plan, "shape").start == shape.start.adding(minutes: 40))
        #expect(Array(late.plan.steps[..<shapeIndex]) == Array(bake.plan.steps[..<shapeIndex]))
        let following = bake.plan.steps[(shapeIndex + 1)...]
        for old in following {
            #expect(try step(late.plan, old.id).start == old.start.adding(minutes: 40), "\(old.id)")
        }
        #expect(changes == following.map { PlanChange(stepID: $0.id, field: .start(old: $0.start, new: $0.start.adding(minutes: 40))) })
        #expect(changes.first?.stepID == "proof")
        let proof = try step(bake.plan, "proof").start
        #expect(startChange(changes, "proof") == [clock(proof), clock(proof.adding(minutes: 40))])
    }

    @Test("'todavía no' en el refresco 1 a las 22:55: no se diluye; sin masa madre para un refresco 1:1 o 1:2, se espera a las 7:30")
    func notYetInFirstRefresh() throws {
        // Decisión del controlador tras la revisión final: al seguir ya, el refresco siguiente solo
        // admite inóculo 1 o 0,5 (no se diluye una masa madre que no ha arrancado, spec §7.3); si
        // así no hay plan, gana esperar. Aquí el refresco 1 de arranque 1:2:2 solo da 25 g y un
        // refresco 1:2 para el 10 % de masa madre ya pide 26 g: seguir ya no tiene plan. Esperar lo
        // que falta (factor 505 / 0,7 / 450 = 1,60) pone el control en el sueño, a las 7:30.
        let bake = try october3WithFirstRefresh()
        let refresh = try step(bake.plan, "refresh-1")
        let answeredAt = try at("2026-10-02", 22, 55)
        let (after, changes) = BakeEngine.answer(bake, stepID: "control-refresh-1", .notYet, at: answeredAt)

        #expect(after.controls.map(\.answer) == [.notYet])
        let next = try step(after.plan, "refresh-2")
        // Si se siguiera ya (antes de dormir), el refresco 2 no diluiría la masa madre.
        if next.start.secondsSinceEpoch < (try at("2026-10-02", 23, 30)).secondsSinceEpoch {
            #expect(try #require(after.plan.options.lastRefreshInoculum) >= 0.5)
        }
        #expect(after.done["control-refresh-1"] == nil)
        #expect(next.start == (try at("2026-10-03", 7, 30)))
        #expect(try step(after.plan, "control-refresh-1").start == next.start)
        #expect(isClose(try #require(after.factorOverride[.refresh(.wheatStarter)]), Double(answeredAt - refresh.start) / 0.7 / 450,
                        digits: 9))
        #expect(startChange(changes, "control-refresh-1") == [clock(try step(bake.plan, "control-refresh-1").start), "07:30"])
    }

    @Test("'todavía no' a las 23:00 tras un arranque 1:10:6: se sigue ya con un refresco 2 de inóculo 1 o 0,5, no diluido")
    func notYetGoesOnWithoutDiluting() throws {
        // El arranque 1:10:6 da 85 g: hay masa madre para un refresco 1:2 antes de dormir.
        let start = try at("2026-10-02", 11)
        let request = try october3(earliest: start)
        let options = PlanOptions(fermentRatio: 0.2, lastRefreshInoculum: 0.2, bulkPlace: .ambient, proofPlace: .ambient,
                                  yeastBoost: false, firstRefreshInoculum: 0.1)
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        let refresh = try step(plan, "refresh-1")
        let (bake, _) = BakeEngine.markDone(Bake(id: "horneada", request: request, plan: plan), stepID: "refresh-1",
                                            at: refresh.start.adding(minutes: 10))
        let control = try step(bake.plan, "control-refresh-1")
        // Antes de dormir (23:30): se puede seguir ya.
        #expect(control.start == (try at("2026-10-02", 23)))
        let (after, _) = BakeEngine.answer(bake, stepID: "control-refresh-1", .notYet, at: control.start)

        #expect(after.done["control-refresh-1"] == control.start)
        let next = try step(after.plan, "refresh-2")
        #expect(next.start == control.start)
        let inoculum = try #require(after.plan.options.lastRefreshInoculum)
        #expect([1.0, 0.5].contains(inoculum), "inóculo \(inoculum)")
        let source = try #require(next.ingredients.first { $0.kind == .refresh(1) }).grams
        let flour = try #require(next.ingredients.first { $0.kind == .flour }).grams
        #expect(source / flour >= 0.5 - 1e-9)
        #expect(isClose(try #require(after.factorOverride[.refresh(.wheatStarter)]), 1.3, digits: 9))
    }

    @Test("'todavía no' sin margen: el plan añade levadura de apoyo a la mezcla y lo dice en los cambios")
    func notYetWithoutMargin() throws {
        // El caso de `PlannerTests.yeastBoostAfterRefresh` (refresco a las 11:30 con el 15 % de masa
        // madre y último refresco 1:2), con el pan para las 11:20: aquí solo el refresco va lento y,
        // tras el «todavía no», sin ayuda el pan llega a las 11:35 como pronto; con levadura de
        // apoyo, a las 11:10.
        let start = try at("2026-10-02", 11, 30)
        let request = try weekend(readyBy: try at("2026-10-03", 11, 20))
        let options = PlanOptions(fermentRatio: 0.15, lastRefreshInoculum: 0.5, bulkPlace: .ambient, proofPlace: .ambient, yeastBoost: false)
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        let refresh = try step(plan, "refresh-1")
        var bake = Bake(id: "horneada", request: request, plan: plan)
        (bake, _) = BakeEngine.markDone(bake, stepID: "refresh-1", at: refresh.start.adding(minutes: 10))

        let control = try step(bake.plan, "control-refresh-1")
        let (after, changes) = BakeEngine.answer(bake, stepID: "control-refresh-1", .notYet, at: control.start)

        #expect(after.plan.options.yeastBoost)
        let flour = 1920 / 1.67
        let yeast = grams(try step(after.plan, "mix"), .freshYeast)
        #expect(isClose(yeast, 2.5 * flour / 1000))
        #expect(changes.contains(PlanChange(stepID: "mix", field: .grams(.freshYeast, old: 0, new: yeast))))
    }

    @Test("'se ha pasado' en el bloque: se apunta el control, el bloque aprende que iba más rápido y no queda agua que cambiar")
    func overdoneInBulk() throws {
        // Tras el bloque del trigo no queda ningún paso con agua: lo que se comprueba aquí es que el
        // control se apunta, que el bloque aprende que iba más rápido y que nada con agua cambia. El
        // agua más fría se comprueba con un refresco en el test siguiente.
        let request = try october3()
        let bake = try plannedBake(request)
        let bulk = try step(bake.plan, "bulk")
        let control = try step(bake.plan, "control-bulk")
        let (after, changes) = BakeEngine.answer(bake, stepID: "control-bulk", .overdone, at: control.start)

        #expect(after.done["control-bulk"] == control.start)
        let elapsed = control.start - bulk.start
        let predicted = try #require(bulk.idealMinutes)
        #expect(after.controls == [ControlRecord(stepID: "control-bulk", answer: .overdone, at: control.start,
                                                 process: .bulk(.wheatStarter), predictedMinutes: predicted, elapsedMinutes: elapsed)])
        let factor = try #require(after.factorOverride[.bulk(.wheatStarter)])
        #expect(isClose(factor, Double(elapsed) * 0.85 / Double(predicted), digits: 9))
        #expect(!changes.contains { if case .waterCelsius = $0.field { true } else { false } })
    }

    @Test("'se ha pasado' en el refresco 1: el agua del refresco 2 se calcula para 2 °C menos y se apunta el control")
    func overdoneInRefreshCoolsNextWater() throws {
        let bake = try october3WithFirstRefresh()
        let control = try step(bake.plan, "control-refresh-1")
        let (after, changes) = BakeEngine.answer(bake, stepID: "control-refresh-1", .overdone, at: control.start)

        #expect(after.done["control-refresh-1"] == control.start)
        #expect(after.controls.map(\.answer) == [.overdone])
        let before = try #require(try step(bake.plan, "refresh-2").waterCelsius)
        let now = try #require(try step(after.plan, "refresh-2").waterCelsius)
        #expect(now <= before - 2, "agua del refresco 2: \(before) → \(now) °C")
        #expect(try #require(try step(after.plan, "refresh-2").idealMinutes) > 60)
        #expect(changes.contains(PlanChange(stepID: "refresh-2", field: .waterCelsius(old: before, new: now))))
        // La mezcla, que no es el siguiente paso con agua, apunta a su temperatura de siempre.
        #expect(abs((try #require(try step(after.plan, "mix").waterCelsius)) - (try #require(try step(bake.plan, "mix").waterCelsius))) < 3)
    }

    /// La horneada del 3 de octubre con la casa fría (19 °C de día): la app lleva el bloque al horno
    /// con la luz. Con el refresco 1 marcado a su hora.
    private func coldOctober3WithFirstRefresh(forced: Set<OvenLightUse> = []) throws -> Bake {
        var request = try october3(readyBy: try at("2026-10-03", 20), home: Home(day: 19, night: 17, ovenLight: 27))
        request.ovenLightForced = forced
        let bake = try plannedBake(request)
        #expect(bake.plan.options.bulkPlace == .ovenLight)
        let refresh = try step(bake.plan, "refresh-1")
        return BakeEngine.markDone(bake, stepID: "refresh-1", at: refresh.start.adding(minutes: 10)).0
    }

    /// Hace a su hora todo lo que hay hasta `id` (sin él): marca los pasos con manos al acabar sus
    /// manos y contesta «Sí» a los controles.
    private func followed(_ bake: Bake, until id: StepID) throws -> Bake {
        var bake = bake
        for planned in bake.plan.steps {
            if planned.id == id { break }
            let step = try step(bake.plan, planned.id)
            guard bake.done[step.id] == nil else { continue }
            if step.kind == .hands {
                bake = BakeEngine.markDone(bake, stepID: step.id, at: step.start.adding(minutes: step.attendedMinutes)).0
            } else if step.kind == .control {
                bake = BakeEngine.answer(bake, stepID: step.id, .ready, at: step.start).0
            }
        }
        return bake
    }

    @Test("'se ha pasado' en un refresco con la casa fría: la primera fermentación sigue en el horno con luz")
    func overdoneRefreshKeepsDoughInOvenLight() throws {
        let bake = try coldOctober3WithFirstRefresh()
        let control = try step(bake.plan, "control-refresh-1")
        let (after, changes) = BakeEngine.answer(bake, stepID: "control-refresh-1", .overdone, at: control.start)

        #expect(!changes.isEmpty)
        #expect(after.overdone)
        #expect(after.plan.options.bulkPlace == .ovenLight)
        #expect(BakeEngine.ovenLightLimits(after) == [.refresh])
        // Lo que se replanifique después tampoco lo quita.
        let mix = try step(after.plan, "mix")
        let (marked, _) = BakeEngine.markDone(after, stepID: "mix", at: mix.start.adding(minutes: 60))
        #expect(marked.plan.options.bulkPlace == .ovenLight)
    }

    @Test("'se ha pasado' en el bloque con la casa fría: la fermentación final no va al horno con luz, salvo si la encendió el usuario")
    func overdoneBulkLimitsOnlyTheProof() throws {
        for forced in [Set<OvenLightUse>(), [.proof]] {
            let bake = try followed(try coldOctober3WithFirstRefresh(forced: forced), until: "control-bulk")
            let control = try step(bake.plan, "control-bulk")
            let (after, _) = BakeEngine.answer(bake, stepID: "control-bulk", .overdone, at: control.start)

            #expect(BakeEngine.ovenLightLimits(after) == [.proof])
            let proof = try step(after.plan, "proof")
            if forced.isEmpty {
                #expect(proof.place != .ovenLight)
            } else {
                #expect(proof.place == .ovenLight, "la encendida en «Tu plan» sigue en el horno")
            }
        }
    }

    /// La horneada del 3 de octubre con el refresco de arranque `first` (0,1: 5 g + 50 + 30, da 85 g;
    /// 0,5: 5 + 10 + 10, da 25 g), marcado a su hora.
    private func october3WithWakeUp(_ first: Double) throws -> Bake {
        let request = try october3()
        let start = try at("2026-10-02", 11, 30)
        let options = PlanOptions(fermentRatio: 0.25, lastRefreshInoculum: 0.1, bulkPlace: .ambient, proofPlace: .ambient,
                                  yeastBoost: false, firstRefreshInoculum: first)
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        let refresh = try step(plan, "refresh-1")
        return BakeEngine.markDone(Bake(id: "horneada", request: request, plan: plan), stepID: "refresh-1",
                                   at: refresh.start.adding(minutes: 10)).0
    }

    @Test("'se ha pasado' en el refresco de arranque: el siguiente refresco no se diluye (inóculo 0,5 o más)")
    func overdoneRefreshDoesNotDilute() throws {
        let bake = try october3WithWakeUp(0.1)
        let control = try step(bake.plan, "control-refresh-1")
        let (after, _) = BakeEngine.answer(bake, stepID: "control-refresh-1", .overdone, at: control.start)

        #expect(try #require(after.plan.options.lastRefreshInoculum) >= 0.5)
        let refresh = try step(after.plan, "refresh-2")
        #expect(grams(refresh, .refresh(1)) / grams(refresh, .flour) >= 0.5 - 1e-9)
    }

    @Test("'se ha pasado' en un arranque 1:2:2 (25 g): no da para 1:2 y va lo menos diluido que llega, 1:5")
    func overdoneRefreshDilutesAsLittleAsPossible() throws {
        let bake = try october3WithWakeUp(0.5)
        let control = try step(bake.plan, "control-refresh-1")
        let (after, changes) = BakeEngine.answer(bake, stepID: "control-refresh-1", .overdone, at: control.start)

        #expect(!changes.isEmpty)
        #expect(after.plan.options.lastRefreshInoculum == 0.2)
    }

    @Test("'sí' a la hora prevista: ningún cambio")
    func readyOnTime() throws {
        let bake = try october3WithFirstRefresh()
        let refresh = try step(bake.plan, "refresh-1")
        let control = try step(bake.plan, "control-refresh-1")
        let (after, changes) = BakeEngine.answer(bake, stepID: "control-refresh-1", .ready, at: control.start)

        #expect(changes.isEmpty)
        #expect(after.plan == bake.plan)
        #expect(after.done["control-refresh-1"] == control.start)
        let predicted = try #require(refresh.idealMinutes)
        #expect(after.controls == [ControlRecord(stepID: "control-refresh-1", answer: .ready, at: control.start,
                                                 process: .refresh(.wheatStarter), predictedMinutes: predicted,
                                                 elapsedMinutes: control.start - refresh.start)])
        #expect(after.factorOverride.isEmpty)
    }

    @Test("los pasos hechos nunca cambian")
    func doneStepsNeverChange() throws {
        // A media tarde el «todavía no» espera: el control sigue abierto y el «sí» de después lo cierra.
        var bake = try october3AfternoonWithFirstRefresh()

        /// Aplica una operación y comprueba que lo hecho antes sigue igual y que los cambios solo
        /// hablan de pasos no hechos.
        func apply(_ operation: (Bake) -> (Bake, [PlanChange])) {
            let kept = doneCount(bake)
            let (after, changes) = operation(bake)
            #expect(Array(after.plan.steps.prefix(kept)) == Array(bake.plan.steps.prefix(kept)))
            let doneIDs = Set(after.plan.steps.prefix(doneCount(after)).map(\.id))
            #expect(changes.allSatisfy { !doneIDs.contains($0.stepID) }, "\(changes)")
            bake = after
        }
        func mark(_ id: StepID, late minutes: Int) throws {
            let step = try step(bake.plan, id)
            let marked = step.start.adding(minutes: step.attendedMinutes + minutes)
            apply { BakeEngine.markDone($0, stepID: id, at: marked) }
        }
        func answer(_ id: StepID, _ answer: ControlAnswer, late minutes: Int) throws {
            let marked = try step(bake.plan, id).start.adding(minutes: minutes)
            apply { BakeEngine.answer($0, stepID: id, answer, at: marked) }
        }

        try answer("control-refresh-1", .notYet, late: 30)
        #expect(bake.done["control-refresh-1"] == nil)
        try answer("control-refresh-1", .ready, late: 0)
        #expect(bake.done["control-refresh-1"] != nil)
        try mark("refresh-2", late: 40)
        try answer("control-refresh-2", .overdone, late: 0)
        try mark("mix", late: 40)
        try mark("fold-2", late: 20)
        try answer("control-bulk", .ready, late: 60)
        try mark("shape", late: 15)
        try mark("bake-1", late: 30)
        #expect(bake.done.count == 9)
    }

    // MARK: - Decisiones del controlador

    @Test("'todavía no' a media tarde, lejos del sueño: espera lo que falta, con factor × (transcurrido / 0,7) / previsto y el control al final")
    func notYetInTheAfternoonWaits() throws {
        // Esperar deja el control a las 18:11 y el pan a las 16:51; seguir ya también llega, pero
        // puntúa peor.
        let bake = try october3AfternoonWithFirstRefresh()
        let refresh = try step(bake.plan, "refresh-1")
        let answeredAt = try at("2026-10-02", 16)
        let (after, changes) = BakeEngine.answer(bake, stepID: "control-refresh-1", .notYet, at: answeredAt)

        #expect(after.done["control-refresh-1"] == nil)
        #expect(after.controls == [ControlRecord(stepID: "control-refresh-1", answer: .notYet, at: answeredAt,
                                                 process: .refresh(.wheatStarter), predictedMinutes: 450, elapsedMinutes: 480)])
        let factor = try #require(after.factorOverride[.refresh(.wheatStarter)])
        #expect(isClose(factor, Double(answeredAt - refresh.start) / 0.7 / 450, digits: 9))
        let control = try step(after.plan, "control-refresh-1")
        #expect(control.start > answeredAt)
        #expect(control.start < (try at("2026-10-02", 23, 30)))
        #expect(try step(after.plan, "refresh-2").start == control.start)
        #expect(after.plan.ready <= (try at("2026-10-03", 20)))
        #expect(startChange(changes, "control-refresh-1") == ["15:30", clock(control.start)])
    }

    @Test("dos 'todavía no' seguidos: el factor sale del que se usó para prever el paso, sin acumularse")
    func notYetTwiceDoesNotCompound() throws {
        // Un solo refresco: no hay siguiente con el que seguir ya y los dos «todavía no» esperan.
        let start = try at("2026-10-02", 11, 30)
        let request = try weekend(readyBy: try at("2026-10-03", 20))
        let options = PlanOptions(fermentRatio: 0.15, lastRefreshInoculum: 0.5, bulkPlace: .ambient, proofPlace: .ambient, yeastBoost: false)
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        let refresh = try step(plan, "refresh-1")
        let predicted = try #require(refresh.idealMinutes)
        let (bake, _) = BakeEngine.markDone(Bake(id: "horneada", request: request, plan: plan), stepID: "refresh-1",
                                            at: refresh.start.adding(minutes: 10))
        let firstAt = refresh.start.adding(minutes: predicted)
        let (first, _) = BakeEngine.answer(bake, stepID: "control-refresh-1", .notYet, at: firstAt)
        let second = firstAt.adding(minutes: 60)
        let (after, _) = BakeEngine.answer(first, stepID: "control-refresh-1", .notYet, at: second)

        #expect(after.done["control-refresh-1"] == nil)
        let factor = try #require(after.factorOverride[.refresh(.wheatStarter)])
        #expect(isClose(factor, Double(second - refresh.start) / 0.7 / Double(predicted), digits: 9))
        #expect(after.controls.map(\.answer) == [.notYet, .notYet])
    }

    @Test("'todavía no' sin ningún plan posible: el plan no cambia, sin cambios, y el control se apunta")
    func notYetWithoutAnyPlan() throws {
        // Un solo refresco (no hay siguiente con el que seguir ya). 200 h después iría unas 50 veces
        // más lento de lo previsto: lo que le falta (el 30 %) pasa de 48 h.
        let start = try at("2026-10-02", 11, 30)
        let request = try weekend(readyBy: try at("2026-10-03", 13, 30))
        let options = PlanOptions(fermentRatio: 0.15, lastRefreshInoculum: 0.5, bulkPlace: .ambient, proofPlace: .ambient, yeastBoost: false)
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        let refresh = try step(plan, "refresh-1")
        let (bake, _) = BakeEngine.markDone(Bake(id: "horneada", request: request, plan: plan), stepID: "refresh-1",
                                            at: refresh.start.adding(minutes: 10))
        let (after, changes) = BakeEngine.answer(bake, stepID: "control-refresh-1", .notYet, at: refresh.start.adding(minutes: 200 * 60))

        #expect(changes.isEmpty)
        #expect(after.plan == bake.plan)
        #expect(after.controls.map(\.answer) == [.notYet])
        #expect(after.done["control-refresh-1"] == nil)
        #expect(after.factorOverride.isEmpty)
    }

    @Test("'sí' más de un 15 % fuera de lo previsto: se replanifica con lo observado; dentro, solo se apunta")
    func readyOutsideTolerance() throws {
        let bake = try october3WithFirstRefresh()
        let refresh = try step(bake.plan, "refresh-1")
        let predicted = try #require(refresh.idealMinutes)

        let within = refresh.start.adding(minutes: predicted * 110 / 100)
        let (calm, none) = BakeEngine.answer(bake, stepID: "control-refresh-1", .ready, at: within)
        #expect(none.isEmpty)
        #expect(calm.plan == bake.plan)
        #expect(calm.factorOverride.isEmpty)

        let outside = refresh.start.adding(minutes: predicted * 70 / 100)
        let (adjusted, changes) = BakeEngine.answer(bake, stepID: "control-refresh-1", .ready, at: outside)
        #expect(adjusted.done["control-refresh-1"] == outside)
        let factor = try #require(adjusted.factorOverride[.refresh(.wheatStarter)])
        #expect(isClose(factor, Double(outside - refresh.start) / Double(predicted), digits: 9))
        #expect(try step(adjusted.plan, "control-refresh-1").start == outside)
        #expect(try step(adjusted.plan, "refresh-2").start == outside)
        // El control está hecho: el refresco 2 es una espera nueva y entera.
        #expect(try #require(try step(adjusted.plan, "refresh-2").idealMinutes) > 60)
        #expect(changes.contains(PlanChange(stepID: "refresh-2", field: .start(old: try step(bake.plan, "refresh-2").start, new: outside))))
    }

    @Test("'sí' una hora antes del control que dejó un 'todavía no': formar pasa a ser el paso de ahora")
    func readyEarlyAfterNotYet() throws {
        let bake = try followed(try plannedBake(try october3()), until: "control-bulk")
        let control = try step(bake.plan, "control-bulk")
        let (waiting, _) = BakeEngine.answer(bake, stepID: "control-bulk", .notYet, at: control.start)
        let moved = try step(waiting.plan, "control-bulk").start
        let now = moved.adding(minutes: -60)
        #expect(now > control.start)

        let (after, changes) = BakeEngine.answer(waiting, stepID: "control-bulk", .ready, at: now)
        #expect(after.done["control-bulk"] == now)
        #expect(try step(after.plan, "shape").start == now)
        #expect(startChange(changes, "shape") == [clock(try step(waiting.plan, "shape").start), clock(now)])
    }

    @Test("'sí' 20 min antes de la hora, dentro del 15 %: lo que va detrás empieza ya, con la velocidad de antes")
    func readyEarlyWithinTolerance() throws {
        let bake = try followed(try plannedBake(try october3()), until: "control-bulk")
        let bulk = try step(bake.plan, "bulk")
        let control = try step(bake.plan, "control-bulk")
        let now = control.start.adding(minutes: -20)
        #expect(Double(20) / Double(try #require(bulk.idealMinutes)) < 0.15)

        let (after, changes) = BakeEngine.answer(bake, stepID: "control-bulk", .ready, at: now)
        #expect(try step(after.plan, "shape").start == now)
        #expect(!changes.isEmpty)
        #expect(after.factorOverride == bake.factorOverride)
    }

    @Test("formar a las 21:30 con el sueño a las 23:30: ninguna espera fuera de la nevera cruza la noche; la final va a la nevera y se hornea al despertar")
    func shapeLateGoesToFridge() throws {
        // Masa madre de un día (un solo refresco), casa a 21 °C, pan para el sábado a las 12:00. El
        // plan, con la fermentación final fuera, formaba a media tarde; se forma a las 21:30.
        let home = Home(day: 21, night: 19, ovenLight: 27)
        let request = PlanRequest(
            recipe: try recipe("wheat"), ferment: .wheatStarter, pieces: 2, pieceWeight: 700, vessel: .loose,
            anchor: .readyBy(try at("2026-10-03", 12)), earliestStart: try at("2026-10-02", 8), home: home, gaps: [sleep],
            extraBlocked: [], equipment: Equipment(pots: 1, molds: []),
            starters: [StarterState(id: "trigo", kind: .wheatStarter, grams: 50, hydration: 1, lastRefreshed: "2026-10-01", factor: 1)],
            yeastFactor: 1, utcOffsets: UTCOffsets(fixed: offset), ovenLightAllowed: false)
        let options = PlanOptions(fermentRatio: 0.2, lastRefreshInoculum: 0.5, bulkPlace: .ambient, proofPlace: .ambient,
                                  yeastBoost: false)
        let plan = try #require(PlanBuilder.build(request, options: options, start: try at("2026-10-02", 8), resume: nil))
        let bake = try followed(Bake(id: "horneada", request: request, plan: plan), until: "shape")
        let shapedAt = try at("2026-10-02", 21, 30)
        #expect(try step(bake.plan, "shape").start < shapedAt)

        let (after, _) = BakeEngine.markDone(bake, stepID: "shape", at: shapedAt)
        let night = Span(start: try at("2026-10-02", 23, 30), end: try at("2026-10-03", 7, 30))
        for wait in after.plan.steps where wait.process != nil && wait.place != .fridge && after.done[wait.id] == nil {
            #expect(!night.overlaps(Span(start: wait.start, end: wait.start.adding(minutes: wait.minutes))), "\(wait.id) cruza la noche")
        }
        #expect(try step(after.plan, "proof").place == .fridge)
        #expect(try step(after.plan, "bake-1").start >= night.end)
    }

    @Test("un control de horno solo se apunta, sin proceso")
    func ovenControlIsOnlyRecorded() throws {
        let start = try at("2026-10-02", 8)
        let request = PlanRequest(
            recipe: try recipe("rye"), ferment: .ryeStarter, pieces: 2, pieceWeight: 1000, vessel: .mold(cm: 20), anchor: .startAt(start), earliestStart: start,
            home: Home(day: 22, night: 19, ovenLight: 27), gaps: [], extraBlocked: [], equipment: Equipment(pots: 1, molds: [20, 20]),
            starters: [StarterState(id: "centeno", kind: .ryeStarter, grams: 100, hydration: 1, lastRefreshed: "2026-10-01", factor: 1)],
            yeastFactor: 1, utcOffsets: UTCOffsets(fixed: 7200))
        let options = PlanOptions(fermentRatio: 0.5, lastRefreshInoculum: 0.2, bulkPlace: .ambient, proofPlace: .ambient, yeastBoost: false)
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        let bake = Bake(id: "centeno", request: request, plan: plan)
        let oven = try step(plan, "oven-2")
        let late = oven.start.adding(minutes: oven.minutes + 30)

        let (open, none) = BakeEngine.answer(bake, stepID: "control-oven-2", .notYet, at: late)
        #expect(none.isEmpty)
        #expect(open.plan == plan)
        #expect(open.factorOverride.isEmpty)
        #expect(open.controls == [ControlRecord(stepID: "control-oven-2", answer: .notYet, at: late, process: nil,
                                                predictedMinutes: oven.minutes, elapsedMinutes: oven.minutes + 30)])

        let (closed, alsoNone) = BakeEngine.answer(open, stepID: "control-oven-2", .ready, at: late.adding(minutes: 10))
        #expect(alsoNone.isEmpty)
        #expect(closed.plan == plan)
        #expect(closed.done["control-oven-2"] == late.adding(minutes: 10))
    }

    @Test("un pliegue marcado 20 min tarde mueve los pliegues siguientes 20 min y el control del bloque como mucho eso")
    func lateFoldKeepsBulkRunning() throws {
        let request = try october3()
        let bake = try plannedBake(request)
        let fold = try step(bake.plan, "fold-2")
        let (late, _) = BakeEngine.markDone(bake, stepID: "fold-2", at: fold.start.adding(minutes: fold.attendedMinutes + 20))

        for id: StepID in ["fold-3", "fold-4"] {
            #expect(try step(late.plan, id).start == (try step(bake.plan, id).start).adding(minutes: 20), "\(id)")
        }
        // El bloque sigue en marcha: no vuelve a empezar al marcar el pliegue.
        let shift = try step(late.plan, "control-bulk").start - (try step(bake.plan, "control-bulk").start)
        #expect((0...20).contains(shift), "el control del bloque se mueve \(shift) min")
        let bulk = try step(late.plan, "bulk")
        #expect(bulk == (try step(bake.plan, "bulk")))
        #expect((0...20).contains(try step(late.plan, "control-bulk").start - bulk.start.adding(minutes: bulk.minutes)))
    }

    @Test("un refresco marcado 40 min tarde mueve su control unos 40 min: la espera no vuelve a empezar ni suma sus 10 min de manos")
    func lateRefreshKeepsItsWait() throws {
        // El refresco 2 del 3 de octubre sin huecos (con el sueño, el control se queda a las 7:30 y
        // el retraso no se vería): marcado 40 min tarde, su control se mueve unos 40 min.
        let request = try october3(gaps: [])
        let bake = try plannedBake(request)
        let refresh = try step(bake.plan, "refresh-2")
        let (late, _) = BakeEngine.markDone(bake, stepID: "refresh-2", at: refresh.start.adding(minutes: 50))
        #expect(try step(late.plan, "refresh-2").start == refresh.start.adding(minutes: 40))
        let shift = try step(late.plan, "control-refresh-2").start - (try step(bake.plan, "control-refresh-2").start)
        #expect((30...50).contains(shift), "el control del refresco 2 se mueve \(shift) min")
    }

    @Test("un refresco recién sacado de la nevera marcado 40 min tarde conserva lo que le queda del arranque en frío")
    func lateFirstRefreshKeepsColdStart() throws {
        // La casa a 24 °C de día y de noche y sin huecos, para que solo cuente el retraso: el
        // refresco 1 sale de la nevera tras 9 días (3 h sin avanzar al principio).
        let request = try october3(home: Home(day: 24, night: 24, ovenLight: 27), gaps: [])
        let bake = try plannedBake(request)
        let refresh = try step(bake.plan, "refresh-1")
        let (late, _) = BakeEngine.markDone(bake, stepID: "refresh-1", at: refresh.start.adding(minutes: 50))
        let shift = try step(late.plan, "control-refresh-1").start - (try step(bake.plan, "control-refresh-1").start)
        #expect((30...50).contains(shift), "el control del refresco 1 se mueve \(shift) min")
    }

    @Test("escalera de la levadura de apoyo: si el segundo intento no da ningún plan, se queda el más cercano del primero")
    func ladderKeepsFirstClosest() throws {
        let plan = Plan(options: PlanOptions(fermentRatio: 0.2, lastRefreshInoculum: 0.2, bulkPlace: .ambient, proofPlace: .ambient,
                                             yeastBoost: false), steps: [], doughCelsius: 25)
        let outcome = try #require(BakeEngine.ladder(boost: [false, true]) { allow in
            allow ? .noFit(closest: nil, conflicts: [.fermentationTooLong]) : .noFit(closest: plan, conflicts: [.lateBy(minutes: 40)])
        })
        #expect(outcome.plan == plan)
        #expect(!outcome.fits)
        #expect(outcome.lateMinutes == 40)

        // Con un plan que encaja no se sigue probando.
        var tries: [Bool] = []
        let fits = try #require(BakeEngine.ladder(boost: [false, true]) { allow in
            tries.append(allow)
            return .plan(plan)
        })
        #expect(fits.fits)
        #expect(tries == [false])
    }

    @Test("entre dos planes que no llegan, uno sin retraso conocido no gana a uno con retraso")
    func unknownLatenessDoesNotWin() throws {
        let request = try october3()
        let plan = Plan(options: PlanOptions(fermentRatio: 0.2, lastRefreshInoculum: 0.2, bulkPlace: .ambient, proofPlace: .ambient,
                                             yeastBoost: false), steps: [], doughCelsius: 25)
        let late = BakeEngine.Outcome(plan: plan, fits: false, lateMinutes: 90)
        let later = BakeEngine.Outcome(plan: plan, fits: false, lateMinutes: 120)
        let unknown = BakeEngine.Outcome(plan: plan, fits: false, lateMinutes: nil)
        #expect(!unknown.isBetter(than: late, request: request))
        #expect(late.isBetter(than: unknown, request: request))
        #expect(late.isBetter(than: later, request: request))
        #expect(!unknown.isBetter(than: unknown, request: request))
        #expect(BakeEngine.Outcome(plan: plan, fits: true, lateMinutes: nil).isBetter(than: late, request: request))
    }

    @Test("markDone con el id de un control no hace nada: los controles se responden")
    func markDoneRejectsControls() throws {
        let bake = try october3WithFirstRefresh()
        let control = try step(bake.plan, "control-refresh-1")
        let (after, changes) = BakeEngine.markDone(bake, stepID: "control-refresh-1", at: control.start.adding(minutes: 60))
        #expect(changes.isEmpty)
        #expect(after == bake)
    }

    @Test("markDone solo apunta pasos con manos: una espera (reposo, enfriado) o el horno no se marcan")
    func markDoneOnlyHands() throws {
        let bake = try plannedBake(try october3())
        for id: StepID in ["rest", "cool", "oven-1"] {
            let step = try step(bake.plan, id)
            let (after, changes) = BakeEngine.markDone(bake, stepID: id, at: step.start.adding(minutes: step.minutes + 60))
            #expect(changes.isEmpty, "\(id)")
            #expect(after == bake, "\(id)")
        }
    }

    @Test("marcar un paso ya hecho o que no está en el plan no cambia nada")
    func markDoneTwiceOrUnknown() throws {
        let bake = try october3WithFirstRefresh()
        let refresh = try step(bake.plan, "refresh-1")
        let (again, none) = BakeEngine.markDone(bake, stepID: "refresh-1", at: refresh.start.adding(minutes: 90))
        #expect(none.isEmpty)
        #expect(again == bake)
        let (unknown, alsoNone) = BakeEngine.markDone(bake, stepID: "fold-99", at: refresh.start)
        #expect(alsoNone.isEmpty)
        #expect(unknown == bake)
    }

    // MARK: - Lo observado cuando el control llega tarde por un hueco

    /// Las opciones del 3 de octubre con el refresco 1 a las 17:30: su pico (450 min) cae a la 1:00,
    /// en el sueño, y su control espera a las 7:30 (840 min). Refresco 1 marcado a su hora.
    private func refreshControlDelayedBySleep() throws -> Bake {
        let start = try at("2026-10-02", 17, 30)
        let request = try october3(earliest: start, readyBy: try at("2026-10-04", 12))
        let options = PlanOptions(fermentRatio: 0.25, lastRefreshInoculum: 0.1, bulkPlace: .ambient, proofPlace: .ambient,
                                  yeastBoost: false, firstRefreshInoculum: 0.5)
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        let refresh = try step(plan, "refresh-1")
        #expect(refresh.minutes > (try #require(refresh.idealMinutes)) * 3 / 2, "el refresco 1 no se alarga")
        let (marked, _) = BakeEngine.markDone(Bake(id: "horneada", request: request, plan: plan), stepID: "refresh-1",
                                              at: refresh.start.adding(minutes: 10))
        return marked
    }

    @Test("'sí' a la hora de un control retrasado por el sueño: ni cambia el plan ni aprende que fuera más lenta")
    func readyAfterSleepChangesNothing() throws {
        let bake = try refreshControlDelayedBySleep()
        let control = try step(bake.plan, "control-refresh-1")
        let (after, changes) = BakeEngine.answer(bake, stepID: "control-refresh-1", .ready, at: control.start)

        #expect(changes.isEmpty, "\(changes)")
        #expect(after.plan == bake.plan)
        #expect(after.factorOverride.isEmpty)
        #expect(SpeedLearning.learn(from: after).starters[0].factor == 1)
    }

    @Test("'se ha pasado' en un bloque alargado por la noche: aprende que iba más rápida, no más lenta")
    func overdoneInStretchedBulkIsFaster() throws {
        // Levadura al 1 % el viernes a las 20:00: el bloque acaba hacia las 23:20 y su control
        // espera a las 7:30.
        let start = try at("2026-10-02", 20)
        let request = PlanRequest(
            recipe: try recipe("wheat"), ferment: .freshYeast, pieces: 2, pieceWeight: 960, vessel: .pot, anchor: .startAt(start),
            earliestStart: start, home: Home(day: 22, night: 19, ovenLight: 27), gaps: [sleep], extraBlocked: [],
            equipment: Equipment(pots: 1, molds: []), starters: [], yeastFactor: 1, utcOffsets: UTCOffsets(fixed: offset))
        let options = PlanOptions(fermentRatio: 0.01, lastRefreshInoculum: nil, bulkPlace: .ambient, proofPlace: .ambient,
                                  yeastBoost: false)
        let plan = try #require(PlanBuilder.build(request, options: options, start: start, resume: nil))
        let bulk = try step(plan, "bulk")
        #expect(bulk.minutes > (try #require(bulk.idealMinutes)) * 2, "el bloque no se alarga")
        let control = try step(plan, "control-bulk")
        let (after, _) = BakeEngine.answer(Bake(id: "horneada", request: request, plan: plan), stepID: "control-bulk", .overdone,
                                           at: control.start)

        let factor = try #require(after.factorOverride[.bulk(.freshYeast)])
        #expect(isClose(factor, 0.85, digits: 9))
        #expect(SpeedLearning.learn(from: after).yeastFactor < 1)
    }

    @Test("'todavía no' en el bloque y un pliegue marcado después: el control sigue donde lo dejó el 'todavía no'")
    func foldMarkedAfterNotYetKeepsSlowerBulk() throws {
        // El pliegue 4 sin marcar cuenta como hecho tras el «todavía no»; si se marca después, lo
        // que falta del bloque se cuenta con lo estimado por el «todavía no», no con lo previsto.
        let request = try october3()
        let bake = try plannedBake(request)
        let control = try step(bake.plan, "control-bulk")
        let (waiting, _) = BakeEngine.answer(bake, stepID: "control-bulk", .notYet, at: control.start)
        let moved = try step(waiting.plan, "control-bulk").start
        #expect(moved > control.start)

        let (after, _) = BakeEngine.markDone(waiting, stepID: "fold-4", at: control.start.adding(minutes: 15))
        let shift = try step(after.plan, "control-bulk").start - moved
        #expect(abs(shift) <= 15, "el control del bloque se mueve \(shift) min")
    }

    @Test("una horneada se guarda y se lee en JSON sin perder nada, con su petición")
    func bakeCodableRoundTrip() throws {
        let bake = try october3WithFirstRefresh()
        let (after, _) = BakeEngine.answer(bake, stepID: "control-refresh-1", .notYet, at: try at("2026-10-02", 22, 55))
        var noted = after
        noted.note = "La masa madre iba lenta"
        #expect(!noted.factorOverride.isEmpty)
        // Con un cambio de hora en la petición, para que la regla de offsets viaje entera.
        noted.request = PlanRequest(
            recipe: after.request.recipe, ferment: after.request.ferment, pieces: after.request.pieces,
            pieceWeight: after.request.pieceWeight, vessel: after.request.vessel, anchor: after.request.anchor, earliestStart: after.request.earliestStart,
            home: after.request.home, gaps: after.request.gaps, extraBlocked: [Span(start: try at("2026-10-02", 13), end: try at("2026-10-02", 14))],
            equipment: after.request.equipment, starters: after.request.starters, yeastFactor: after.request.yeastFactor,
            utcOffsets: UTCOffsets([(from: "2026-03-29", seconds: 7200), (from: "2026-10-25", seconds: 3600)]))
        let data = try JSONEncoder().encode(noted)
        let decoded = try JSONDecoder().decode(Bake.self, from: data)
        #expect(decoded == noted)
        #expect(decoded.request.utcOffsets.seconds(on: "2026-10-25") == 3600)
    }

    @Test("la horneada guarda la hora de listo con que empezó y no cambia al replanificar")
    func firstReadyStaysFixed() throws {
        // Por la tarde, lejos del sueño: «Todavía no» retrasa el pan.
        let bake = try october3AfternoonWithFirstRefresh()
        #expect(bake.firstReady == bake.plan.ready)
        let first = bake.plan.ready
        let control = try step(bake.plan, "control-refresh-1")
        let (after, _) = BakeEngine.answer(bake, stepID: "control-refresh-1", .notYet, at: control.start)
        #expect(after.plan.ready != first)
        #expect(after.firstReady == first)
    }

    @Test("una horneada guardada sin hora de listo inicial usa la del plan al leerla")
    func firstReadyMissingInJSON() throws {
        let bake = try october3WithFirstRefresh()
        let data = try JSONEncoder().encode(bake)
        var object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["firstReady"] != nil)
        object["firstReady"] = nil
        let old = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(Bake.self, from: old)
        #expect(decoded.firstReady == bake.plan.ready)
    }
}
