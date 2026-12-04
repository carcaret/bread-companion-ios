import XCTest

/// «Masas madre» (`-demo`: trigo y centeno; `-demo -sin-datos`: ninguna; vie 2 oct a las 22:55).
final class StartersTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// La lista de la demo: una fila por masa madre, con sus gramos y su último refresco.
    @MainActor
    func testLaListaDeLaDemo() {
        let app = XCUIApplication.launchDemo()
        app.openTab("Masas madre", timeout: 20)
        let wheat = app.buttons[AccessibilityID.starterRow("trigo")]
        XCTAssertTrue(wheat.appears(timeout: 5), app.debugDescription)
        XCTAssertTrue(wheat.label.contains("15 g en la nevera · refrescada el 23 sept"), wheat.label)
        XCTAssertTrue(app.buttons[AccessibilityID.starterRow("centeno")].exists, app.debugDescription)
        XCTAssertGreaterThanOrEqual(wheat.frame.height, 44)
        capture(app, "30-masas-madre")
    }

    /// «+», los gramos y «Guardar»: la masa madre nueva sale en la lista, refrescada hoy.
    @MainActor
    func testAnadirUnaMasaMadre() {
        let app = XCUIApplication.launchDemo(.emptyData)
        app.openTab("Masas madre", timeout: 20)
        addStarter(app, kind: "wheatStarter", grams: "30")
        let row = app.buttons[AccessibilityID.starterRow("trigo")]
        XCTAssertTrue(row.appears(timeout: 10), app.debugDescription)
        XCTAssertTrue(row.label.contains("Trigo"), row.label)
        XCTAssertTrue(row.label.contains("30 g en la nevera · refrescada el 2 oct"), row.label)
    }
}

extension XCTestCase {
    /// En «Masas madre»: «+», el tipo (`FermentKind.rawValue`), los gramos y «Guardar»; espera a
    /// volver a la lista.
    @MainActor
    func addStarter(_ app: XCUIApplication, kind: String, grams: String) {
        app.buttons[AccessibilityID.startersAdd].tap()
        let kindRow = app.buttons[AccessibilityID.starterKind(kind)]
        XCTAssertTrue(kindRow.appears(timeout: 10), app.debugDescription)
        kindRow.tap()
        XCTAssertTrue(kindRow.isSelected, app.debugDescription)
        let field = app.textFields[AccessibilityID.starterGrams]
        XCTAssertTrue(field.exists, app.debugDescription)
        field.tap()
        field.typeText(grams)
        let save = app.buttons[AccessibilityID.starterSave]
        XCTAssertTrue(save.isEnabled, app.debugDescription)
        save.tap()
        XCTAssertTrue(app.navigationBars["Masas madre"].appears(timeout: 10), app.debugDescription)
    }
}
