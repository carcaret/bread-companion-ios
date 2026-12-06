/// Por qué no hay plan con esas opciones.
enum PlanFailure: Error, Equatable {
    /// Opciones o entrada que la receta o el equipo no admiten.
    case invalidOptions
    /// El tarro no tiene la masa madre que piden los refrescos.
    case notEnoughStarter
    /// Las partes traen más harina o más agua que la masa entera.
    case negativeGrams
    /// Una fermentación pasa de 48 h.
    case fermentationTooLong
    /// Una fermentación con inóculo, hidratación o factor no finitos o ≤ 0 (el modelo no la mide).
    case invalidInput
}
