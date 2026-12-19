/// De qué salen los minutos de una espera de fermentación (lo que enseña «¿Por qué?»): lo que dura a
/// 21 °C, lo que cambia lo aprendido de la masa madre o la levadura, el arranque en frío al salir de
/// la nevera, la levadura de apoyo y, lo que queda, la temperatura de verdad (la de la casa, el
/// horno con la luz o la nevera hora a hora). Sale del mismo cálculo que el plan
/// (`FermentationModel`) y suma exactamente sus minutos.
public struct WaitBreakdown: Codable, Sendable, Equatable {
    /// A 21 °C constantes, sin lo aprendido (factor 1), sin arranque en frío ni levadura de apoyo.
    public let referenceMinutes: Int
    /// El factor aprendido con el que se calculó.
    public let factor: Double
    /// Lo que suma (o resta) lo aprendido: la referencia × (factor − 1).
    public let learnedMinutes: Int
    /// Días en la nevera si la espera arranca en frío (el primer refresco); `nil` si no.
    public let coldStartDays: Int?
    /// Lo que suma el arranque en frío (0 sin él).
    public let coldStartMinutes: Int
    /// Lo que quita la levadura de apoyo (0 sin ella; negativo con ella).
    public let boostMinutes: Int
    /// Lo que suma (o quita) estar a otra temperatura que 21 °C: lo que queda.
    public internal(set) var temperatureMinutes: Int
    /// La temperatura media de la masa en la espera.
    public let meanCelsius: Double

    /// Todo junto: los minutos de la espera.
    public var totalMinutes: Int { referenceMinutes + learnedMinutes + coldStartMinutes + boostMinutes + temperatureMinutes }

    /// El mismo desglose para una espera que ha pasado a durar `minutes` (la masa salió del horno con
    /// la luz a mitad): la diferencia va a la temperatura.
    func adjusted(toTotal minutes: Int) -> WaitBreakdown {
        var copy = self
        copy.temperatureMinutes += minutes - totalMinutes
        return copy
    }
}
