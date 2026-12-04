import XCTest

/// Recorre las pantallas principales y guarda una captura de cada una en el resultado de los
/// tests; el CI las publica como artefacto "capturas" (ver CLAUDE.md). Las de «Hoy» por dentro (la
/// hoja de un control, la de los cambios, sin pan) las guarda `TodayTests` al pasar por ellas.
final class ScreenshotTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Cada pestaña se abre y enseña su título.
    @MainActor
    func testPestanas() {
        let app = XCUIApplication.launchDemo()
        // Pestaña (y título de su pantalla) y nombre de la captura.
        let tabs = [("Hoy", "01-hoy"), ("Masas madre", "02-masas-madre"), ("Historial", "03-historial"),
                    ("Guía", "04-guia"), ("Ajustes", "05-ajustes")]
        for (tab, name) in tabs {
            app.openTab(tab)
            capture(app, name)
        }
    }
}
