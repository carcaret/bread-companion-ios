import Domain

/// Lo que enseña la actividad en directo de la horneada (pantalla de bloqueo y Dynamic Island):
/// qué pan, a qué hora está listo y lo siguiente que hay que hacer, con su hora.
public struct BakeStatus: Sendable, Equatable {
    /// La horneada: con otra horneada, la actividad es otra.
    public let bakeID: String
    /// «Pan de trigo con masa madre de trigo».
    public let recipe: String
    public let ready: Instant
    /// El siguiente paso con manos o control («Pliegue 1», «¿Está lista la masa madre?») y su hora;
    /// `nil` si ya no queda ninguno (solo falta que termine el horno).
    public let next: String?
    public let nextAt: Instant?
    /// Los textos ya hechos (Presentation): «Listo vie 15:40» y «Pliegue 1 · 22:15» (o que solo falta
    /// el horno), y lo que sale cuando la cuenta atrás llega a cero.
    public let readyText: String
    public let nextText: String
    public let nowText: String

    public init(bakeID: String, recipe: String, ready: Instant, next: String?, nextAt: Instant?,
                readyText: String, nextText: String, nowText: String) {
        self.bakeID = bakeID
        self.recipe = recipe
        self.ready = ready
        self.next = next
        self.nextAt = nextAt
        self.readyText = readyText
        self.nextText = nextText
        self.nowText = nowText
    }
}

/// Puerto de la actividad en directo: se pone al día tras cada cambio de la horneada, como los
/// avisos. Solo la app la actualiza (sin notificaciones push: la cuenta gratuita de Apple no las da).
@MainActor
public protocol BakeActivity: AnyObject {
    /// Enseña `status`, o quita la actividad si es `nil` (no hay horneada en marcha).
    func show(_ status: BakeStatus?) async
}
