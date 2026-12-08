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

    @Test("el resumen de los huecos: el nombre de uno, cuántos si hay más, «Ninguno» sin ninguno")
    func gapsSummary() {
        #expect(SettingsText.gapsSummary(["Dormir"]) == "Dormir")
        #expect(SettingsText.gapsSummary(["Dormir", "Trabajo"]) == "2 huecos")
        #expect(SettingsText.gapsSummary([]) == "Ninguno")
    }

    @Test("el resumen de las temperaturas: casa de día y de noche, y el horno con luz")
    func temperaturesSummary() {
        #expect(SettingsText.temperaturesSummary(day: 21, night: 19, ovenLight: 27) == "21 / 19 °C · horno 27 °C")
    }

    @Test("el resumen del equipo: lo que hay, en singular o plural; sin ollas o sin moldes, no salen")
    func equipmentSummary() {
        #expect(SettingsText.equipmentSummary(loose: 2, pots: 1, molds: 2, centimeters: 20) == "2 sueltos · 1 olla · 2 moldes de 20 cm")
        #expect(SettingsText.equipmentSummary(loose: 1, pots: 2, molds: 1, centimeters: 18) == "1 suelto · 2 ollas · 1 molde de 18 cm")
        #expect(SettingsText.equipmentSummary(loose: 3, pots: 0, molds: 0, centimeters: 20) == "3 sueltos")
    }

    @Test("las secciones y filas, las de la maqueta")
    func labels() {
        #expect(SettingsText.gapsSection == "Cuándo no puedo actuar")
        #expect(SettingsText.addGap == "Añadir hueco")
        #expect(SettingsText.ovenLight == "Horno con luz")
        #expect(SettingsText.loose == "Panes sueltos a la vez")
        #expect(SettingsText.pots == "Ollas de hierro")
        #expect(SettingsText.molds == "Moldes")
    }
}
