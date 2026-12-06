/// Una espera de fermentación: qué proceso, con qué masa, dónde y a qué velocidad.
struct Fermentation {
    /// Durante las 2 primeras horas tras mezclar, la masa está a la temperatura de la mezcla.
    static let freshMixMinutes = 120

    let process: FermentationProcess
    let inoculum: Double
    let hydration: Double
    let place: Place
    let mixCelsius: Double
    let factor: Double
    let coldStartDays: Int?
    /// Multiplica lo que da el modelo (0,75 con levadura de apoyo).
    var scale = 1.0
    /// Duración elegida en lugar del modelo (la fermentación final en la nevera).
    var fixedMinutes: Int?
    /// Minutos del final que la masa pasa fuera del horno con la luz, a temperatura ambiente: el
    /// precalentado (la fermentación final en el horno con la luz).
    var ambientTailMinutes: Int?
    /// Desde cuándo está la masa fuera del horno con la luz (lo fija la línea de tiempo).
    var ambientFrom: Instant?

    /// Temperatura de la masa a cada hora, con la mezcla hecha en `mixedAt`. En la nevera no hay
    /// ventana de mezcla: el modelo ya enfría la masa al entrar. La hora local de cada instante es
    /// la de su día según `offsets` (de noche, de 22:00 a 8:00 locales, también tras el cambio de hora).
    func temperature(mixedAt: Instant, home: Home, offsets: UTCOffsets) -> (Instant) -> Double {
        let place = place
        let outFrom = ambientFrom?.secondsSinceEpoch
        let ambient = { (instant: Instant) in
            let here: Place = outFrom.map { instant.secondsSinceEpoch >= $0 } == true ? .ambient : place
            return home.celsius(at: offsets.localize(instant), place: here)
        }
        if fixedMinutes != nil || place == .fridge { return ambient }
        let freshUntil = mixedAt.secondsSinceEpoch + Self.freshMixMinutes * 60
        let mixCelsius = mixCelsius
        return { $0.secondsSinceEpoch < freshUntil ? mixCelsius : ambient($0) }
    }

    /// Minutos desde `start`: `fraction` de lo que pide el modelo (o de la duración elegida).
    /// `coldStart` dice si cuenta el arranque en frío (no, si la espera ya estaba en marcha). Con
    /// `ambientTailMinutes` y sin `ambientFrom`, los últimos minutos van a temperatura ambiente: la
    /// duración sale de ajustar a la vez cuánto dura y cuándo sale la masa (unas pocas vueltas; si
    /// oscila entre dos valores, el mayor).
    func minutes(start: Instant, mixedAt: Instant, home: Home, offsets: UTCOffsets, fraction: Double, coldStart: Bool) throws -> Int {
        guard let tail = ambientTailMinutes, ambientFrom == nil else {
            return try plainMinutes(start: start, mixedAt: mixedAt, home: home, offsets: offsets, fraction: fraction, coldStart: coldStart)
        }
        var guess = try plainMinutes(start: start, mixedAt: mixedAt, home: home, offsets: offsets, fraction: fraction, coldStart: coldStart)
        for _ in 0..<6 {
            let next = try settled(start: start, minutes: guess, tail: tail)
                .plainMinutes(start: start, mixedAt: mixedAt, home: home, offsets: offsets, fraction: fraction, coldStart: coldStart)
            if next == guess { return guess }
            if abs(next - guess) <= 15 { return Swift.max(next, guess) }
            guess = next
        }
        return guess
    }

    /// La misma fermentación con la masa fuera del horno los últimos `tail` minutos de `minutes`.
    func settled(start: Instant, minutes: Int, tail: Int) -> Fermentation {
        var copy = self
        copy.ambientFrom = start.adding(minutes: Swift.max(0, minutes - tail))
        return copy
    }

    private func plainMinutes(start: Instant, mixedAt: Instant, home: Home, offsets: UTCOffsets, fraction: Double, coldStart: Bool) throws -> Int {
        guard fraction.isFinite, fraction >= 0 else { throw PlanFailure.invalidOptions }
        let full: Double
        if let fixedMinutes {
            full = Double(fixedMinutes)
        } else {
            // Lo que el modelo rechaza por entrada inválida no es una fermentación larga.
            guard inoculum.isFinite, inoculum > 0, hydration.isFinite, factor.isFinite, factor > 0, scale.isFinite, scale > 0
            else { throw PlanFailure.invalidInput }
            guard let model = FermentationModel.duration(
                process, inoculum: inoculum, hydration: hydration, start: start,
                temperature: temperature(mixedAt: mixedAt, home: home, offsets: offsets), factor: factor,
                coldStartDays: coldStart ? coldStartDays : nil
            ) else { throw PlanFailure.fermentationTooLong }
            full = Double(model) * scale
        }
        return Int((full * fraction).rounded(.up))
    }

    /// Media de la temperatura en pasos de 15 min sobre `minutes` minutos desde `start`.
    func meanCelsius(start: Instant, minutes: Int, mixedAt: Instant, home: Home, offsets: UTCOffsets) -> Double {
        let temperature = temperature(mixedAt: mixedAt, home: home, offsets: offsets)
        let samples = Swift.max(1, (minutes + 14) / 15)
        var sum = 0.0
        for sample in 0..<samples { sum += temperature(start.adding(minutes: sample * 15)) }
        return sum / Double(samples)
    }
}
