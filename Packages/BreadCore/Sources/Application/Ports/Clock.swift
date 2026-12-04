import Domain

/// Puerto del reloj: ninguna capa pregunta la hora por su cuenta, la recibe. Lo implementa el reloj
/// del iPhone con su zona horaria.
public protocol Clock: Sendable {
    /// Ahora, con la diferencia con UTC que tiene el iPhone.
    func now() -> Instant

    /// La diferencia con UTC de cada día desde `from` durante `days` días (los cambios de hora de la
    /// zona del iPhone), para el planificador.
    func utcOffsets(from: LocalDate, days: Int) -> UTCOffsets
}
