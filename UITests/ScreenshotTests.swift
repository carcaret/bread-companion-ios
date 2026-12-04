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

    /// El historial y el detalle de la horneada de la demo; la guía y una entrada.
    @MainActor
    func testHistorialYGuia() {
        let app = XCUIApplication.launchDemo()
        app.openTab("Historial", timeout: 20)
        let bake = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'history-row-'")).firstMatch
        XCTAssertTrue(bake.appears(timeout: 5), app.debugDescription)
        XCTAssertTrue(bake.label.contains("Se aplanó al sacarla"), bake.label)
        capture(app, "31-historial")
        bake.tap()
        // En el detalle, la nota entera en su fila (en la lista va detrás de la fecha).
        XCTAssertTrue(app.staticTexts["Se aplanó al sacarla"].appears(timeout: 10), app.debugDescription)
        capture(app, "32-detalle")

        app.openTab("Guía")
        let entry = app.buttons[AccessibilityID.guideEntry("agua-templada")]
        XCTAssertTrue(entry.appears(timeout: 5), app.debugDescription)
        capture(app, "33-guia")
        entry.tap()
        XCTAssertTrue(app.navigationBars["Agua templada"].appears(timeout: 10), app.debugDescription)
        capture(app, "34-entrada")
    }
}
