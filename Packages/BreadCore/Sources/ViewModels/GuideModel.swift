import Application
import Domain
import Observation

/// «Guía»: las entradas agrupadas por sección, en el orden de la guía.
@MainActor
@Observable
public final class GuideModel {
    public struct Section: Equatable, Sendable, Identifiable {
        public let title: String
        public let entries: [GuideEntry]

        public var id: String { title }
    }

    private let app: AppModel

    public init(app: AppModel) {
        self.app = app
    }

    /// Una sección por cada una que aparece en la guía, en el orden en que aparece por primera vez.
    public var sections: [Section] {
        var titles: [String] = []
        for entry in app.guide where !titles.contains(entry.section) { titles.append(entry.section) }
        return titles.map { title in Section(title: title, entries: app.guide.filter { $0.section == title }) }
    }

    /// La entrada con ese id (un paso del plan enlaza a ella); `nil` si no está.
    public func entry(id: String) -> GuideEntry? {
        app.guide.first { $0.id == id }
    }
}
