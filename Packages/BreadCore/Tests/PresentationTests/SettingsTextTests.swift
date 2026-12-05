import Presentation
import Testing

@Suite("Textos de los ajustes")
struct SettingsTextTests {
    @Test("los moldes: «2 × 20 cm», uno solo «1 × 20 cm» y sin moldes «Ninguno»")
    func molds() {
        #expect(SettingsText.molds(count: 2, centimeters: 20) == "2 × 20 cm")
        #expect(SettingsText.molds(count: 1, centimeters: 18) == "1 × 18 cm")
        #expect(SettingsText.molds(count: 0, centimeters: 20) == "Ninguno")
    }

    @Test("el tamaño de los moldes: «20 cm»")
    func centimeters() {
        #expect(SettingsText.centimeters(20) == "20 cm")
    }

    @Test("las secciones y filas, las de la maqueta")
    func labels() {
        #expect(SettingsText.gapsSection == "Cuándo no puedo actuar")
        #expect(SettingsText.addGap == "Añadir hueco")
        #expect(SettingsText.ovenLight == "Horno apagado con la luz")
        #expect(SettingsText.loose == "Panes sueltos a la vez")
        #expect(SettingsText.pots == "Ollas de hierro")
        #expect(SettingsText.molds == "Moldes")
    }
}
