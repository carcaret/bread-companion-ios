/// Lo que marcaba el termómetro a una hora.
public struct TemperatureReading: Sendable, Equatable {
    public let at: Instant
    public let celsius: Double

    public init(at: Instant, celsius: Double) {
        self.at = at
        self.celsius = celsius
    }
}

/// El rato que pasa en el horno con la luz lo de una espera que va a él (un refresco del día, el
/// bloque o la fermentación final): desde que entra hasta que sale; `until` es `nil` mientras sigue
/// dentro.
public struct OvenLightStay: Sendable, Equatable {
    public let stepID: StepID
    public let from: Instant
    public let until: Instant?

    public init(stepID: StepID, from: Instant, until: Instant?) {
        self.stepID = stepID
        self.from = from
        self.until = until
    }

    /// La temperatura media del horno durante la estancia, con cada lectura pesando lo que duró
    /// (el termómetro solo manda una lectura cuando cambia): la de antes de entrar cuenta desde
    /// `from`, y la última, hasta `until`. `nil` si sigue dentro o no hay ninguna lectura de ese rato.
    public func meanCelsius(_ readings: [TemperatureReading]) -> Double? {
        // Por segundos: las lecturas llegan en UTC y la horneada, con la diferencia del iPhone.
        guard let until, until.secondsSinceEpoch > from.secondsSinceEpoch else { return nil }
        let sorted = readings.sorted { $0.at.secondsSinceEpoch < $1.at.secondsSinceEpoch }
        // Lo que marcaba al entrar (la última de antes o justo entonces) y lo que cambió dentro.
        let before = sorted.last { $0.at.secondsSinceEpoch <= from.secondsSinceEpoch }
        let inside = sorted.filter { (from.secondsSinceEpoch + 1..<until.secondsSinceEpoch).contains($0.at.secondsSinceEpoch) }
        var points = inside.map { (at: $0.at, celsius: $0.celsius) }
        if let before { points.insert((from, before.celsius), at: 0) }
        guard let first = points.first else { return nil }
        var weighted = 0.0
        for (index, point) in points.enumerated() {
            let end = index + 1 < points.count ? points[index + 1].at : until
            weighted += point.celsius * Double(end.secondsSinceEpoch - point.at.secondsSinceEpoch)
        }
        let seconds = until.secondsSinceEpoch - first.at.secondsSinceEpoch
        return seconds > 0 ? weighted / Double(seconds) : first.celsius
    }
}

extension BakeEngine {
    /// Cuándo ha estado en el horno con la luz cada espera que va a él, en el orden del plan, desde
    /// que entra:
    /// - Un refresco, al marcarlo (se mezcla y se mete).
    /// - El bloque y la fermentación final, al hacer todo lo de antes con manos o control (amasar,
    ///   formar): desde el último que se marcó; si no hay ninguno, desde su hora.
    /// - Una que entró con la masa ya esperando fuera («Al horno con luz»), desde entonces.
    ///
    /// Sale con «Sin horno» o al hacer cualquier paso de detrás que no sea un pliegue (los pliegues
    /// van dentro del bloque): responder que está lista, formar, sacarla a la encimera para
    /// precalentar. Las que aún no han entrado no salen.
    public static func ovenLightStays(_ bake: Bake) -> [OvenLightStay] {
        let steps = bake.plan.steps
        return steps.indices.compactMap { index -> OvenLightStay? in
            let step = steps[index]
            guard step.place == .ovenLight, OvenLightUse(step.action) != nil else { return nil }
            let from: Instant
            if step.kind == .hands {
                guard let marked = bake.done[step.id] else { return nil }
                from = marked
            } else {
                let before = steps[..<index]
                guard before.allSatisfy({ ($0.kind != .hands && $0.kind != .control) || bake.done[$0.id] != nil }) else { return nil }
                from = before.compactMap { bake.done[$0.id] }.max() ?? step.start
            }
            let next = steps[(index + 1)...].filter { later in
                if case .fold = later.action { return false }
                return true
            }.compactMap { bake.done[$0.id] }.min()
            let until = [bake.ovenLightOut[step.id], next].compactMap { $0 }.min()
            return OvenLightStay(stepID: step.id, from: bake.placeFrom[step.id] ?? from, until: until)
        }
    }

    /// A cuántos grados hay que tener el horno con la luz ahora: la temperatura de la petición
    /// mientras haya algo dentro (`ovenLightStays`); `nil` si no hay nada dentro o no hay horneada.
    public static func ovenLightTarget(_ bake: Bake?) -> Double? {
        guard let bake, ovenLightStays(bake).contains(where: { $0.until == nil }) else { return nil }
        return bake.request.home.ovenLight
    }
}
