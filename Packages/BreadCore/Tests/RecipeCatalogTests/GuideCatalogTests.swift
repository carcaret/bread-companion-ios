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

    @Test("«Masa pasada» dice que se responda «Se ha pasado» y que la app ajusta sola, sin invitar a cambiar el plan")
    func overdoneFollowsThePlan() throws {
        let entry = try #require(try GuideCatalog.all().first { $0.id == "masa-pasada" })
        #expect(entry.body.contains("«Se ha pasado»"))
        #expect(entry.body.contains("la app"))
        #expect(!entry.body.contains("pliegues"))
        #expect(!entry.body.contains("más corta"))
    }

    @Test("«El horno» cuenta los tres recipientes (suelto con vapor, olla y molde), sus tiempos, las tandas y el precalentado, sin citar el taller")
    func ovenEntryTellsTheVessels() throws {
        let entry = try #require(try GuideCatalog.all().first { $0.id == "horno" })
        for word in ["Suelto", "vapor", "olla", "tapa", "molde", "10 minutos a 250 °C", "30 a 200 °C", "centeno", "70 minutos", "98 °C",
                     "suena hueco", "tandas", "nevera", "encimera"] {
            #expect(entry.body.contains(word), "«El horno» no dice «\(word)»")
        }
        #expect(!entry.body.contains("se hornea en olla de hierro"), "el trigo ya no va siempre en olla")
        // Los tiempos de horno no salen de las hojas del taller (son del usuario y de la conversación de la broa).
        #expect(!entry.body.contains("Taller"))
        #expect(!entry.body.contains("propuesta"))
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
