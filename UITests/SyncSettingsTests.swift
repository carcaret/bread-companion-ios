import XCTest

/// La sección «Copia en GitHub» de Ajustes. La demo nunca sale del iPhone ni toca el Llavero
/// (`App/Demo/DemoSync.swift`): sin red, salvo con `-github-conflicto`, que tiene un GitHub en
/// memoria con otros datos.
final class SyncSettingsTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Sin configurar, propone el repositorio de los datos del pan y no deja guardar sin token. Al
    /// pegar uno y guardar, la demo intenta subir sus datos sin red: quedan sin subir y dice por qué.
    @MainActor
    func testConfigurarLaCopiaEnGitHub() {
        let app = XCUIApplication.launchDemo()
        app.openSettings(AccessibilityID.settingsSync)
        let save = app.buttons[AccessibilityID.syncSave]
        app.scrollTo(save)
        XCTAssertTrue(save.exists, app.debugDescription)
        let status = app.staticTexts[AccessibilityID.syncStatus]
        XCTAssertEqual(status.label, "Sin configurar")
        XCTAssertEqual(app.textFields[AccessibilityID.syncRepository].value as? String, "carcaret/bread-data")
        XCTAssertFalse(save.isEnabled, "Sin token no se guarda")
        XCTAssertFalse(app.buttons[AccessibilityID.syncNow].exists, "Sin configurar no hay nada que sincronizar")
        capture(app, "37-copia-sin-configurar")

        let token = app.secureTextFields[AccessibilityID.syncToken]
        token.tap()
        token.typeText("token_falso_demo")
        XCTAssertTrue(save.isEnabled, app.debugDescription)
        save.tap()

        XCTAssertTrue(app.staticTexts[AccessibilityID.syncStatusDetail].appears(timeout: 10), app.debugDescription)
        XCTAssertEqual(status.label, "Hay cambios sin subir")
        XCTAssertEqual(app.staticTexts[AccessibilityID.syncStatusDetail].label, "Sin conexión con GitHub.")
        XCTAssertTrue(app.buttons[AccessibilityID.syncNow].exists, app.debugDescription)
        capture(app, "38-copia-sin-red")
    }

    /// Al arrancar, lo pendiente choca con otros datos en GitHub: la fila de Ajustes y la pantalla lo
    /// dicen, y esta ofrece resolverlo. «Usar los de GitHub» los trae y deja la copia al día.
    @MainActor
    func testResolverUnConflictoConGitHub() {
        let app = XCUIApplication.launchDemo(.githubConflict)
        app.openTab("Ajustes", timeout: 20)
        // La subida que choca sale al arrancar, sin esperar a nadie.
        let row = app.buttons[AccessibilityID.settingsSync]
        let conflicted = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "Conflicto con GitHub", "Conflicto con GitHub")
        XCTAssertTrue(row.appears(timeout: 5), app.debugDescription)
        expectation(for: conflicted, evaluatedWith: row)
        waitForExpectations(timeout: 10)
        row.tap()
        // Configurada, los campos van plegados en «Conexión»: arriba, el estado y lo que se puede pedir.
        let resolve = app.buttons[AccessibilityID.syncResolve]
        XCTAssertTrue(resolve.appears(timeout: 10), app.debugDescription)
        app.scrollTo(resolve)
        XCTAssertEqual(app.staticTexts[AccessibilityID.syncStatus].label, "Conflicto con GitHub")
        capture(app, "39-copia-conflicto")

        resolve.tap()
        let alert = app.alerts["Conflicto con GitHub"]
        XCTAssertTrue(alert.appears(timeout: 5), app.debugDescription)
        XCTAssertTrue(alert.buttons["Usar los de este iPhone"].exists)
        alert.buttons["Usar los de GitHub"].tap()

        let message = app.staticTexts[AccessibilityID.syncMessage]
        XCTAssertTrue(message.appears(timeout: 10), app.debugDescription)
        XCTAssertEqual(message.label, "Datos actualizados desde GitHub.")
        XCTAssertEqual(app.staticTexts[AccessibilityID.syncStatus].label, "Al día")
        XCTAssertFalse(resolve.exists, "Sin conflicto no se ofrece resolverlo")
    }
}
