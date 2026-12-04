import Application
import Domain
import Observation
import Presentation

/// «Masas madre»: cuánta hay de cada una y cuándo se refrescó. Se pueden añadir, corregir y borrar
/// (salvo la de la horneada en curso).
@MainActor
@Observable
public final class StartersModel {
    public struct Row: Equatable, Sendable, Identifiable {
        public let id: String
        public let title: String
        /// «15 g en la nevera · refrescada el 23 sept».
        public let detail: String

        public init(id: String, title: String, detail: String) {
            self.id = id
            self.title = title
            self.detail = detail
        }
    }

    /// Los tipos de masa madre que se pueden añadir.
    public let kinds: [FermentKind] = [.wheatStarter, .ryeStarter]

    private let app: AppModel

    public init(app: AppModel) {
        self.app = app
    }

    public var rows: [Row] {
        let starters = app.data.starters
        return starters.map { Row(id: $0.id, title: StarterText.name($0, among: starters), detail: StarterText.line($0)) }
    }

    /// La masa madre con ese id, para corregirla.
    public func starter(id: String) -> StarterState? {
        app.data.starters.first { $0.id == id }
    }

    /// Añade una masa madre y devuelve su id; `nil` si el tipo no es masa madre o no se ha podido
    /// añadir (los datos no se leyeron).
    @discardableResult
    public func add(kind: FermentKind, grams: Double, lastRefreshed: LocalDate) async -> String? {
        guard kind.isStarter else { return nil }
        var id: String?
        await app.update { id = $0.addStarter(kind: kind, grams: grams, lastRefreshed: lastRefreshed) }
        return id.flatMap { id in app.data.starters.contains { $0.id == id } ? id : nil }
    }

    /// Corrige cuánta hay y cuándo se refrescó.
    public func edit(id: String, grams: Double, lastRefreshed: LocalDate) async {
        guard starter(id: id) != nil else { return }
        await app.update { data in
            guard let index = data.starters.firstIndex(where: { $0.id == id }) else { return }
            data.starters[index].grams = grams
            data.starters[index].lastRefreshed = lastRefreshed
        }
    }

    /// Borra una masa madre. `false` (y no la borra) si es la de la horneada en curso, no existe o
    /// no se ha podido borrar.
    public func delete(id: String) async -> Bool {
        var check = app.data
        guard check.removeStarter(id: id) else { return false }
        await app.update { _ = $0.removeStarter(id: id) }
        return !app.data.starters.contains { $0.id == id }
    }
}
