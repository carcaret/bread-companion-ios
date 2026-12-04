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

    /// «Copiar plan para Claude» deja el plan en el portapapeles y lo dice. La demo escribe lo copiado
    /// también en un fichero: el portapapeles no se puede leer desde aquí (`LaunchEnvironment`).
    @MainActor
    func testCopiarPlanParaClaude() {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("copiado-\(UUID().uuidString).txt")
        let app = XCUIApplication.launchDemo(environment: [LaunchEnvironment.copiedTextFile: file.path])
        let copy = app.buttons[AccessibilityID.todayCopy]
        XCTAssertTrue(copy.appears(timeout: 20), app.debugDescription)
        app.scrollTo(copy)
        // En la demo aún no se puede terminar: ni es la hora de listo ni están hechos los pasos.
        XCTAssertFalse(app.buttons[AccessibilityID.todayFinish].exists)
        copy.tap()
        let copied = app.descendants(matching: .any)[AccessibilityID.todayCopied]
        XCTAssertTrue(copied.appears(timeout: 5), app.debugDescription)
        // Otro toque no lo apaga: «Copiado» dura 2 s desde el último.
        copy.tap()
        Thread.sleep(forTimeInterval: 0.7)
        XCTAssertTrue(copied.exists, "«Copiado» se apagó al copiar otra vez")
        let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        XCTAssertTrue(text.hasPrefix("Pan de trigo con masa madre de trigo"), "Copiado: «\(text)»")
        XCTAssertTrue(text.contains("Pendiente:"), text)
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
        let guide = app.buttons[AccessibilityID.todayGuide("refresh-1")]
        XCTAssertTrue(guide.appears(timeout: 5), app.debugDescription)
        // Las dos zonas de toque, de 44 pt como poco.
        let why = app.buttons[AccessibilityID.todayWhy("refresh-1")]
        XCTAssertTrue(why.exists, app.debugDescription)
        XCTAssertGreaterThanOrEqual(why.frame.height, 44)
        XCTAssertGreaterThanOrEqual(guide.frame.height, 44)
        XCTAssertTrue(why.hasValue(prefix: "plegado", timeout: 2))
        why.tap()
        XCTAssertTrue(why.hasValue(prefix: "desplegado", timeout: 5))
        guide.tap()
        XCTAssertTrue(app.navigationBars["Cómo se comporta una masa madre"].appears(timeout: 10), app.debugDescription)
    }

    /// Si no se puede guardar, lo dice aunque haya una hoja abierta: tras «Todavía no», encima de
    /// «Qué ha cambiado»; tras «Sí», al cerrarse la hoja del control.
    @MainActor
    func testAvisoDeGuardadoConUnaHoja() {
        for (answer, staysOnChanges) in [("notYet", true), ("ready", false)] {
            let app = XCUIApplication.launchDemo(.saveFails)
            let look = app.buttons[AccessibilityID.todayLook]
            XCTAssertTrue(look.appears(timeout: 20), app.debugDescription)
            look.tap()
            let option = app.buttons[AccessibilityID.controlAnswer(answer)]
            XCTAssertTrue(option.appears(timeout: 10))
            option.tap()
            // iOS repite el identificador en el botón de dentro del botón del aviso: el primero.
            let ok = app.alerts.buttons[AccessibilityID.saveErrorOK].firstMatch
            XCTAssertTrue(ok.appears(timeout: 10), "\(answer): \(app.debugDescription)")
            // Sigue ahí, quieto: no se lo lleva la hoja que se cierra o se cambia, y no aparece y
            // desaparece (iOS 26.4, con dos avisos activos a la vez).
            for _ in 0..<6 {
                Thread.sleep(forTimeInterval: 0.5)
                XCTAssertTrue(ok.exists, "\(answer): el aviso desapareció solo")
            }
            if answer == "notYet" { capture(app, "14-no-se-pudo-guardar") }
            // Por coordenadas: en iOS 26.4 el botón del aviso no da punto de toque («Activation
            // point invalid», CI 2026-12-04) aunque se ve y se puede tocar.
            ok.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            XCTAssertTrue(ok.waitForNonExistence(timeout: 10))
            XCTAssertEqual(app.buttons[AccessibilityID.changesOK].exists, staysOnChanges, app.debugDescription)
            app.terminate()
        }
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
