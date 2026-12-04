import XCTest

/// Lo que dice VoiceOver: cada botón tiene una etiqueta que se entiende (no vacía ni el nombre de un
/// símbolo como «chevron.right») en «Hoy», sus hojas y «Nuevo plan».
final class AccessibilityTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testLosBotonesDeHoyYDeSusHojasTienenEtiqueta() {
        let app = XCUIApplication.launchDemo()
        let refresh = app.buttons[AccessibilityID.todayStep("refresh-1")]
        XCTAssertTrue(refresh.appears(timeout: 20), app.debugDescription)
        // La cabecera de un paso dice la hora y qué es; su valor, en qué punto está.
        XCTAssertTrue(refresh.label.hasPrefix("11:00"), refresh.label)
        XCTAssertTrue(refresh.label.contains("Refrescar la masa madre"), refresh.label)
        app.assertButtonLabels("Hoy")

        refresh.tap()
        XCTAssertTrue(app.buttons[AccessibilityID.todayGuide("refresh-1")].appears(timeout: 5), app.debugDescription)
        XCTAssertEqual(app.buttons[AccessibilityID.todayWhy("refresh-1")].label, "¿Por qué?")
        XCTAssertEqual(app.buttons[AccessibilityID.todayGuide("refresh-1")].label, "Ver en la guía")
        app.assertButtonLabels("Hoy, con un paso desplegado")

        let look = app.buttons[AccessibilityID.todayLook]
        app.scrollTo(look)
        XCTAssertEqual(look.label, "Mirar")
        look.tap()
        let notYet = app.buttons[AccessibilityID.controlAnswer("notYet")]
        XCTAssertTrue(notYet.appears(timeout: 10), app.debugDescription)
        XCTAssertEqual(app.buttons[AccessibilityID.controlAnswer("ready")].label, "Sí")
        XCTAssertEqual(notYet.label, "Todavía no")
        XCTAssertEqual(app.buttons[AccessibilityID.controlAnswer("overdone")].label, "Se ha pasado, hundida o arrugada")
        app.assertButtonLabels("la hoja del control")

        notYet.tap()
        let ok = app.buttons[AccessibilityID.changesOK]
        XCTAssertTrue(ok.appears(timeout: 10), app.debugDescription)
        XCTAssertEqual(ok.label, "Vale")
        app.assertButtonLabels("la hoja de los cambios")
    }

    /// Las respuestas del control, con relleno morado y letra blanca, se leen también en oscuro
    /// (antes, con el fondo claro del morado, se veían pálidas). La captura es para mirarla.
    @MainActor
    func testElControlEnOscuro() {
        XCUIDevice.shared.appearance = .dark
        // Aunque falle: los tests que vienen detrás, en claro.
        addTeardownBlock { @MainActor in XCUIDevice.shared.appearance = .light }
        let app = XCUIApplication.launchDemo()
        let look = app.buttons[AccessibilityID.todayLook]
        XCTAssertTrue(look.appears(timeout: 20), app.debugDescription)
        look.tap()
        let ready = app.buttons[AccessibilityID.controlAnswer("ready")]
        XCTAssertTrue(ready.appears(timeout: 10), app.debugDescription)
        Thread.sleep(forTimeInterval: 1)
        capture(app, "14-control-oscuro")
    }

    @MainActor
    func testLosBotonesDeNuevoPlanTienenEtiqueta() {
        let app = XCUIApplication.launchDemo(.emptyData)
        let start = app.buttons[AccessibilityID.todayStartBake]
        XCTAssertTrue(start.appears(timeout: 20), app.debugDescription)
        XCTAssertEqual(start.label, "Empezar un pan")
        start.tap()
        XCTAssertTrue(app.navigationBars["Nuevo plan"].appears(timeout: 10), app.debugDescription)
        // Una receta dice su nombre; la elegida, además, que lo está.
        let wheat = app.buttons[AccessibilityID.newPlanRecipe("wheat")]
        XCTAssertTrue(wheat.label.hasPrefix("Pan de trigo"), wheat.label)
        XCTAssertTrue(wheat.isSelected)
        app.assertButtonLabels("¿Qué pan?")

        app.buttons[AccessibilityID.newPlanNext("bread")].tap()
        XCTAssertTrue(app.navigationBars["Pan de trigo"].appears(timeout: 10), app.debugDescription)
        app.assertButtonLabels("el fermento")

        app.buttons[AccessibilityID.newPlanNext("ferment")].tap()
        XCTAssertTrue(app.navigationBars["¿Cuándo?"].appears(timeout: 10), app.debugDescription)
        app.assertButtonLabels("¿Cuándo?")

        app.buttons[AccessibilityID.newPlanNext("when")].tap()
        XCTAssertTrue(app.navigationBars["Tu plan"].appears(timeout: 10), app.debugDescription)
        app.assertButtonLabels("Tu plan")
    }
}

extension XCUIApplication {
    /// Cada botón que se puede tocar tiene etiqueta, y no es el nombre de un símbolo.
    @MainActor
    func assertButtonLabels(_ screen: String, file: StaticString = #filePath, line: UInt = #line) {
        let buttons = hittableButtons()
        XCTAssertFalse(buttons.isEmpty, "En \(screen) no hay botones", file: file, line: line)
        let symbolName = try? NSRegularExpression(pattern: "[a-z]+\\.[a-z]+")
        for button in buttons {
            let label = button.label
            let name = button.identifier.isEmpty ? "(sin identificador)" : button.identifier
            XCTAssertFalse(label.trimmingCharacters(in: .whitespaces).isEmpty,
                           "En \(screen), el botón \(name) no tiene etiqueta", file: file, line: line)
            let range = NSRange(label.startIndex..., in: label)
            XCTAssertNil(symbolName?.firstMatch(in: label, range: range),
                         "En \(screen), el botón \(name) dice «\(label)»", file: file, line: line)
        }
    }
}
