/// Puerto de almacenamiento: dónde viven los datos del usuario entre arranques.
///
/// Se lee y se guarda todo de una vez: son unas decenas de horneadas de un solo usuario en un solo
/// aparato. Lo implementa el fichero local (`Adapters`).
public protocol BreadDataStore: Sendable {
    /// Los datos guardados, o `nil` si aún no hay nada (primer arranque). Lanza si hay algo guardado
    /// que no se puede leer: en ese caso no hay que machacarlo.
    func load() async throws -> BreadData?

    func save(_ data: BreadData) async throws
}
