import Application
import Domain
import Observation
import Presentation

/// «Historial»: las horneadas pasadas, la más reciente primero, y el detalle de cada una (su nota y
/// lo previsto frente a lo real en cada control).
@MainActor
@Observable
public final class HistoryModel {
    public struct Row: Equatable, Sendable, Identifiable {
        public let id: String
        /// El día en que quedó listo: «3 oct».
        public let date: String
        public let recipe: String
        /// La primera línea de la nota; `nil` sin nota.
        public let note: String?

        public init(id: String, date: String, recipe: String, note: String?) {
            self.id = id
            self.date = date
            self.recipe = recipe
            self.note = note
        }
    }

    public struct Detail: Equatable, Sendable {
        public let title: String
        /// «3 oct 2026 · 2 × 960 g · olla».
        public let subtitle: String
        public let note: String?
        public let controls: [HistoryText.ControlRow]
    }

    private let app: AppModel

    public init(app: AppModel) {
        self.app = app
    }

    public var rows: [Row] {
        app.data.history.map { bake in
            Row(id: bake.id, date: HistoryText.date(bake), recipe: BakeText.title(bake.request), note: HistoryText.firstLine(bake.note))
        }
    }

    public func detail(id: String) -> Detail? {
        guard let bake = app.data.history.first(where: { $0.id == id }) else { return nil }
        return Detail(title: BakeText.title(bake.request), subtitle: "\(HistoryText.fullDate(bake)) · \(BakeText.amount(bake.request))",
                      note: bake.note, controls: HistoryText.controls(bake))
    }
}
