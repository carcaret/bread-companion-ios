import Domain
import Foundation

/// Las recetas de la primera versión, cargadas de los JSON de Resources/.
public enum RecipeCatalog {
    private static let files = ["wheat", "rye"]

    public static func all() throws -> [Recipe] {
        let decoder = JSONDecoder()
        return try files.map { name in
            guard let url = Bundle.module.url(forResource: name, withExtension: "json") else {
                throw CocoaError(.fileNoSuchFile)
            }
            return try decoder.decode(Recipe.self, from: Data(contentsOf: url))
        }
    }
}
