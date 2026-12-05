/// Puerto: pedir al sistema que deje terminar un trabajo aunque la app pase a segundo plano (en
/// iOS, una tarea en segundo plano): la subida pendiente al salir de la app.
public protocol BackgroundActivity: Sendable {
    func run(_ work: @escaping @Sendable () async -> Void) async
}
