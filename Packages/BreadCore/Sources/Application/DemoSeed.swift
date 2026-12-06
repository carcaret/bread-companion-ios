import Domain

/// Los datos de ejemplo de las capturas y los tests de interfaz (`-demo`), contados desde `now`
/// (en la demo, el vie 2 oct 2026 a las 22:55): una masa madre de trigo de 15 g refrescada hace
/// 9 días y una de centeno de 10 g de hace 3; en curso, el pan de trigo con masa madre para mañana
/// a las 16:00 empezado hoy a las 10:00, hecho con el planificador y con el primer refresco marcado
/// (el paso de ahora es su control); y en el historial, el de hace una semana con su nota. Nunca se
/// usan en el iPhone.
///
/// Si el planificador deja de dar un plan que encaje, la demo no sale a medias: se para y lo dice.
public enum DemoSeed {
    public static func data(recipes: [Recipe], now: Instant, utcOffsets: UTCOffsets) -> BreadData {
        let today = now.localDate
        var data = BreadData.initial
        data.starters = [
            StarterState(id: "trigo", kind: .wheatStarter, grams: 15, hydration: 1, lastRefreshed: today.adding(days: -9), factor: 1),
            StarterState(id: "centeno", kind: .ryeStarter, grams: 10, hydration: 1, lastRefreshed: today.adding(days: -3), factor: 1),
        ]
        guard let wheat = recipes.first(where: { $0.id == "wheat" }) else {
            preconditionFailure("La demo no encaja: no está la receta «wheat»")
        }
        func at(_ day: LocalDate, _ hour: Int) -> Instant {
            guard let instant = Instant(day, hour: hour, minute: 0, utcOffsetSeconds: utcOffsets.seconds(on: day)) else {
                preconditionFailure("La demo no encaja: hora imposible el \(day.iso) a las \(hour)")
            }
            return instant
        }

        var past = followed(bake(wheat, data: data, earliest: at(today.adding(days: -7), 8), readyBy: at(today.adding(days: -6), 13),
                                 offsets: utcOffsets))
        past.note = "Se aplanó al sacarla"
        data.history = [past]

        let active = bake(wheat, data: data, earliest: at(today, 10), readyBy: at(today.adding(days: 1), 16), offsets: utcOffsets)
        guard let refresh = active.plan.steps.first(where: { $0.id == .refresh(1) }) else {
            preconditionFailure("La demo no encaja: el plan en curso no tiene «refresh-1»")
        }
        data.activeBake = BakeEngine.markDone(active, stepID: refresh.id, at: refresh.start.adding(minutes: PlannedStep.mixingMinutes)).0
        return data
    }

    /// La horneada que daría «Nuevo plan» con esa receta y esas horas.
    private static func bake(_ recipe: Recipe, data: BreadData, earliest: Instant, readyBy: Instant, offsets: UTCOffsets) -> Bake {
        var draft = PlanDraft(recipe: recipe, data: data, now: earliest, utcOffsets: offsets)
        draft.anchor = .readyBy(readyBy)
        draft.earliestStart = earliest
        guard let request = draft.request(recipes: [recipe], data: data, offsets: offsets) else {
            preconditionFailure("La demo no encaja: no hay petición para «\(recipe.id)»")
        }
        guard case .plan(let plan) = Planner.plan(request) else {
            preconditionFailure("La demo no encaja: no hay plan para «\(recipe.id)» listo a las \(readyBy.localTime.hour):00 del \(readyBy.localDate.iso)")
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
}
