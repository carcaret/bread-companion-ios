import Application
import Domain
import RecipeCatalog
import Testing

/// Lo que cualquier `BreadDataStore` tiene que cumplir. Cada adaptador lo pasa con su propio test
/// parametrizado:
///
/// ```swift
/// @Test(arguments: BreadDataStoreContract.allCases)
/// func contract(_ check: BreadDataStoreContract) async throws {
///     try await check.verify(makeStore: { … }, makeUnreadable: { … })
/// }
/// ```
///
/// `makeStore` devuelve un store sobre un sitio compartido y recién vacío (un fichero, un
/// contenedor…): cada llamada es como un arranque nuevo sobre el mismo sitio. `makeUnreadable`
/// devuelve un store cuyo contenido guardado no se puede leer (solo lo usa `unreadableThrows`).
public enum BreadDataStoreContract: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case emptyLoadsNothing = "sin nada guardado, load devuelve nil"
    case savedLoads = "lo guardado se lee igual"
    case lastSaveWins = "lo último guardado gana"
    case survivesRestart = "otro arranque ve lo guardado"
    case unreadableThrows = "lo ilegible lanza al leer, no devuelve nil"

    public var testDescription: String { rawValue }

    public func verify(
        makeStore: () throws -> any BreadDataStore,
        makeUnreadable: (() throws -> any BreadDataStore)? = nil
    ) async throws {
        switch self {
        case .emptyLoadsNothing:
            #expect(try await makeStore().load() == nil)
        case .savedLoads:
            let store = try makeStore()
            try await store.save(Self.sample)
            #expect(try await store.load() == Self.sample)
        case .lastSaveWins:
            let store = try makeStore()
            try await store.save(.initial)
            try await store.save(Self.sample)
            #expect(try await store.load() == Self.sample)
        case .survivesRestart:
            try await makeStore().save(Self.sample)
            #expect(try await makeStore().load() == Self.sample)
        case .unreadableThrows:
            guard let makeUnreadable else {
                Issue.record("falta makeUnreadable para comprobar lo ilegible")
                return
            }
            let store = try makeUnreadable()
            await #expect(throws: (any Error).self) { try await store.load() }
        }
    }

    /// Datos con todas las variantes del modelo: dos masas madre, una horneada activa con un paso
    /// hecho y otra en el historial con nota, hechas con el planificador.
    public static let sample: BreadData = {
        var data = BreadData.initial
        data.starters = [
            StarterState(id: "trigo", kind: .wheatStarter, grams: 50, hydration: 1, lastRefreshed: day("2026-10-01"), factor: 1.1),
            StarterState(id: "centeno", kind: .ryeStarter, grams: 30, hydration: 1, lastRefreshed: day("2026-09-20"), factor: 0.9),
        ]
        data.yeastFactor = 1.2
        data.settings.gaps.append(NamedGap(id: "work", name: "Trabajo",
                                           gap: Gap(weekdays: [1, 2, 3, 4, 5], start: TimeOfDay(hour: 9, minute: 0), end: TimeOfDay(hour: 14, minute: 0))))

        var past = bake(id: "bake-1", ferment: .freshYeast, ready: day("2026-10-03"), starters: [])
        past.note = "Quedó bien; menos sal la próxima"
        data.history = [past]

        var active = bake(id: "bake-2", ferment: .wheatStarter, ready: day("2026-10-17"), starters: data.starters)
        if let first = active.plan.steps.first {
            active = BakeEngine.markDone(active, stepID: first.id, at: first.start).0
        }
        data.activeBake = active
        return data
    }()

    private static func day(_ iso: String) -> LocalDate {
        guard let date = LocalDate(iso: iso) else { fatalError("fecha inválida: \(iso)") }
        return date
    }

    private static func bake(id: String, ferment: FermentKind, ready: LocalDate, starters: [StarterState]) -> Bake {
        guard let recipe = try? RecipeCatalog.all().first(where: { $0.id == "wheat" }),
              let readyBy = Instant(ready, hour: 14, minute: 0, utcOffsetSeconds: 7200),
              let earliest = Instant(ready.adding(days: -2), hour: 8, minute: 0, utcOffsetSeconds: 7200)
        else { fatalError("los datos de ejemplo del contrato no se pueden montar") }
        let request = PlanRequest(
            recipe: recipe, ferment: ferment, pieces: 2, pieceWeight: 960, vessel: recipe.defaultVessel, anchor: .readyBy(readyBy), earliestStart: earliest,
            home: BreadData.initial.settings.home, gaps: BreadData.initial.settings.gaps.map(\.gap), extraBlocked: [],
            equipment: BreadData.initial.settings.equipment, starters: starters, yeastFactor: 1, utcOffsets: UTCOffsets(fixed: 7200))
        guard case .plan(let plan) = Planner.plan(request) else { fatalError("el planificador no encuentra plan para los datos de ejemplo") }
        return Bake(id: id, request: request, plan: plan)
    }
}
