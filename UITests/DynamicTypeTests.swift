import XCTest

/// La letra sigue el tamaño de texto del iPhone (Dynamic Type). Con el primero de los tamaños de
/// accesibilidad (`.accessibility1`) nada se sale de la pantalla en «Hoy» ni en la hoja del control,
/// y las tres respuestas del control, que en fila no caben, van una debajo de otra.
final class DynamicTypeTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testConLetraGrandeNadaSeCortaEnHoyNiEnElControl() {
        let app = XCUIApplication.launchDemo(arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"])
        let refresh = app.buttons[AccessibilityID.todayStep("refresh-1")]
        XCTAssertTrue(refresh.appears(timeout: 20), app.debugDescription)
        capture(app, "80-letra-grande-hoy")
        app.assertInsideScreen("Hoy")
        app.assertTouchTargets("Hoy, con letra grande")

        let look = app.buttons[AccessibilityID.todayLook]
        app.scrollTo(look)
        app.assertInsideScreen("Hoy, más abajo")
        look.tap()
        let answers = ["ready", "notYet", "overdone"].map { app.buttons[AccessibilityID.controlAnswer($0)] }
        XCTAssertTrue(answers[0].appears(timeout: 10), app.debugDescription)
        capture(app, "81-letra-grande-control")
        app.assertInsideScreen("la hoja del control")

        // Una debajo de otra, cada una a lo ancho de la hoja.
        let width = app.windows.firstMatch.frame.width
        for answer in answers {
            XCTAssertGreaterThan(answer.frame.width, width / 2, "«\(answer.label)» mide \(answer.frame.width) pt de ancho")
        }
        // La hoja se abre entera: las tres respuestas se ven sin desplazarla.
        let window = app.windows.firstMatch.frame
        for answer in answers {
            XCTAssertTrue(answer.isHittable, "«\(answer.label)» no se puede tocar")
            XCTAssertLessThanOrEqual(answer.frame.maxY, window.maxY, "«\(answer.label)» se sale por abajo")
        }
        XCTAssertLessThanOrEqual(answers[0].frame.maxY, answers[1].frame.minY + 0.5)
        XCTAssertLessThanOrEqual(answers[1].frame.maxY, answers[2].frame.minY + 0.5)
        app.assertTouchTargets("la hoja del control, con letra grande")
    }
}

extension XCUIApplication {
    /// Los textos y botones que se ven no se salen de la pantalla por los lados.
    @MainActor
    func assertInsideScreen(_ screen: String, file: StaticString = #filePath, line: UInt = #line) {
        let window = windows.firstMatch.frame
        let elements = staticTexts.allElementsBoundByIndex.filter { $0.exists && $0.isHittable } + hittableButtons()
        for element in elements {
            let frame = element.frame
            XCTAssertGreaterThanOrEqual(frame.minX, window.minX - 0.5, "En \(screen), «\(element.label)» se sale por la izquierda",
                                        file: file, line: line)
            XCTAssertLessThanOrEqual(frame.maxX, window.maxX + 0.5, "En \(screen), «\(element.label)» se sale por la derecha",
                                     file: file, line: line)
        }
    }
}
