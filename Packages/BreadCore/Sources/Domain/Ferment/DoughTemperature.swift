/// La temperatura de la masa: no salta a la del sitio, se acerca poco a poco (ley de enfriamiento de
/// Newton): cada minuto recorre una parte fija de la diferencia que queda, así que va deprisa al
/// principio y despacio al final. Vale al mezclar (la masa sale a la temperatura del agua), al
/// meterla o sacarla del horno con la luz y al meterla en la nevera.
enum DoughTemperature {
    /// La inercia de 1 kg de masa: los minutos en que recorre el 63 % de la diferencia con el sitio.
    /// Es una estimación, no una medida: calor específico de la masa ≈ 2,8 kJ/(kg·K), convección
    /// natural ≈ 8 W/(m²·K) y unos 0,045 m² de superficie para 1 kg (m · c / (h · A) ≈ 2 h).
    static let referenceInertiaMinutes = 120.0
    static let referenceGrams = 1000.0
    /// Ni una pizca de masa cambia de temperatura de golpe.
    static let minimumInertiaMinutes = 15.0

    /// La inercia de `grams` de masa: el calor que guarda va con el peso y el que pierde, con la
    /// superficie (peso^⅔), así que crece con la raíz cúbica del peso.
    static func inertiaMinutes(grams: Double) -> Double {
        guard grams.isFinite, grams > 0 else { return minimumInertiaMinutes }
        return Swift.max(minimumInertiaMinutes, referenceInertiaMinutes * cubeRootValue(grams / referenceGrams))
    }

    /// La temperatura de la masa tras `minutes` minutos en un sitio a `surroundings`, si empezaba en
    /// `celsius`.
    static func after(minutes: Double, from celsius: Double, surroundings: Double, inertia: Double) -> Double {
        guard minutes > 0 else { return celsius }
        return after(from: celsius, surroundings: surroundings, keeping: keptFraction(minutes: minutes, inertia: inertia))
    }

    /// La parte de la diferencia con el sitio que queda tras `minutes` minutos: para pasos iguales
    /// se calcula una vez.
    static func keptFraction(minutes: Double, inertia: Double) -> Double {
        expValue(-minutes / inertia)
    }

    /// La temperatura tras un paso que conserva `kept` de la diferencia con el sitio.
    static func after(from celsius: Double, surroundings: Double, keeping kept: Double) -> Double {
        surroundings + (celsius - surroundings) * kept
    }
}
