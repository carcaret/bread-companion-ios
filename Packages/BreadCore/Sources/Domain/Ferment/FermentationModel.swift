/// Cuánto tarda una fermentación con la temperatura hora a hora.
public struct FermentationModel: Sendable {
    /// Lo máximo que se deja correr un proceso: 48 h.
    public static let maximumMinutes = 2_880

    private static let stepMinutes = 15
    private static let fridgeThreshold = 6.0
    private static let fridgeCoolingMinutes = 120
    private static let fridgeTemperature = 4.0

    /// Minutos que tarda el proceso empezando en `start`, o `nil` si pasa de 48 h o si el inóculo no es finito o es ≤ 0.
    ///
    /// - `temperature`: la temperatura de la masa en el instante dado.
    /// - `hydration`: la de la masa madre; solo cuenta en `.refresh` (< 0,8 -> horas × 1,2).
    /// - `factor`: multiplica las horas (lo aprendido de este panadero y su cocina).
    /// - `coldStartDays`: días que el fermento estuvo en la nevera; suma al principio
    ///   `60 + 12 × días` minutos (como mucho 240, redondeados a 15) en los que no avanza el progreso.
    ///
    /// Se integra en pasos de 15 min con la temperatura del inicio de cada paso. En la nevera
    /// (≤ 6 °C) las 2 primeras horas cuentan a la media entre la temperatura de entrada (la del
    /// paso anterior; 21 °C si se empieza dentro) y 4 °C.
    /// Los minutos del principio en los que un fermento que sale de la nevera tras `days` días no
    /// avanza: `60 + 12 × días`, como mucho 240, redondeados hacia arriba a 15.
    static func coldStartMinutes(days: Int) -> Int {
        let cold = min(240, 60 + 12 * days)
        return (cold + stepMinutes - 1) / stepMinutes * stepMinutes
    }

    public static func duration(
        _ process: FermentationProcess,
        inoculum: Double,
        hydration: Double,
        start: Instant,
        temperature: (Instant) -> Double,
        factor: Double,
        coldStartDays: Int?
    ) -> Int? {
        guard inoculum.isFinite, inoculum > 0 else { return nil }
        // La firmeza (hidratación < 0,8) solo ralentiza el refresco de la masa madre.
        var firmness = 1.0
        if case .refresh = process, hydration < 0.8 { firmness = 1.2 }
        let hours = ReferenceCurves.hoursAt21(process, inoculum: inoculum) * factor * firmness
        guard hours > 0 else { return nil }

        var elapsed = coldStartDays.map(coldStartMinutes(days:)) ?? 0

        var progress = 0.0
        var previous: Double?
        var fridgeMinutes = 0
        var entry = 21.0
        while progress < 1 {
            if elapsed > maximumMinutes { return nil }
            let raw = temperature(start.adding(minutes: elapsed))
            var celsius = raw
            if raw <= fridgeThreshold {
                if let previous, previous > fridgeThreshold { entry = previous }
                if fridgeMinutes < fridgeCoolingMinutes {
                    celsius = (entry + fridgeTemperature) / 2
                }
                fridgeMinutes += stepMinutes
            } else {
                fridgeMinutes = 0
            }
            previous = raw
            progress += Double(stepMinutes) / 60 * relativeRate(at: celsius) / hours
            elapsed += stepMinutes
        }
        return elapsed > maximumMinutes ? nil : elapsed
    }
}
