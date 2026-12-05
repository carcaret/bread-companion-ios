import Domain
import RecipeCatalog
import Testing

// Ayudas comunes de los tests del constructor y del planificador.

/// Una receta del catálogo por su id.
func recipe(_ id: String) throws -> Recipe {
    try #require(try RecipeCatalog.all().first { $0.id == id })
}

/// El recipiente fijo de antes de poder elegirlo: la olla del trigo y el molde de 20 cm del centeno.
/// Los tests escritos entonces lo siguen usando.
func classicVessel(_ recipe: Recipe) -> Vessel {
    recipe.id == "rye" ? .mold(cm: 20) : .pot
}

/// Un instante a esa hora local con esa diferencia con UTC.
func instant(_ date: LocalDate, _ hour: Int, _ minute: Int = 0, offset: Int) throws -> Instant {
    try #require(Instant(date, hour: hour, minute: minute, utcOffsetSeconds: offset))
}

/// Todos los días de la semana (1 = lunes … 7 = domingo).
let everyDay: Set<Int> = [1, 2, 3, 4, 5, 6, 7]
