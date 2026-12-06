/// Velocidad de fermentación relativa a 21 °C (= 1), interpolación lineal y constante fuera de
/// los extremos (4 °C y 38 °C).
func relativeRate(at celsius: Double) -> Double {
    interpolate(TemperatureRateTable.points, at: celsius, extrapolate: false)
}

enum TemperatureRateTable {
    static let points: [(x: Double, y: Double)] = [
        (4, 0.05), (8, 0.15), (12, 0.3), (16, 0.55), (19, 0.8), (21, 1), (23, 1.25),
        (25, 1.5), (27, 1.8), (29, 2), (32, 2.1), (35, 2), (38, 1.5),
    ]
}

/// Interpolación lineal sobre puntos ordenados por `x` ascendente. Fuera de los extremos, o bien
/// constante, o bien siguiendo la pendiente del tramo extremo.
func interpolate(_ points: [(x: Double, y: Double)], at x: Double, extrapolate: Bool) -> Double {
    guard let first = points.first, let last = points.last else { return 0 }
    guard points.count > 1 else { return first.y }
    if x <= first.x {
        guard extrapolate else { return first.y }
        return line(points[0], points[1], at: x)
    }
    if x >= last.x {
        guard extrapolate else { return last.y }
        return line(points[points.count - 2], points[points.count - 1], at: x)
    }
    for index in 1..<points.count where x <= points[index].x {
        return line(points[index - 1], points[index], at: x)
    }
    return last.y
}

private func line(_ a: (x: Double, y: Double), _ b: (x: Double, y: Double), at x: Double) -> Double {
    a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x)
}

/// Logaritmo en base 2 sin Foundation. El valor se parte en mantisa y exponente (valor = mantisa ×
/// 2^exponente): el exponente aporta su parte exacta y el logaritmo de la mantisa sale de la serie
/// de atanh. La mantisa se lleva antes a [0,707; 1,414] para que la serie converja deprisa.
///
/// Devuelve 0 si el valor no es finito o es ≤ 0; quien la llama ya filtra esos casos.
func log2Value(_ value: Double) -> Double {
    guard value.isFinite, value > 0 else { return 0 }
    var mantissa = value.significand
    var exponent = Double(value.exponent)
    if mantissa > 1.4142135623730951 {
        mantissa /= 2
        exponent += 1
    }
    let z = (mantissa - 1) / (mantissa + 1)
    let z2 = z * z
    var term = z
    var sum = 0.0
    var n = 1.0
    for _ in 0..<30 {
        sum += term / n
        term *= z2
        n += 2
    }
    return exponent + 2 * sum / 0.6931471805599453
}

/// e^x sin Foundation: se divide x entre 2 hasta que |x| ≤ 0,5, se suma la serie de Taylor y se
/// eleva al cuadrado tantas veces como se dividió.
func expValue(_ x: Double) -> Double {
    guard x.isFinite else { return x > 0 ? .infinity : 0 }
    var reduced = x
    var halvings = 0
    while abs(reduced) > 0.5 {
        reduced /= 2
        halvings += 1
    }
    var term = 1.0
    var sum = 1.0
    for n in 1...20 {
        term *= reduced / Double(n)
        sum += term
    }
    for _ in 0..<halvings { sum *= sum }
    return sum
}

/// Raíz cúbica de un valor positivo sin Foundation (Newton); 0 si no es finito o es ≤ 0.
func cubeRootValue(_ value: Double) -> Double {
    guard value.isFinite, value > 0 else { return 0 }
    var root = value > 1 ? value / 3 : 1
    for _ in 0..<100 {
        let next = (2 * root + value / (root * root)) / 3
        if abs(next - root) <= 1e-15 * next { return next }
        root = next
    }
    return root
}
