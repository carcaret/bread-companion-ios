import Adapters
import Foundation
import Testing

@Suite("El sha de git de un fichero")
struct GitBlobTests {
    // Calculados con `git hash-object`. Las longitudes, alrededor del final de un bloque de 64 bytes
    // (con los 8 de «blob 47\0»), donde cambia el relleno.
    @Test("el mismo que da git", arguments: [
        ("", "e69de29bb2d1d6434b8b29ae775ad8c2e48c5391"),
        ("hola\n", "5c1b14949828006ed75a3e8858957f86a2f7e2eb"),
        (String(repeating: "a", count: 47), "5e3bf7e629b4908cce461530c17a64365cb47303"),
        (String(repeating: "a", count: 48), "12d42395b020f44bb7710113b31f688d0ebeda7c"),
        (String(repeating: "a", count: 55), "d1985ddc2983785702b9a90effd5aff2f7cfdca4"),
        (String(repeating: "a", count: 56), "1f973e890f52da1f22fa7e5620a628bc4ee74cb3"),
        (String(repeating: "a", count: 64), "71b7a71962774fa5c721e1163f935cb61a0e09e6"),
        (String(repeating: "pan", count: 50), "9cead32e956d3799daa0e69192b7a338755ed157"),
    ])
    func sha(content: String, expected: String) {
        #expect(GitBlob.sha(of: Data(content.utf8)) == expected)
    }
}
