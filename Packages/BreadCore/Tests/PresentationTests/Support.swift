@testable import Domain
import RecipeCatalog
import Testing

// Ayudas comunes de los tests de textos.

/// Las 7:30 del viernes 2 de octubre de 2026 (hora de verano, +2 h) más `minutes` minutos.
func friday(_ hour: Int = 7, _ minute: Int = 30, plusDays days: Int = 0) -> Instant {
    Instant(LocalDate(year: 2026, month: 10, day: 2 + days)!, hour: hour, minute: minute, utcOffsetSeconds: 7200)!
}

func options() -> PlanOptions {
    PlanOptions(fermentRatio: 0.2, lastRefreshInoculum: nil, bulkPlace: .ambient, proofPlace: .ambient, yeastBoost: false)
}

/// Un id cualquiera, para los pasos cuyo texto no depende de él.
let anyStepID: StepID = .mix

/// Un paso a mano, para probar un texto sin planificar.
func makeStep(
    _ id: StepID, _ action: StepAction, _ kind: StepKind = .hands, start: Instant = friday(), minutes: Int = 30,
    place: Place? = nil, ingredients: [Ingredient] = [], water: Double? = nil, oven: [Int] = [], ideal: Int? = nil,
    vessel: Vessel? = nil, stages: [OvenStage]? = nil
) -> PlannedStep {
    PlannedStep(id: id, action: action, kind: kind, start: start, minutes: minutes, place: place, ingredients: ingredients,
                waterCelsius: water, ovenCelsius: oven, idealMinutes: ideal, vessel: vessel, ovenStages: stages)
}

func makePlan(_ steps: [PlannedStep]) -> Plan {
    Plan(options: options(), steps: steps, doughCelsius: 24)
}

/// Un plan de `pieces` panes con sus pasos de meter y de horno.
func ovenPlan(pieces: Int) -> Plan {
    var steps: [PlannedStep] = []
    for piece in 1...pieces {
        steps.append(makeStep(.bake(piece: piece), .bake(piece: piece)))
        steps.append(makeStep(.oven(piece: piece), .bake(piece: piece), .oven, minutes: 45, oven: [250, 230]))
    }
    return makePlan(steps)
}

/// Una petición de trigo con masa madre para el viernes 2 y el sábado 3 de octubre.
func request(anchor: Anchor? = nil, pieces: Int = 2) throws -> PlanRequest {
    let sleep = Gap(weekdays: [1, 2, 3, 4, 5, 6, 7], start: TimeOfDay(hour: 23, minute: 30), end: TimeOfDay(hour: 7, minute: 30))
    return PlanRequest(
        recipe: try #require(try RecipeCatalog.all().first { $0.id == "wheat" }), ferment: .wheatStarter, pieces: pieces,
        pieceWeight: 960, vessel: .pot, anchor: anchor ?? .readyBy(friday(14, 0, plusDays: 1)), earliestStart: friday(11, 30),
        home: Home(day: 24, night: 20, ovenLight: 27), gaps: [sleep], extraBlocked: [], equipment: Equipment(pots: 1, molds: []),
        starters: [StarterState(id: "trigo", kind: .wheatStarter, grams: 50, hydration: 1, lastRefreshed: "2026-10-01", factor: 1)],
        yeastFactor: 1, utcOffsets: UTCOffsets(fixed: 7200))
}

extension LocalDate: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        guard let date = LocalDate(iso: value) else { fatalError("Fecha de test inválida: \(value)") }
        self = date
    }
}

// Los ids de los pasos como texto en los tests: "refresh-1" es `.refresh(1)`. En el código de
// producción se escriben con su caso; un texto que no es un paso es un error del test.
extension StepID: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        guard let id = StepID(rawValue: value) else { fatalError("Id de paso inválido en el test: \(value)") }
        self = id
    }
}
