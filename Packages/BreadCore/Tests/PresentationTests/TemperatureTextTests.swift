import Presentation
import Testing

@Suite("Temperaturas medidas")
struct TemperatureTextTests {
    @Test("con una cifra decimal y coma, sin decimal si es redonda")
    func measured() {
        #expect(TemperatureText.measured(26.44) == "26,4 °C")
        #expect(TemperatureText.measured(26.46) == "26,5 °C")
        #expect(TemperatureText.measured(27) == "27 °C")
        #expect(TemperatureText.measured(26.96) == "27 °C")
        #expect(TemperatureText.measured(-1.5) == "-1,5 °C")
        #expect(TemperatureText.measured(0.04) == "0 °C")
    }
}
