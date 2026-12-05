@testable import Domain
import Presentation
import Testing

@Suite("La barra de tiempo del plan")
struct PlanBarTests {
    /// De vie 8:00 a sáb 16:00: 32 h, 1920 min.
    private func at(_ minutesFromFriday8: Int) -> Double { Double(minutesFromFriday8) / 1920 }

    /// Un refresco el vie a las 11:45 (10 min con manos y la espera), la fermentación final en la
    /// nevera, un control, el horno y el enfriado: listo el sáb a las 13:45.
    private func plan() -> Plan {
        makePlan([
            makeStep("refresh-1", .refresh(1), start: friday(11, 45), minutes: 600),
            makeStep("proof", .proof, .wait, start: friday(21, 45), minutes: 900, place: .fridge),
            makeStep("control-proof", .control("proof"), .control, start: friday(12, 30, plusDays: 1), minutes: 0),
            makeStep("bake-1", .bake(piece: 1), start: friday(12, 45, plusDays: 1), minutes: 15),
            makeStep("oven-1", .bake(piece: 1), .oven, start: friday(13, 0, plusDays: 1), minutes: 45),
            makeStep("cool", .cool, .wait, start: friday(13, 45, plusDays: 1), minutes: 0),
        ])
    }

    @Test("de la hora redonda antes del primer paso a la de después de listo, cada 4 h; el día de los extremos, aparte")
    func ticks() throws {
        let bar = PlanBar(plan: plan(), request: try request())
        // Solo la hora: así las etiquetas, en su sitio, no se pisan; el día va en otra línea.
        #expect(bar.ticks.map(\.label) == ["8", "12", "16", "20", "0", "4", "8", "12", "16"])
        #expect(bar.startDay == "vie")
        #expect(bar.endDay == "sáb")
        #expect(bar.ticks.first?.fraction == 0)
        #expect(bar.ticks.last?.fraction == 1)
        #expect(bar.ticks[4].fraction == 0.5)
    }

    @Test("manos donde empieza cada paso con manos; la espera que sigue, la nevera, el horno y el hueco de dormir")
    func segments() throws {
        let bar = PlanBar(plan: plan(), request: try request())
        #expect(bar.segments == [
            PlanBar.Segment(kind: .blocked, from: at(930), to: at(1410)),
            PlanBar.Segment(kind: .wait, from: at(235), to: at(825)),
            PlanBar.Segment(kind: .fridge, from: at(825), to: at(1725)),
            PlanBar.Segment(kind: .oven, from: at(1740), to: at(1785)),
            PlanBar.Segment(kind: .hands, from: at(225), to: at(225)),
            PlanBar.Segment(kind: .hands, from: at(1725), to: at(1725)),
        ])
    }

    @Test("un plan largo cuenta las horas más espaciadas: nunca más de 8 tramos")
    func longPlan() throws {
        let long = makePlan([
            makeStep("mix", .mix, start: friday(9, 10), minutes: 20),
            makeStep("cool", .cool, .wait, start: friday(9, 0, plusDays: 2), minutes: 60),
        ])
        let bar = PlanBar(plan: long, request: try request())
        // De vie 8:00 a dom 16:00 (56 h): cada 8 h son 7 tramos.
        #expect(bar.ticks.map(\.label) == ["8", "16", "0", "8", "16", "0", "8", "16"])
        #expect(bar.endDay == "dom")
    }

    @Test("los huecos solo para este plan también salen, recortados a la barra")
    func extraBlocked() throws {
        let base = try request()
        let req = PlanRequest(
            recipe: base.recipe, ferment: base.ferment, pieces: base.pieces, pieceWeight: base.pieceWeight, vessel: base.vessel, anchor: base.anchor,
            earliestStart: base.earliestStart, home: base.home, gaps: base.gaps,
            extraBlocked: [Span(start: friday(6, 0), end: friday(9, 0))], equipment: base.equipment, starters: base.starters,
            yeastFactor: base.yeastFactor, utcOffsets: base.utcOffsets)
        let bar = PlanBar(plan: plan(), request: req)
        #expect(bar.segments.filter { $0.kind == .blocked } == [
            PlanBar.Segment(kind: .blocked, from: 0, to: at(60)),
            PlanBar.Segment(kind: .blocked, from: at(930), to: at(1410)),
        ])
    }

    @Test("cada hora va centrada en su sitio de la barra; en los bordes, sin salirse")
    func labelOffset() {
        // Una barra de 300 pt y etiquetas de 20 pt.
        #expect(PlanBar.labelOffset(fraction: 0.5, labelWidth: 20, barWidth: 300) == 140)
        #expect(PlanBar.labelOffset(fraction: 0.75, labelWidth: 20, barWidth: 300) == 215)
        #expect(PlanBar.labelOffset(fraction: 0, labelWidth: 20, barWidth: 300) == 0)
        #expect(PlanBar.labelOffset(fraction: 1, labelWidth: 20, barWidth: 300) == 280)
        #expect(PlanBar.labelOffset(fraction: 0.02, labelWidth: 20, barWidth: 300) == 0)
    }
}
