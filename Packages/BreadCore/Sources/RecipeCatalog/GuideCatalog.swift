import Domain
import Foundation

/// La guía de la app (términos, ideas y qué hacer con el pan después del horno), cargada de
/// Resources/guide.json.
public enum GuideCatalog {
    public static func all() throws -> [GuideEntry] {
        guard let url = Bundle.module.url(forResource: "guide", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode([GuideEntry].self, from: Data(contentsOf: url))
    }
}
