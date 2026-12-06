/// Una espera de fermentación: qué proceso, con qué masa, dónde y a qué velocidad.
///
/// La masa empieza a `initialCelsius` en `initialAt` (al mezclarla, o al acabar la espera anterior) y
/// desde ahí se acerca a la temperatura del sitio en que está con la inercia de su peso
/// (`DoughTemperature`): no salta de golpe al meterla en el horno con la luz o en la nevera, ni al
/// sacarla.
struct Fermentation {
    let process: FermentationProcess
    let inoculum: Double
    let hydration: Double
    let place: Place
    let initialCelsius: Double
    let initialAt: Instant
    /// Gramos de masa: su inercia térmica.
    let grams: Double
    let factor: Double
    let coldStartDays: Int?
    /// Desde cuándo está la masa en `place`; antes, a temperatura ambiente (formando, p. ej.). `nil`:
    /// desde `initialAt`.
    var placeFrom: Instant?
    /// Multiplica lo que da el modelo (0,75 con levadura de apoyo).
    var scale = 1.0
    /// Duración elegida en lugar del modelo (la fermentación final en la nevera).
    var fixedMinutes: Int?
    /// Minutos del final que la masa pasa fuera del horno con la luz, a temperatura ambiente: el
    /// precalentado (la fermentación final en el horno con la luz).
    var ambientTailMinutes: Int?
    /// Desde cuándo está la masa fuera del horno con la luz, a temperatura ambiente (lo fija la línea
    /// de tiempo: el precalentado, o «Sin horno» con la masa dentro).
    var ambientFrom: Instant?

    init(process: FermentationProcess, inoculum: Double, hydration: Double, place: Place, initialCelsius: Double,
         initialAt: Instant, grams: Double, factor: Double, coldStartDays: Int?) {
        self.process = process
        self.inoculum = inoculum
        self.hydration = hydration
        self.place = place
        self.initialCelsius = initialCelsius
        self.initialAt = initialAt
        self.grams = grams
        self.factor = factor
        self.coldStartDays = coldStartDays
    }

    var inertiaMinutes: Double { DoughTemperature.inertiaMinutes(grams: grams) }

    /// La temperatura del sitio en que está la masa en cada instante. La hora local de cada instante
    /// es la de su día según `offsets` (de noche, de 22:00 a 8:00 locales, también tras el cambio de hora).
    func surroundings(home: Home, offsets: UTCOffsets) -> (Instant) -> Double {
        let place = place
        let inFrom = placeFrom?.secondsSinceEpoch
        let outFrom = ambientFrom?.secondsSinceEpoch
        return { instant in
            let seconds = instant.secondsSinceEpoch
            let outside = inFrom.map { seconds < $0 } == true || outFrom.map { seconds >= $0 } == true
            return home.celsius(at: offsets.localize(instant), place: outside ? .ambient : place)
        }
    }

    /// La temperatura de la masa en `instant`: la inicial, acercándose al sitio en pasos de 15 min
    /// (el último, lo que falte).
    func celsius(at instant: Instant, home: Home, offsets: UTCOffsets) -> Double {
        let surroundings = surroundings(home: home, offsets: offsets)
        let step = FermentationModel.stepMinutes * 60
        let kept = DoughTemperature.keptFraction(minutes: Double(FermentationModel.stepMinutes), inertia: inertiaMinutes)
        var celsius = initialCelsius
        var at = initialAt
        while at.secondsSinceEpoch + step <= instant.secondsSinceEpoch {
            celsius = DoughTemperature.after(from: celsius, surroundings: surroundings(at), keeping: kept)
            at = Instant(secondsSinceEpoch: at.secondsSinceEpoch + step, utcOffsetSeconds: at.utcOffsetSeconds)
        }
        let rest = instant.secondsSinceEpoch - at.secondsSinceEpoch
        guard rest > 0 else { return celsius }
        return DoughTemperature.after(minutes: Double(rest) / 60, from: celsius, surroundings: surroundings(at), inertia: inertiaMinutes)
    }

    /// Minutos desde `start`: `fraction` de lo que pide el modelo (o de la duración elegida).
    /// `coldStart` dice si cuenta el arranque en frío (no, si la espera ya estaba en marcha). Con
    /// `ambientTailMinutes` y sin `ambientFrom`, los últimos minutos van a temperatura ambiente: la
    /// duración sale de ajustar a la vez cuánto dura y cuándo sale la masa (unas pocas vueltas; si
    /// oscila entre dos valores, el mayor).
    func minutes(start: Instant, home: Home, offsets: UTCOffsets, fraction: Double, coldStart: Bool) throws -> Int {
        guard let tail = ambientTailMinutes, ambientFrom == nil else {
            return try plainMinutes(start: start, home: home, offsets: offsets, fraction: fraction, coldStart: coldStart)
        }
        var guess = try plainMinutes(start: start, home: home, offsets: offsets, fraction: fraction, coldStart: coldStart)
        for _ in 0..<6 {
            let next = try settled(start: start, minutes: guess, tail: tail)
                .plainMinutes(start: start, home: home, offsets: offsets, fraction: fraction, coldStart: coldStart)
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

    private func plainMinutes(start: Instant, home: Home, offsets: UTCOffsets, fraction: Double, coldStart: Bool) throws -> Int {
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
                celsius: celsius(at: start, home: home, offsets: offsets), surroundings: surroundings(home: home, offsets: offsets),
                inertiaMinutes: inertiaMinutes, factor: factor, coldStartDays: coldStart ? coldStartDays : nil
            ) else { throw PlanFailure.fermentationTooLong }
            full = Double(model) * scale
        }
        return Int((full * fraction).rounded(.up))
    }

    /// Media de la temperatura de la masa en pasos de 15 min sobre `minutes` minutos desde `start`.
    func meanCelsius(start: Instant, minutes: Int, home: Home, offsets: UTCOffsets) -> Double {
        let surroundings = surroundings(home: home, offsets: offsets)
        let samples = Swift.max(1, (minutes + 14) / 15)
        let kept = DoughTemperature.keptFraction(minutes: 15, inertia: inertiaMinutes)
        var celsius = celsius(at: start, home: home, offsets: offsets)
        var sum = 0.0
        for sample in 0..<samples {
            sum += celsius
            celsius = DoughTemperature.after(from: celsius, surroundings: surroundings(start.adding(minutes: sample * 15)), keeping: kept)
        }
        return sum / Double(samples)
    }
}
