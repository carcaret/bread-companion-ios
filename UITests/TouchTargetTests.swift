import XCTest

/// Las zonas de toque miden al menos 44 × 44 pt, como pide Apple, y no se montan unas con otras:
/// con las manos en la masa es donde más se falla. Se mide cada botón que se puede tocar en «Hoy»,
/// en sus hojas y en cada paso de «Nuevo plan».
final class TouchTargetTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// «Hoy» con la demo: arriba, con un paso desplegado y abajo; la hoja del control y la de los
    /// cambios. La de «Terminar» no se abre en la demo (ni es la hora ni están hechos los pasos): sus
    /// botones son los de la barra del sistema.
    @MainActor
    func testLosBotonesDeHoyYDeSusHojasMiden44() {
        let app = XCUIApplication.launchDemo()
        let refresh = app.buttons[AccessibilityID.todayStep("refresh-1")]
        XCTAssertTrue(refresh.appears(timeout: 20), app.debugDescription)
        app.assertTouchTargets("Hoy")

        refresh.tap()
        XCTAssertTrue(app.buttons[AccessibilityID.todayGuide("refresh-1")].appears(timeout: 5), app.debugDescription)
        app.assertTouchTargets("Hoy, con un paso desplegado")

        let look = app.buttons[AccessibilityID.todayLook]
        app.scrollTo(look)
        look.tap()
        let notYet = app.buttons[AccessibilityID.controlAnswer("notYet")]
        XCTAssertTrue(notYet.appears(timeout: 10), app.debugDescription)
        app.assertTouchTargets("la hoja del control")

        notYet.tap()
        let ok = app.buttons[AccessibilityID.changesOK]
        XCTAssertTrue(ok.appears(timeout: 10), app.debugDescription)
        app.assertTouchTargets("la hoja de los cambios")

        ok.tap()
        XCTAssertTrue(ok.waitForNonExistence(timeout: 10))
        let copy = app.buttons[AccessibilityID.todayCopy]
        XCTAssertTrue(copy.appears(timeout: 5), app.debugDescription)
        app.scrollTo(copy)
        app.assertTouchTargets("Hoy, abajo")
    }

    /// «Hoy» sin pan y cada paso de «Nuevo plan», con un hueco solo para este plan en «¿Cuándo?».
    @MainActor
    func testLosBotonesDeNuevoPlanMiden44() {
        let app = XCUIApplication.launchDemo(.emptyData)
        let start = app.buttons[AccessibilityID.todayStartBake]
        XCTAssertTrue(start.appears(timeout: 20), app.debugDescription)
        app.assertTouchTargets("Hoy sin pan")

        start.tap()
        XCTAssertTrue(app.navigationBars["Nuevo plan"].appears(timeout: 10), app.debugDescription)
        app.assertTouchTargets("¿Qué pan?")

        app.buttons[AccessibilityID.newPlanNext("bread")].tap()
        XCTAssertTrue(app.navigationBars["Pan de trigo"].appears(timeout: 10), app.debugDescription)
        app.assertTouchTargets("el fermento")

        app.buttons[AccessibilityID.newPlanNext("ferment")].tap()
        XCTAssertTrue(app.navigationBars["¿Cuándo?"].appears(timeout: 10), app.debugDescription)
        app.assertTouchTargets("¿Cuándo?")
        let addGap = app.buttons[AccessibilityID.newPlanAddGap]
        app.scrollTo(addGap)
        addGap.tap()
        let remove = app.buttons[AccessibilityID.newPlanRemoveGap]
        XCTAssertTrue(remove.appears(timeout: 5), app.debugDescription)
        app.scrollTo(remove)
        app.assertTouchTargets("¿Cuándo?, con un hueco para este plan")

        app.buttons[AccessibilityID.newPlanNext("when")].tap()
        XCTAssertTrue(app.navigationBars["Tu plan"].appears(timeout: 10), app.debugDescription)
        app.assertTouchTargets("Tu plan")
    }
}

extension XCUIApplication {
    /// Los botones que se pueden tocar ahora mismo (los de debajo de una hoja no), sin los de la
    /// barra de pestañas: es del sistema, y en iOS 26 sus botones se solapan a propósito (la
    /// pestaña elegida crece sobre las de al lado). Tampoco los de la lista que, al desplazarla,
    /// quedan en parte debajo de la barra de navegación: los toques ahí son de la barra.
    @MainActor
    func hittableButtons() -> [XCUIElement] {
        let tabBar = tabBars.firstMatch
        let tabBarFrame = tabBar.exists ? tabBar.frame : .null
        let bars = navigationBars.allElementsBoundByIndex.filter(\.exists).map(\.frame)
        return buttons.allElementsBoundByIndex.filter { button in
            guard button.exists, button.isHittable, !tabBarFrame.contains(button.frame) else { return false }
            let frame = button.frame
            return !bars.contains { $0.intersects(frame) && !$0.contains(frame) }
        }
    }

    /// Cada botón de la app que se puede tocar mide 44 × 44 pt como poco, y ningún botón se monta con
    /// otro. Los de la app son los que llevan un identificador de `AccessibilityID` (todos con un
    /// guion) fuera de la barra de navegación; los del sistema (los `Stepper`, los selectores de fecha
    /// y de «Listo a las», los de la barra como «Cancelar» y «‹», el tirador de la hoja) se ven más
    /// pequeños que su zona de toque, que pone iOS: de ellos solo se mira que no se monten. Un
    /// selector de fecha y hora contiene sus dos botones (el día y la hora): estar dentro no es
    /// montarse, ni pasar por debajo de un botón que flota sobre lo que se desplaza (el de abajo de
    /// cada paso de «Nuevo plan», «Vale» de los cambios).
    @MainActor
    func assertTouchTargets(_ screen: String, file: StaticString = #filePath, line: UInt = #line) {
        let buttons = hittableButtons()
        XCTAssertFalse(buttons.isEmpty, "En \(screen) no hay botones", file: file, line: line)
        let bars = navigationBars.allElementsBoundByIndex.filter(\.exists).map(\.frame)
        let targets = buttons.map { button in
            let frame = button.frame
            let isOwn = button.identifier.contains("-") && !bars.contains { $0.contains(frame) }
            return (name: button.identifier.isEmpty ? button.label : button.identifier, frame: frame, isOwn: isOwn)
        }
        // Con la pantalla desplazada, un alto de 44 sale a veces como 43,99999.
        let minimum = 44 - 0.01
        for target in targets where target.isOwn {
            XCTAssertGreaterThanOrEqual(target.frame.height, minimum, "En \(screen), «\(target.name)» mide \(target.frame.height) pt de alto",
                                        file: file, line: line)
            XCTAssertGreaterThanOrEqual(target.frame.width, minimum, "En \(screen), «\(target.name)» mide \(target.frame.width) pt de ancho",
                                        file: file, line: line)
        }
        let floating: Set<String> = [AccessibilityID.newPlanNext("bread"), AccessibilityID.newPlanNext("ferment"),
                                     AccessibilityID.newPlanNext("when"), AccessibilityID.newPlanBegin, AccessibilityID.changesOK]
        for (index, target) in targets.enumerated() {
            for other in targets[(index + 1)...] where !target.frame.contains(other.frame) && !other.frame.contains(target.frame)
                && !floating.contains(target.name) && !floating.contains(other.name) {
                let overlap = target.frame.intersection(other.frame)
                XCTAssertFalse(!overlap.isNull && overlap.width > 0.5 && overlap.height > 0.5,
                               "En \(screen), «\(target.name)» se monta con «\(other.name)»", file: file, line: line)
            }
        }
    }
}
