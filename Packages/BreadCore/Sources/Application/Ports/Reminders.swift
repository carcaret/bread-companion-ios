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

/// Cómo llegan los avisos al iPhone.
public enum ReminderDelivery: Sendable, Equatable {
    /// Como alarmas: suenan también con el iPhone en silencio.
    case alarms
    /// Como notificaciones (sin permiso para las alarmas, o al fallar al programarlas): con el
    /// iPhone en silencio no suenan.
    case notifications
    /// Sin permiso para nada: no llegan.
    case off
}

/// Puerto de los avisos: los de la horneada se sustituyen todos de una vez (tras empezar, marcar un
/// paso o replanificar), para que no quede ninguno con una hora vieja.
@MainActor
public protocol Reminders: AnyObject {
    /// Deja programados solo estos avisos y quita los demás.
    func replace(with reminders: [Reminder]) async
    /// Cómo llegan ahora; `nil` si aún no se sabe (todavía no se ha pedido permiso).
    func delivery() async -> ReminderDelivery?
}
