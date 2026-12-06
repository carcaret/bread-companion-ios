/// Cuánto tarda una fermentación con la temperatura hora a hora.
struct FermentationModel: Sendable {
    /// Lo máximo que se deja correr un proceso: 48 h.
    static let maximumMinutes = 2_880

    static let stepMinutes = 15

    /// Los minutos del principio en los que un fermento que sale de la nevera tras `days` días no
    /// avanza: `60 + 12 × días`, como mucho 240, redondeados hacia arriba a 15.
    static func coldStartMinutes(days: Int) -> Int {
        let cold = min(240, 60 + 12 * days)
        return (cold + stepMinutes - 1) / stepMinutes * stepMinutes
    }

    /// Minutos que tarda el proceso empezando en `start` en hacer `target` de su avance (1, entero),
    /// o `nil` si pasa de 48 h o si el inóculo no es finito o es ≤ 0.
    ///
    /// - `celsius`: la temperatura de la masa en `start`.
    /// - `surroundings`: la del sitio donde está la masa en cada instante; la masa se acerca a ella
    ///   con la inercia de su peso (`inertiaMinutes`, ver `DoughTemperature`).
    /// - `hydration`: la de la masa madre; solo cuenta en `.refresh` (< 0,8 → horas × 1,2).
    /// - `factor`: multiplica las horas (lo aprendido de este panadero y su cocina).
    /// - `coldStartDays`: días que el fermento estuvo en la nevera; suma al principio
    ///   `coldStartMinutes(days:)` minutos en los que no avanza el progreso (la masa sí se templa).
    ///
    /// Se integra en pasos de 15 min con la temperatura de la masa al inicio de cada paso.
    static func duration(
        _ process: FermentationProcess,
        inoculum: Double,
        hydration: Double,
        start: Instant,
        celsius startCelsius: Double,
        surroundings: (Instant) -> Double,
        inertiaMinutes: Double,
        factor: Double,
        coldStartDays: Int?,
        target: Double = 1
    ) -> Int? {
        guard let hours = hours(process, inoculum: inoculum, hydration: hydration, factor: factor) else { return nil }

        var celsius = startCelsius
        var elapsed = 0
        let step = Double(stepMinutes)
        let kept = DoughTemperature.keptFraction(minutes: step, inertia: inertiaMinutes)
        // El arranque en frío no avanza, pero la masa se va templando.
        for _ in 0..<(coldStartDays.map(coldStartMinutes(days:)) ?? 0) / stepMinutes {
            celsius = DoughTemperature.after(from: celsius, surroundings: surroundings(start.adding(minutes: elapsed)), keeping: kept)
            elapsed += stepMinutes
        }

        var progress = 0.0
        while progress < target {
            if elapsed > maximumMinutes { return nil }
            progress += step / 60 * relativeRate(at: celsius) / hours
            celsius = DoughTemperature.after(from: celsius, surroundings: surroundings(start.adding(minutes: elapsed)), keeping: kept)
            elapsed += stepMinutes
        }
        return elapsed > maximumMinutes ? nil : elapsed
    }

    /// Las horas que dura el proceso a 21 °C con ese factor; la firmeza (hidratación < 0,8) solo
    /// ralentiza el refresco de la masa madre. `nil` con un inóculo no finito o ≤ 0.
    private static func hours(_ process: FermentationProcess, inoculum: Double, hydration: Double, factor: Double) -> Double? {
        guard inoculum.isFinite, inoculum > 0 else { return nil }
        var firmness = 1.0
        if case .refresh = process, hydration < 0.8 { firmness = 1.2 }
        let hours = ReferenceCurves.hoursAt21(process, inoculum: inoculum) * factor * firmness
        return hours > 0 ? hours : nil
    }
}
