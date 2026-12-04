import Domain
import Testing
@testable import RecipeCatalog

@Suite("GuideCatalog")
struct GuideCatalogTests {
    @Test("la guía carga y no repite ids")
    func loadsWithoutRepeats() throws {
        let entries = try GuideCatalog.all()
        #expect(!entries.isEmpty)
        #expect(Set(entries.map(\.id)).count == entries.count)
        for entry in entries {
            #expect(!entry.title.isEmpty && !entry.body.isEmpty, "«\(entry.id)» sin título o sin texto")
        }
    }

    @Test("trae las tres secciones y las entradas mínimas")
    func sectionsAndMinimumEntries() throws {
        let entries = try GuideCatalog.all()
        #expect(Set(entries.map(\.section)) == ["Términos", "Ideas", "Después del horno"])
        let terms = ["agua-templada", "pico-masa-madre", "refresco", "escaldado", "trabajar-en-el-bol"]
        let ideas = ["porcentaje-del-panadero", "temperatura-tiempo-fermento", "masa-madre", "centeno-acidez", "masa-pasada"]
        for id in terms { #expect(entries.first { $0.id == id }?.section == "Términos", "falta el término \(id)") }
        for id in ideas { #expect(entries.first { $0.id == id }?.section == "Ideas", "falta la idea \(id)") }
        #expect(entries.first { $0.id == "conservacion" }?.section == "Después del horno")
    }

    @Test("las entradas que salen de las hojas citan la fuente")
    func sourcesAreCited() throws {
        let source = "Fuente: Taller de masas y métodos, Ibán Yarza"
        let entries = try GuideCatalog.all()
        let cited = entries.filter { $0.body.contains("Fuente:") }
        #expect(!cited.isEmpty)
        for entry in cited { #expect(entry.body.hasSuffix(source), "«\(entry.id)» cita mal la fuente") }
    }
}
