import Application
import Domain
import RecipeCatalog

/// Una horneada con la masa en el horno con la luz, para los tests de lo que hace la app con Home
/// Assistant: el pan de trigo en una casa fría (19 °C de día, 17 °C de noche) con el bloque y la
/// fermentación final en el horno con la luz a 27 °C, listo el sábado 3 de octubre de 2026 a las
/// 16:00 (hora de verano).
public enum OvenLightFixtures {
    public static let offset = 7200
    public static let ovenCelsius = 27.0

    /// La horneada recién planificada, sin nada hecho.
    public static func bake(id: String = "horneada-horno") throws -> Bake {
        let recipes = try RecipeCatalog.all()
        guard let wheat = recipes.first(where: { $0.id == "wheat" }),
              let friday = LocalDate(iso: "2026-10-02"), let saturday = LocalDate(iso: "2026-10-03"),
              let refreshed = LocalDate(iso: "2026-09-23"),
              let earliest = Instant(friday, hour: 11, minute: 30, utcOffsetSeconds: offset),
              let ready = Instant(saturday, hour: 16, minute: 0, utcOffsetSeconds: offset)
        else { throw FixtureError.impossible }
        var data = BreadData.initial
        data.starters = [StarterState(id: "trigo", kind: .wheatStarter, grams: 15, hydration: 1, lastRefreshed: refreshed, factor: 1)]
        let offsets = UTCOffsets(fixed: offset)
        var draft = PlanDraft(recipe: wheat, data: data, now: earliest, utcOffsets: offsets)
        draft.anchor = .readyBy(ready)
        draft.earliestStart = earliest
        draft.day = 19
        draft.night = 17
        draft.ovenLight = ovenCelsius
        draft.ovenLightForced = [.bulk, .proof]
        guard let request = draft.request(recipes: recipes, data: data, offsets: offsets) else { throw FixtureError.impossible }
        let plan: Plan
        switch Planner.plan(request) {
        case .plan(let found): plan = found
        case .noFit(let closest?, _): plan = closest
        case .noFit(nil, _): throw FixtureError.impossible
        }
        return Bake(id: id, request: request, plan: plan)
    }

    /// La horneada seguida al pie de la letra hasta `last` (incluido): cada paso con manos marcado al
    /// acabar sus manos y cada control respondido «Sí» a su hora.
    public static func followed(_ bake: Bake, through last: StepID) -> Bake {
        var bake = bake
        for id in bake.plan.steps.map(\.id) {
            guard let step = bake.plan.steps.first(where: { $0.id == id }) else { continue }
            switch step.kind {
            case .hands: bake = BakeEngine.markDone(bake, stepID: id, at: step.start.adding(minutes: step.attendedMinutes)).0
            case .control: bake = BakeEngine.answer(bake, stepID: id, .ready, at: step.start).0
            case .wait, .oven: break
            }
            if id == last { break }
        }
        return bake
    }

    /// Con la masa del bloque dentro (amasada).
    public static func bulkInside() throws -> Bake {
        followed(try bake(), through: .mix)
    }

    /// Con el bloque ya fuera (respondido que está lista) y la fermentación final aún sin empezar.
    public static func bulkOut() throws -> Bake {
        followed(try bake(), through: .control(of: .bulk))
    }

    public enum FixtureError: Error {
        case impossible
    }
}
