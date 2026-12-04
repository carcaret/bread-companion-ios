import Application
import Domain
import Observation
import Presentation

/// «Nuevo plan», en tres pasos: el pan → el fermento y la cantidad → cuándo (y la casa). Después,
/// el plan (o por qué no encaja, con el más cercano) y «Empezar».
@MainActor
@Observable
public final class NewPlanModel {
    public enum Stage: Sendable {
        case bread, ferment, when, plan
    }

    /// Lo que sale de pedir el plan: el plan, o por qué no encaja y el más cercano (con el que también
    /// se puede empezar).
    public enum Result: Sendable, Equatable {
        case plan(Plan)
        case noFit(message: String, closest: Plan?)
    }

    public internal(set) var stage: Stage = .bread
    public var draft: PlanDraft
    public internal(set) var result: Result?

    private let app: AppModel
    private let clock: any Clock
    /// Con qué se calculó `result`: si el borrador o los datos cambian, «Empezar» vuelve a calcular.
    private var computed: Computed?

    private struct Computed {
        let draft: PlanDraft
        let data: BreadData
        let request: PlanRequest?
    }

    /// Días tras el último día del borrador de los que se piden las diferencias con UTC: lo que puede
    /// durar un plan desde que empieza, con margen.
    private static let offsetDaysAfter = 7

    /// Empieza con el borrador por defecto de la primera receta. La app siempre tiene recetas.
    public init(app: AppModel, clock: any Clock) {
        precondition(!app.recipes.isEmpty, "Nuevo plan necesita al menos una receta")
        self.app = app
        self.clock = clock
        let now = clock.now()
        draft = PlanDraft(recipe: app.recipes[0], data: app.data, now: now,
                          utcOffsets: clock.utcOffsets(from: now.localDate, days: 2))
    }

    public var recipes: [Recipe] { app.recipes }

    /// Los fermentos que admite la receta del borrador.
    public var ferments: [FermentKind] {
        recipes.first { $0.id == draft.recipeID }?.ferments.map(\.kind) ?? []
    }

    /// Qué falta si el fermento es masa madre y no hay ninguna de ese tipo; `nil` si no falta nada.
    public var missingStarter: String? {
        let ferment = draft.ferment
        guard ferment.isStarter, !app.data.starters.contains(where: { $0.kind == ferment }) else { return nil }
        let name = ferment == .ryeStarter ? "centeno" : "trigo"
        return "No tienes masa madre de \(name). Añádela en Masas madre."
    }

    /// Elige el pan: cambian el fermento, las piezas y el peso por pieza (`PlanDraft.choose`).
    public func choose(recipeID: String) {
        guard let recipe = recipes.first(where: { $0.id == recipeID }) else { return }
        draft.choose(recipe, data: app.data)
    }

    /// Al paso siguiente; de «cuándo» al plan, calculándolo.
    public func next() {
        switch stage {
        case .bread: stage = .ferment
        case .ferment: stage = .when
        case .when:
            compute()
            stage = .plan
        case .plan: break
        }
    }

    public func back() {
        switch stage {
        case .bread, .ferment: stage = .bread
        case .when: stage = .ferment
        case .plan: stage = .when
        }
    }

    /// Pide el plan para el borrador. Sin la masa madre, dice qué falta.
    public func compute() {
        let data = app.data
        if let missingStarter {
            result = .noFit(message: missingStarter, closest: nil)
            computed = Computed(draft: draft, data: data, request: nil)
            return
        }
        let request = draft.request(recipes: recipes, data: data, offsets: offsets())
        computed = Computed(draft: draft, data: data, request: request)
        guard let request else {
            result = nil
            return
        }
        switch Planner.plan(request) {
        case .plan(let plan):
            result = .plan(plan)
        case .noFit(let closest, let conflicts):
            result = .noFit(message: PlanText.noFit(conflicts, closest: closest, request: request), closest: closest)
        }
    }

    /// «Empezar»: crea la horneada con el plan (o con el más cercano) y la guarda. `false` si falta
    /// la masa madre, no hay ningún plan o los datos no se pudieron leer.
    public func begin() async -> Bool {
        guard app.loadError == nil, missingStarter == nil else { return false }
        if computed?.draft != draft || computed?.data != app.data { compute() }
        guard let request = computed?.request else { return false }
        let plan: Plan
        switch result {
        case .plan(let chosen): plan = chosen
        case .noFit(_, let closest?): plan = closest
        case .noFit(_, nil), nil: return false
        }
        let bake = Bake(id: String(clock.now().secondsSinceEpoch), request: request, plan: plan)
        await app.update { $0.start(bake) }
        return app.data.activeBake == bake
    }

    /// Las diferencias con UTC desde la víspera del primer día del borrador hasta una semana después
    /// del último.
    private func offsets() -> UTCOffsets {
        let anchorDate: LocalDate
        switch draft.anchor {
        case .readyBy(let instant), .startAt(let instant): anchorDate = instant.localDate
        }
        let start = draft.earliestStart.localDate
        let from = min(clock.now().localDate, start, anchorDate).adding(days: -1)
        let to = max(start, anchorDate).adding(days: Self.offsetDaysAfter)
        return clock.utcOffsets(from: from, days: from.days(until: to) + 1)
    }
}
