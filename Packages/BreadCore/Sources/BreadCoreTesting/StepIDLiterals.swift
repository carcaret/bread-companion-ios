import Domain

// Los ids de los pasos como texto en los tests que usan este módulo: "refresh-1" es `.refresh(1)`.
// En el código de producción se escriben con su caso; un texto que no es un paso es un error del
// test. (Los tests de Domain y Presentation, que no dependen de este módulo, tienen el suyo.)
extension StepID: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        guard let id = StepID(rawValue: value) else { fatalError("Id de paso inválido en el test: \(value)") }
        self = id
    }
}
