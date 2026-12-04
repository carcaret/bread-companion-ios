import Application
import Domain

/// Datos de ejemplo para las capturas y los tests de interfaz (`-demo` al arrancar), con el reloj
/// parado el viernes 2 de octubre de 2026 a las 22:55 en Madrid: una masa madre de trigo de 15 g
/// refrescada el 23 de septiembre y una de centeno de 10 g del 29; en curso, el pan de trigo con
/// masa madre para el sábado 3 a las 16:00, hecho con el planificador y con el primer refresco
/// marcado; y en el historial, el del sábado anterior con su nota. Nunca se usan en el iPhone.
enum DemoData {
    /// Madrid en octubre, con horario de verano.
    static let utcOffsetSeconds = 7200
    /// Vie 2 oct 2026, 22:55.
    static let now = instant(2026, 10, 2, 22, 55)

    static func make(recipes: [Recipe]) -> BreadData {
        var data = BreadData.initial
        data.starters = [
            StarterState(id: "trigo", kind: .wheatStarter, grams: 15, hydration: 1, lastRefreshed: day(2026, 9, 23), factor: 1),
            StarterState(id: "centeno", kind: .ryeStarter, grams: 10, hydration: 1, lastRefreshed: day(2026, 9, 29), factor: 1),
        ]
        guard let wheat = recipes.first(where: { $0.id == "wheat" }) else { return data }
        if var past = bake(wheat, data: data, earliest: instant(2026, 9, 25, 8, 0), readyBy: instant(2026, 9, 26, 13, 0)) {
            past = followed(past)
            past.note = "Se aplanó al sacarla"
            data.history = [past]
        }
        if var active = bake(wheat, data: data, earliest: instant(2026, 10, 2, 10, 0), readyBy: instant(2026, 10, 3, 16, 0)),
           let refresh = active.plan.steps.first(where: { $0.id == "refresh-1" }) {
            active = BakeEngine.markDone(active, stepID: refresh.id, at: refresh.start.adding(minutes: PlannedStep.mixingMinutes)).0
            data.activeBake = active
        }
        return data
    }

    /// La horneada que daría «Nuevo plan» con esa receta y esas horas: el plan del planificador o,
    /// si no encaja, el más cercano.
    private static func bake(_ recipe: Recipe, data: BreadData, earliest: Instant, readyBy: Instant) -> Bake? {
        let offsets = UTCOffsets(fixed: utcOffsetSeconds)
        var draft = PlanDraft(recipe: recipe, data: data, now: earliest, utcOffsets: offsets)
        draft.anchor = .readyBy(readyBy)
        draft.earliestStart = earliest
        guard let request = draft.request(recipes: [recipe], data: data, offsets: offsets) else { return nil }
        let plan: Plan
        switch Planner.plan(request) {
        case .plan(let fitted): plan = fitted
        case .noFit(let closest?, _): plan = closest
        case .noFit(nil, _): return nil
        }
        return Bake(id: String(earliest.secondsSinceEpoch), request: request, plan: plan)
    }

    /// La horneada seguida al pie de la letra: cada paso con manos marcado al acabar sus manos y
    /// cada control respondido «Sí» a su hora.
    private static func followed(_ bake: Bake) -> Bake {
        var bake = bake
        for id in bake.plan.steps.map(\.id) {
            guard let step = bake.plan.steps.first(where: { $0.id == id }) else { continue }
            switch step.kind {
            case .hands: bake = BakeEngine.markDone(bake, stepID: id, at: step.start.adding(minutes: PlannedStep.mixingMinutes)).0
            case .control: bake = BakeEngine.answer(bake, stepID: id, .ready, at: step.start).0
            case .wait, .oven: break
            }
        }
        return bake
    }

    private static func day(_ year: Int, _ month: Int, _ day: Int) -> LocalDate {
        guard let date = LocalDate(year: year, month: month, day: day) else { preconditionFailure("Fecha imposible") }
        return date
    }

    private static func instant(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Instant {
        guard let instant = Instant(Self.day(year, month, day), hour: hour, minute: minute, utcOffsetSeconds: utcOffsetSeconds) else {
            preconditionFailure("Hora imposible")
        }
        return instant
    }
}
