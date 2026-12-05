import ActivityKit
import Foundation

/// La actividad en directo de una horneada, compartida por la app (que la crea y la pone al día) y la
/// extensión de widget (que la pinta). Los textos llegan hechos de `Presentation`.
struct BakeActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// «Listo vie 15:40».
        var readyText: String
        /// «Pliegue 1 · 22:15», o que solo falta el horno.
        var nextText: String
        /// La hora del siguiente paso, para la cuenta atrás; `nil` si no queda ninguno.
        var nextAt: Date?
        /// Lo que sale en lugar de la cuenta atrás cuando ya es la hora («Ahora»).
        var nowText: String
    }

    /// La horneada: con otra, la actividad es otra.
    var bakeID: String
    /// «Pan de trigo con masa madre de trigo».
    var recipe: String
}
