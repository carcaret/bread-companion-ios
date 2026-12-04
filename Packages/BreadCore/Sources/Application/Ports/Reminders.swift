import Domain

/// Un aviso en el iPhone: a esa hora, ese título y ese texto.
public struct Reminder: Sendable, Equatable {
    /// Identifica el aviso: el mismo id sustituye al anterior.
    public let id: String
    public let at: Instant
    public let title: String
    public let body: String

    public init(id: String, at: Instant, title: String, body: String) {
        self.id = id
        self.at = at
        self.title = title
        self.body = body
    }
}

/// Puerto de los avisos: los de la horneada se sustituyen todos de una vez (tras empezar, marcar un
/// paso o replanificar), para que no quede ninguno con una hora vieja.
@MainActor
public protocol Reminders: AnyObject {
    /// Quita los avisos programados y deja solo estos.
    func replace(with reminders: [Reminder]) async
}
