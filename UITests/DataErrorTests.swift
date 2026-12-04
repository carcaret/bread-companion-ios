import XCTest

/// Si los datos del iPhone no se pueden leer, la app lo dice en vez de salir vacía.
final class DataErrorTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testDatosIlegiblesLoDice() {
        let app = XCUIApplication.launchDemo(.unreadableData)
        XCTAssertTrue(app.staticTexts["No se pudieron leer los datos"].appears(timeout: 20), app.debugDescription)
        // En lugar de las pestañas.
        XCTAssertFalse(app.tabBars.buttons["Hoy"].exists)
        capture(app, "90-datos-ilegibles")
        // Reintentar con el fichero aún estropeado sigue diciéndolo.
        let retry = app.buttons[AccessibilityID.dataRetry]
        XCTAssertTrue(retry.exists)
        retry.tap()
        XCTAssertTrue(app.staticTexts["No se pudieron leer los datos"].appears(timeout: 10))
    }
}
