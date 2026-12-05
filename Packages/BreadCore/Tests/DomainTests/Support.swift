import Domain

// Literales cómodos para los tests: "2026-04-24" como fecha. En el código de producción las
// fechas se leen con `LocalDate(iso:)`, que puede fallar.
extension LocalDate: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        guard let date = LocalDate(iso: value) else { fatalError("Fecha de test inválida: \(value)") }
        self = date
    }
}

extension LocalDate {
    init(_ iso: String) { self.init(stringLiteral: iso) }
}

/// Equivalente a `toBeCloseTo(expected, digits)` de Vitest: |a − b| < 10^−digits / 2.
func isClose(_ actual: Double, _ expected: Double, digits: Int = 2) -> Bool {
    var tolerance = 0.5
    for _ in 0..<digits { tolerance /= 10 }
    return abs(actual - expected) < tolerance
}

// Los ids de los pasos como texto en los tests: "refresh-1" es `.refresh(1)`. En el código de
// producción se escriben con su caso; un texto que no es un paso es un error del test.
extension StepID: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        guard let id = StepID(rawValue: value) else { fatalError("Id de paso inválido en el test: \(value)") }
        self = id
    }
}
