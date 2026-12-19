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
    /// La última hora de listo: «Listo a las» vuelve a ella tras pasar por «Empiezo a las».
    private var lastReadyBy: Instant?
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

    /// Las masas madre que hay (para decir cuánta tienes de cada una).
    public var starters: [StarterState] { app.data.starters }

    /// Los huecos de los ajustes: la pantalla los enseña, sin cambiarlos.
    public var gaps: [NamedGap] { app.data.settings.gaps }

    /// La petición con que se calculó el resultado (para la barra de tiempo y la cabecera del plan).
    public var planRequest: PlanRequest? { computed?.request }

    /// «Empezar» se puede tocar: hay un plan o, si no encaja, el más cercano; no falta la masa
    /// madre, no hay otra horneada en curso y los datos se leyeron.
    public var canBegin: Bool {
        guard app.loadError == nil, app.data.activeBake == nil, missingStarter == nil else { return false }
        return chosenPlan() != nil
    }

    /// «Listo a las» (`true`) o «Empiezo a las». Al pasar a «Empiezo a las», se empieza desde
    /// «puedo empezar desde»; al volver, a la hora de listo que había.
    public var isReadyBy: Bool {
        get {
            if case .readyBy = draft.anchor { true } else { false }
        }
        set {
            switch (draft.anchor, newValue) {
            case (.readyBy(let ready), false):
                lastReadyBy = ready
                draft.anchor = .startAt(draft.earliestStart)
            case (.startAt(let start), true):
                draft.anchor = .readyBy(lastReadyBy ?? start)
            default: break
            }
        }
    }

    /// Una hora elegida en la pantalla (segundos desde 1970), al minuto y con la diferencia con UTC
    /// de su día.
    public func instant(secondsSinceEpoch: Int) -> Instant {
        let seconds = secondsSinceEpoch - ((secondsSinceEpoch % 60) + 60) % 60
        let guess = Instant(secondsSinceEpoch: seconds, utcOffsetSeconds: clock.now().utcOffsetSeconds)
        let offsets = clock.utcOffsets(from: guess.localDate.adding(days: -1), days: 3)
        let first = Instant(secondsSinceEpoch: seconds, utcOffsetSeconds: offsets.seconds(on: guess.localDate))
        return Instant(secondsSinceEpoch: seconds, utcOffsetSeconds: offsets.seconds(on: first.localDate))
    }

    /// «Añadir un hueco solo para este plan»: de `extraGapMinutes`, `extraGapLeadMinutes` después
    /// de «puedo empezar desde» (luego se cambian su inicio y su fin).
    public func addExtraGap() {
        let start = draft.earliestStart.adding(minutes: Self.extraGapLeadMinutes)
        draft.extraBlocked.append(Span(start: start, end: start.adding(minutes: Self.extraGapMinutes)))
    }

    /// El inicio de un hueco solo para este plan: el hueco entero se mueve, con lo que dura.
    public func setExtraGap(at index: Int, start: Instant) {
        guard draft.extraBlocked.indices.contains(index) else { return }
        let span = draft.extraBlocked[index]
        draft.extraBlocked[index] = Span(start: start, end: start.adding(minutes: span.end - span.start))
    }

    /// El fin de un hueco solo para este plan; como poco, un minuto después del inicio.
    public func setExtraGap(at index: Int, end: Instant) {
        guard draft.extraBlocked.indices.contains(index) else { return }
        let span = draft.extraBlocked[index]
        draft.extraBlocked[index] = Span(start: span.start, end: end > span.start ? end : span.start.adding(minutes: 1))
    }

    public func removeExtraGap(at index: Int) {
        guard draft.extraBlocked.indices.contains(index) else { return }
        draft.extraBlocked.remove(at: index)
    }

    static let extraGapLeadMinutes = 60
    static let extraGapMinutes = 120

    /// Los fermentos que admite la receta del borrador.
    public var ferments: [FermentKind] {
        recipes.first { $0.id == draft.recipeID }?.ferments.map(\.kind) ?? []
    }

    /// Los recipientes que admite la receta del borrador, en su orden («Cómo lo horneas»).
    public var vessels: [Vessel] {
        recipes.first { $0.id == draft.recipeID }?.vessels.map(\.vessel) ?? []
    }

    /// Cuántas piezas caben a la vez en el horno con ese recipiente, según los ajustes.
    public func capacity(for vessel: Vessel) -> Int {
        app.data.settings.equipment.capacity(for: vessel)
    }

    /// Elige cómo se hornea: si el peso por pieza pasa del máximo del recipiente, baja a ese máximo.
    public func choose(vessel: Vessel) {
        guard let recipe = recipes.first(where: { $0.id == draft.recipeID }) else { return }
        draft.choose(vessel: vessel, in: recipe)
    }

    /// El peso por pieza que admite el recipiente elegido: hasta ahí llega «Peso por pieza».
    public var maxPieceWeight: Double { draft.maxPieceWeight }

    /// Qué falta si el fermento es masa madre y no hay ninguna de ese tipo; `nil` si no falta nada.
    public var missingStarter: String? {
        let ferment = draft.ferment
        guard ferment.isStarter, !app.data.starters.contains(where: { $0.kind == ferment }) else { return nil }
        return PlanText.missingStarter(ferment)
    }

    /// Elige el pan: cambian el fermento, el recipiente, las piezas y el peso por pieza (`PlanDraft.choose`).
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

    /// «Tu plan»: las fermentaciones que pueden ir al horno con luz, encendidas si van
    /// (`NewPlanText.ovenLightRows`). Si el horno con luz no calienta o no se usa, ninguna.
    public var ovenLightRows: [NewPlanText.OvenLightRow] {
        guard let request = planRequest, let plan = chosenPlan() else { return [] }
        return NewPlanText.ovenLightRows(plan, warms: request.ovenLightWarms)
    }

    /// «Tu plan»: la fermentación final en la nevera, encendida si va; `nil` si la receta no la admite.
    public var fridgeProofRow: NewPlanText.FridgeRow? {
        guard let request = planRequest, let plan = chosenPlan() else { return nil }
        return NewPlanText.fridgeProofRow(plan, request: request)
    }

    /// Lleva la fermentación final a la nevera o la saca de ella y vuelve a pedir el plan: encendida,
    /// va a la nevera aunque la app no la elija (y no al horno con luz); apagada, no va.
    public func setFridgeProof(on: Bool) {
        draft.fridgeProofForced = on
        draft.fridgeProofRefused = !on
        if on { draft.ovenLightForced.remove(.proof) }
        compute()
    }

    /// Enciende o apaga el horno con luz en una fermentación y vuelve a pedir el plan: encendida, va
    /// al horno aunque la app no la elija (y la fermentación final, fuera de la nevera); apagada, no va.
    public func setOvenLight(_ use: OvenLightUse, on: Bool) {
        if on {
            draft.ovenLightRefused.remove(use)
            draft.ovenLightForced.insert(use)
            if use == .proof { draft.fridgeProofForced = false }
        } else {
            draft.ovenLightForced.remove(use)
            draft.ovenLightRefused.insert(use)
        }
        compute()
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

    /// «Empezar»: crea la horneada con el plan (o con el más cercano) y la guarda. `false` (y no
    /// toca nada) si ya hay una horneada en curso, falta la masa madre, no hay ningún plan o los
    /// datos no se pudieron leer.
    ///
    /// Si el plan empieza antes de ahora (la pantalla llevaba un rato abierta), lo recalcula desde
    /// ahora (`PlanDraft.notBefore`). Si entonces deja de encajar, no empieza: el resultado nuevo
    /// dice por qué y el usuario decide.
    public func begin() async -> Bool {
        guard app.loadError == nil, app.data.activeBake == nil, missingStarter == nil else { return false }
        if computed?.draft != draft || computed?.data != app.data { compute() }
        guard var plan = chosenPlan() else { return false }
        let now = clock.now()
        if let first = plan.steps.first, first.start < now {
            let fitted = if case .plan = result { true } else { false }
            draft.notBefore(now)
            compute()
            if fitted, case .noFit = result { return false }
            guard let recomputed = chosenPlan() else { return false }
            plan = recomputed
        }
        guard let request = computed?.request else { return false }
        let bake = Bake(id: String(clock.now().secondsSinceEpoch), request: request, plan: plan)
        await app.update { $0.start(bake) }
        return app.data.activeBake == bake
    }

    /// El plan con el que se empezaría: el calculado o, si no encaja, el más cercano.
    private func chosenPlan() -> Plan? {
        switch result {
        case .plan(let plan): plan
        case .noFit(_, let closest): closest
        case nil: nil
        }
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
