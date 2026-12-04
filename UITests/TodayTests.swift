import UIKit
import XCTest

/// «Hoy» con la demo (`-demo`): el pan de trigo en curso con el primer refresco hecho y su control
/// «ahora» (vie 2 oct, 22:55). Lo que hace cada respuesta en la demo lo fijan los tests de
/// `DemoSeed` en Linux.
final class TodayTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// El control de la masa madre está «ahora»; «Todavía no» enseña qué ha cambiado y, tras
    /// «Vale», la lista sigue ahí.
    @MainActor
    func testControlDeAhoraTodaviaNoYCambios() {
        let app = XCUIApplication.launchDemo()
        let control = app.buttons[AccessibilityID.todayStep("control-refresh-1")]
        XCTAssertTrue(control.appears(timeout: 20), app.debugDescription)
        XCTAssertTrue(control.hasValue(prefix: "Ahora", timeout: 5), "\(String(describing: control.value))")
        XCTAssertEqual(app.staticTexts[AccessibilityID.todayStatus].label, "en hora")
        capture(app, "10-hoy")

        app.buttons[AccessibilityID.todayLook].tap()
        let notYet = app.buttons[AccessibilityID.controlAnswer("notYet")]
        XCTAssertTrue(notYet.appears(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.buttons[AccessibilityID.controlAnswer("ready")].exists)
        XCTAssertTrue(app.buttons[AccessibilityID.controlAnswer("overdone")].exists)
        capture(app, "11-control")

        notYet.tap()
        XCTAssertTrue(app.staticTexts["He cambiado el plan"].appears(timeout: 10), app.debugDescription)
        let ok = app.buttons[AccessibilityID.changesOK]
        XCTAssertTrue(ok.exists)
        capture(app, "12-cambios")

        ok.tap()
        XCTAssertTrue(ok.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons[AccessibilityID.todayStep("refresh-1")].appears(timeout: 5), app.debugDescription)
    }

    /// Tras «Sí» en el control, el paso de ahora es con manos: «Hecho» lo marca.
    @MainActor
    func testHechoMarcaElPasoConManos() {
        let app = XCUIApplication.launchDemo()
        let look = app.buttons[AccessibilityID.todayLook]
        XCTAssertTrue(look.appears(timeout: 20), app.debugDescription)
        look.tap()
        let ready = app.buttons[AccessibilityID.controlAnswer("ready")]
        XCTAssertTrue(ready.appears(timeout: 10))
        ready.tap()
        XCTAssertTrue(ready.waitForNonExistence(timeout: 10))

        let markDone = app.buttons[AccessibilityID.todayMarkDone]
        XCTAssertTrue(markDone.appears(timeout: 10), app.debugDescription)
        let now = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'today-step-' AND value BEGINSWITH 'Ahora'")).firstMatch
        XCTAssertTrue(now.exists, app.debugDescription)
        let step = app.buttons[now.identifier]
        markDone.tap()
        XCTAssertTrue(step.hasValue(prefix: "Hecho", timeout: 10), "\(String(describing: step.value))")
    }

    /// «Copiar plan para Claude» deja el plan en el portapapeles y lo dice.
    @MainActor
    func testCopiarPlanParaClaude() {
        let app = XCUIApplication.launchDemo()
        // El portapapeles con nombre de la demo: el general no se puede leer desde aquí.
        let pasteboard = UIPasteboard(name: UIPasteboard.Name(DemoPasteboard.name), create: true)
        pasteboard?.string = ""
        let copy = app.buttons[AccessibilityID.todayCopy]
        XCTAssertTrue(copy.appears(timeout: 20), app.debugDescription)
        app.scrollTo(copy)
        // En la demo aún no se puede terminar: ni es la hora de listo ni están hechos los pasos.
        XCTAssertFalse(app.buttons[AccessibilityID.todayFinish].exists)
        copy.tap()
        XCTAssertTrue(app.descendants(matching: .any)[AccessibilityID.todayCopied].appears(timeout: 5), app.debugDescription)
        let text = copiedText()
        XCTAssertTrue(text.hasPrefix("Pan de trigo con masa madre de trigo"), text)
        XCTAssertTrue(text.contains("Pendiente:"), text)
    }

    /// Lo copiado, del portapapeles con nombre de la demo (leído de nuevo, por si el proceso de la
    /// app tarda en publicarlo) o, si no, del general; si no hay nada, qué se ha visto en cada uno.
    @MainActor
    private func copiedText(timeout: TimeInterval = 5) -> String {
        let deadline = Date().addingTimeInterval(timeout)
        var seen: [String] = []
        repeat {
            let named = UIPasteboard(name: UIPasteboard.Name(DemoPasteboard.name), create: false)
            if let text = named?.string, !text.isEmpty { return text }
            if let text = UIPasteboard.general.string, !text.isEmpty { return text }
            seen = ["con nombre: \(named == nil ? "no existe" : "\(named?.changeCount ?? -1) cambios, \(named?.string ?? "nil")")",
                    "general: \(UIPasteboard.general.changeCount) cambios, \(UIPasteboard.general.hasStrings ? "con texto" : "sin texto")"]
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        } while Date() < deadline
        return "Nada copiado. " + seen.joined(separator: "; ")
    }

    /// Tocar un paso lo despliega; «Ver en la guía» abre su entrada.
    @MainActor
    func testDesplegarUnPasoYVerEnLaGuia() {
        let app = XCUIApplication.launchDemo()
        let refresh = app.buttons[AccessibilityID.todayStep("refresh-1")]
        XCTAssertTrue(refresh.appears(timeout: 20), app.debugDescription)
        XCTAssertTrue(refresh.hasValue(prefix: "Hecho, plegado", timeout: 5), "\(String(describing: refresh.value))")
        refresh.tap()
        XCTAssertTrue(refresh.hasValue(prefix: "Hecho, desplegado", timeout: 5), "\(String(describing: refresh.value))")
        let guide = app.buttons["Ver en la guía"]
        XCTAssertTrue(guide.appears(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["¿Por qué?"].exists || app.staticTexts["¿Por qué?"].exists, app.debugDescription)
        guide.tap()
        XCTAssertTrue(app.navigationBars["Cómo se comporta una masa madre"].appears(timeout: 10), app.debugDescription)
    }

    /// Sin horneada lo dice, y «Empezar un pan» abre «Nuevo plan».
    @MainActor
    func testSinPanEmpezarUnPan() {
        let app = XCUIApplication.launchDemo(.emptyData)
        XCTAssertTrue(app.staticTexts["Todavía no hay pan en marcha"].appears(timeout: 20), app.debugDescription)
        capture(app, "13-hoy-sin-pan")
        app.buttons[AccessibilityID.todayStartBake].tap()
        XCTAssertTrue(app.navigationBars["Nuevo plan"].appears(timeout: 10), app.debugDescription)
    }
}
