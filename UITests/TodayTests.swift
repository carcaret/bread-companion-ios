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

    /// El bloque de la demo va al horno con luz: «Sin horno» pregunta si solo ese paso o todo el pan,
    /// y «Este paso» rehace el plan y enseña qué ha cambiado.
    @MainActor
    func testSinHornoEnElBloque() {
        let app = XCUIApplication.launchDemo()
        let withoutOven = app.buttons[AccessibilityID.todayWithoutOvenLight("bulk")]
        XCTAssertTrue(app.buttons[AccessibilityID.todayStep("control-refresh-1")].appears(timeout: 20), app.debugDescription)
        app.scrollTo(withoutOven, swipes: 12)
        XCTAssertTrue(withoutOven.isHittable, app.debugDescription)
        XCTAssertEqual(withoutOven.label, "Sin horno")
        withoutOven.tap()
        // En el cuadro de confirmación, iOS anida cada botón en otro con el mismo identificador: el de fuera.
        let thisStep = app.buttons[AccessibilityID.withoutOvenLightThisStep].firstMatch
        XCTAssertTrue(thisStep.appears(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.buttons[AccessibilityID.withoutOvenLightWholeBake].firstMatch.exists)
        capture(app, "13-sin-horno")

        thisStep.tap()
        let ok = app.buttons[AccessibilityID.changesOK]
        XCTAssertTrue(ok.appears(timeout: 10), app.debugDescription)
        ok.tap()
        XCTAssertTrue(withoutOven.waitForNonExistence(timeout: 10), app.debugDescription)
    }

    /// La fermentación final de la demo puede ir a la nevera: «A la nevera» rehace el plan, enseña qué
    /// ha cambiado y el botón desaparece.
    @MainActor
    func testALaNeveraEnLaFermentacionFinal() {
        let app = XCUIApplication.launchDemo()
        let toFridge = app.buttons[AccessibilityID.todayToFridge("proof")]
        XCTAssertTrue(app.buttons[AccessibilityID.todayStep("control-refresh-1")].appears(timeout: 20), app.debugDescription)
        app.scrollTo(toFridge, swipes: 16)
        XCTAssertTrue(toFridge.isHittable, app.debugDescription)
        XCTAssertEqual(toFridge.label, "A la nevera")
        toFridge.tap()
        let ok = app.buttons[AccessibilityID.changesOK]
        XCTAssertTrue(ok.appears(timeout: 10), app.debugDescription)
        capture(app, "13b-a-la-nevera")
        ok.tap()
        XCTAssertTrue(toFridge.waitForNonExistence(timeout: 10), app.debugDescription)
    }

    /// «Sí» en el control antes de su hora adelanta el plan (enseña qué ha cambiado) y el paso de
    /// ahora es con manos: «Hecho» lo marca.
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
        let ok = app.buttons[AccessibilityID.changesOK]
        XCTAssertTrue(ok.appears(timeout: 10), app.debugDescription)
        ok.tap()
        XCTAssertTrue(ok.waitForNonExistence(timeout: 10))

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

    /// «Cancelar este pan» pide confirmación: «Seguir con el pan» no toca nada y «Cancelar el pan»
    /// deja «Hoy» sin pan.
    @MainActor
    func testCancelarElPan() {
        let app = XCUIApplication.launchDemo()
        let cancel = app.buttons[AccessibilityID.todayCancel]
        XCTAssertTrue(cancel.appears(timeout: 20), app.debugDescription)
        app.scrollTo(cancel)
        XCTAssertEqual(cancel.label, "Cancelar este pan")

        cancel.tap()
        let alert = app.alerts["¿Cancelar este pan?"]
        XCTAssertTrue(alert.appears(timeout: 5), app.debugDescription)
        capture(app, "14-cancelar-pan")
        alert.buttons["Seguir con el pan"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(cancel.exists, app.debugDescription)

        cancel.tap()
        XCTAssertTrue(alert.appears(timeout: 5), app.debugDescription)
        alert.buttons["Cancelar el pan"].tap()
        XCTAssertTrue(app.staticTexts["Todavía no hay pan en marcha"].appears(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.buttons[AccessibilityID.todayStartBake].exists, app.debugDescription)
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
