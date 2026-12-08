import XCTest

/// La sección «Home Assistant» de Ajustes. La demo nunca sale del iPhone ni toca el Llavero
/// (`App/Demo/DemoHomeAssistant.swift`): su termómetro siempre marca 26,4 °C.
final class HomeAssistantSettingsTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Sin configurar, lo dice, propone el termómetro y el aviso de la cocina y no deja guardar sin
    /// dirección ni token. Con los dos, «Guardar y probar» enseña lo que marca el termómetro.
    @MainActor
    func testConfigurarHomeAssistant() {
        let app = XCUIApplication.launchDemo()
        app.openSettings(AccessibilityID.settingsHomeAssistant)
        let save = app.buttons[AccessibilityID.homeAssistantSave]
        app.scrollTo(save)
        XCTAssertTrue(save.exists, app.debugDescription)
        let status = app.staticTexts[AccessibilityID.homeAssistantStatus]
        XCTAssertEqual(status.label, "Sin configurar")
        XCTAssertEqual(app.textFields[AccessibilityID.homeAssistantThermometer].value as? String, "sensor.cocina_temperatura")
        XCTAssertEqual(app.textFields[AccessibilityID.homeAssistantAlert].value as? String, "switch.cocina_temperatura_aviso")
        XCTAssertFalse(save.isEnabled, "Sin dirección ni token no se guarda")

        let url = app.textFields[AccessibilityID.homeAssistantURL]
        url.tap()
        url.typeText("http://casa:8123")
        let token = app.secureTextFields[AccessibilityID.homeAssistantToken]
        app.scrollTo(token)
        token.tap()
        token.typeText("token_falso_demo")
        app.scrollTo(save)
        XCTAssertTrue(save.isEnabled, app.debugDescription)
        save.tap()

        XCTAssertTrue(app.staticTexts["26,4 °C"].appears(timeout: 10), app.debugDescription)
        XCTAssertEqual(status.label, "26,4 °C")
        capture(app, "91-home-assistant")
    }
}
