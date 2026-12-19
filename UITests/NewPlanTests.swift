import XCTest

/// «Nuevo plan» desde el primer arranque (`-demo -sin-datos`: vie 2 oct a las 22:55, sin masas
/// madre, la casa a 21 °C de día y 19 °C de noche, dormir de 23:30 a 7:30). Que con levadura fresca
/// amasa el sábado por la mañana y llega a las 14:00, y que con fermento de víspera, sin el horno con
/// la luz y la casa a 20 °C de día no llega, lo fija un test de `NewPlanModel` en Linux.
final class NewPlanTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// El pan, el fermento (sin masa madre, el aviso; con levadura, nada), cuándo y el plan, que llega
    /// a las 14:00. «Empezar» vuelve a «Hoy», que enseña el primer paso con manos del plan.
    @MainActor
    func testRecorridoCompletoHastaEmpezar() {
        let app = openNewPlan()
        let wheat = app.buttons[AccessibilityID.newPlanRecipe("wheat")]
        XCTAssertTrue(wheat.appears(timeout: 5), app.debugDescription)
        XCTAssertTrue(wheat.isSelected)
        XCTAssertTrue(app.buttons[AccessibilityID.newPlanRecipe("rye")].exists)
        capture(app, "20-pan")

        next(app, from: "bread", to: "Pan de trigo")
        let missing = app.descendants(matching: .any)[AccessibilityID.newPlanMissingStarter]
        XCTAssertTrue(missing.appears(timeout: 5), app.debugDescription)
        app.buttons[AccessibilityID.newPlanFerment("freshYeast")].tap()
        XCTAssertTrue(missing.waitForNonExistence(timeout: 5), app.debugDescription)
        capture(app, "21-fermento")

        next(app, from: "ferment", to: "¿Cuándo?")
        capture(app, "22-cuando")
        let addGap = app.buttons[AccessibilityID.newPlanAddGap]
        app.scrollTo(addGap)
        XCTAssertTrue(addGap.exists, app.debugDescription)

        next(app, from: "when", to: "Tu plan")
        XCTAssertTrue(app.descendants(matching: .any)[AccessibilityID.newPlanTimeline].appears(timeout: 5), app.debugDescription)
        XCTAssertFalse(app.descendants(matching: .any)[AccessibilityID.newPlanNoFit].exists, app.debugDescription)
        let firstHand = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", AccessibilityID.newPlanStepPrefix)).firstMatch
        XCTAssertTrue(firstHand.appears(timeout: 5), app.debugDescription)
        let firstStepID = String(firstHand.identifier.dropFirst(AccessibilityID.newPlanStepPrefix.count))
        let begin = app.buttons[AccessibilityID.newPlanBegin]
        XCTAssertTrue(begin.exists, app.debugDescription)
        XCTAssertEqual(begin.label, "Empezar")
        capture(app, "23-plan")

        begin.tap()
        XCTAssertTrue(app.buttons[AccessibilityID.todayStep(firstStepID)].appears(timeout: 10), app.debugDescription)
        // «Hoy» está debajo de la hoja y existe antes de que la hoja termine de cerrarse: se espera
        // a que se vaya, no se mira en el mismo instante.
        XCTAssertTrue(app.navigationBars["Tu plan"].waitForNonExistence(timeout: 10), app.debugDescription)
    }

    /// Con masa madre de centeno sin tenerla: el aviso en el fermento y en el plan, y no hay «Empezar».
    @MainActor
    func testSinLaMasaMadreAvisaYNoHayEmpezar() {
        let app = openNewPlan()
        let rye = app.buttons[AccessibilityID.newPlanRecipe("rye")]
        XCTAssertTrue(rye.appears(timeout: 5), app.debugDescription)
        rye.tap()
        XCTAssertTrue(rye.isSelected)

        next(app, from: "bread", to: "Pan de centeno con escaldado")
        let missing = app.descendants(matching: .any)[AccessibilityID.newPlanMissingStarter]
        XCTAssertTrue(missing.appears(timeout: 5), app.debugDescription)
        XCTAssertEqual(missing.label, "No tienes masa madre de centeno. Añádela en Masas madre.")

        next(app, from: "ferment", to: "¿Cuándo?")
        next(app, from: "when", to: "Tu plan")
        let noFit = app.descendants(matching: .any)[AccessibilityID.newPlanNoFit]
        XCTAssertTrue(noFit.appears(timeout: 5), app.debugDescription)
        XCTAssertEqual(noFit.label, "No tienes masa madre de centeno. Añádela en Masas madre.")
        XCTAssertFalse(app.buttons[AccessibilityID.newPlanBegin].exists, app.debugDescription)
    }

    /// Tras añadir en «Masas madre» una de centeno, el centeno con masa madre ya no avisa y deja empezar.
    @MainActor
    func testConLaMasaMadreAnadidaYaNoAvisa() {
        let app = XCUIApplication.launchDemo(.emptyData)
        app.openTab("Masas madre", timeout: 20)
        addStarter(app, kind: "ryeStarter", grams: "30")
        XCTAssertTrue(app.buttons[AccessibilityID.starterRow("centeno")].appears(timeout: 10), app.debugDescription)

        app.openTab("Hoy")
        let start = app.buttons[AccessibilityID.todayStartBake]
        XCTAssertTrue(start.appears(timeout: 10), app.debugDescription)
        start.tap()
        XCTAssertTrue(app.navigationBars["Nuevo plan"].appears(timeout: 10), app.debugDescription)
        let rye = app.buttons[AccessibilityID.newPlanRecipe("rye")]
        XCTAssertTrue(rye.appears(timeout: 5), app.debugDescription)
        rye.tap()
        next(app, from: "bread", to: "Pan de centeno con escaldado")
        XCTAssertTrue(app.buttons[AccessibilityID.newPlanFerment("ryeStarter")].appears(timeout: 5), app.debugDescription)
        XCTAssertFalse(app.descendants(matching: .any)[AccessibilityID.newPlanMissingStarter].exists, app.debugDescription)

        next(app, from: "ferment", to: "¿Cuándo?")
        next(app, from: "when", to: "Tu plan")
        let begin = app.buttons[AccessibilityID.newPlanBegin]
        XCTAssertTrue(begin.appears(timeout: 10), app.debugDescription)
        // Si no llega a la hora lo puede decir, pero no por la masa madre.
        let noFit = app.descendants(matching: .any)[AccessibilityID.newPlanNoFit]
        XCTAssertFalse(noFit.exists && noFit.label.hasPrefix("No tienes masa madre"), noFit.label)
        capture(app, "25-centeno-con-masa-madre")
        begin.tap()
        XCTAssertTrue(begin.waitForNonExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.navigationBars["Hoy"].appears(timeout: 10), app.debugDescription)
        XCTAssertFalse(app.buttons[AccessibilityID.todayStartBake].exists, app.debugDescription)
    }

    /// Con fermento de víspera, sin el horno con la luz y la casa a 20 °C de día no llega a las 14:00:
    /// el mensaje arriba, el plan más cercano y «Empezar con este plan».
    @MainActor
    func testNoLlegaYEmpiezaConElMasCercano() {
        let app = openNewPlan()
        next(app, from: "bread", to: "Pan de trigo")
        let preferment = app.buttons[AccessibilityID.newPlanFerment("yeastPreferment")]
        XCTAssertTrue(preferment.appears(timeout: 5), app.debugDescription)
        preferment.tap()
        next(app, from: "ferment", to: "¿Cuándo?")
        let day = app.steppers.matching(NSPredicate(format: "label BEGINSWITH %@", "De día")).firstMatch
        XCTAssertTrue(day.appears(timeout: 5), app.debugDescription)
        day.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(text(of: day).contains("20 °C"), text(of: day))
        let toggle = app.switches[AccessibilityID.newPlanCanUseOvenLight]
        app.scrollTo(toggle)
        toggle.switches.firstMatch.tap()
        XCTAssertEqual(toggle.value as? String, "0")
        next(app, from: "when", to: "Tu plan")
        let noFit = app.descendants(matching: .any)[AccessibilityID.newPlanNoFit]
        XCTAssertTrue(noFit.appears(timeout: 5), app.debugDescription)
        XCTAssertTrue(noFit.label.hasPrefix("No llega a la hora"), noFit.label)
        XCTAssertTrue(app.descendants(matching: .any)[AccessibilityID.newPlanTimeline].exists, app.debugDescription)
        let begin = app.buttons[AccessibilityID.newPlanBegin]
        XCTAssertTrue(begin.exists, app.debugDescription)
        XCTAssertEqual(begin.label, "Empezar con este plan")
        capture(app, "24-no-llega")
    }

    /// «Cómo lo horneas», debajo de piezas y peso: el trigo, suelto por defecto, también en molde u
    /// olla, cada uno con cuántos caben a la vez. En molde (hasta 700 g) el peso por pieza baja de
    /// 960 g a 700 g, y en olla se queda. El centeno solo va en molde.
    @MainActor
    func testElRecipienteYSuPesoMaximo() {
        let app = openNewPlan()
        next(app, from: "bread", to: "Pan de trigo")
        let loose = app.buttons[AccessibilityID.newPlanVessel("loose")]
        XCTAssertTrue(loose.appears(timeout: 5), app.debugDescription)
        XCTAssertTrue(loose.isSelected)
        XCTAssertTrue(loose.label.contains("2 a la vez"), loose.label)
        let mold = app.buttons[AccessibilityID.newPlanVessel("mold")]
        let pot = app.buttons[AccessibilityID.newPlanVessel("pot")]
        app.scrollTo(pot)
        XCTAssertTrue(mold.exists && pot.exists, app.debugDescription)
        // El «+» del `Stepper` del peso: su etiqueta lleva el peso («Peso por pieza, 960 g, Aumento»).
        // Sin identificador propio, para que siga contando como un botón del sistema.
        let weight = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Peso por pieza")).firstMatch
        XCTAssertTrue(weight.exists, app.debugDescription)
        XCTAssertTrue(text(of: weight).contains("960 g"), text(of: weight))

        mold.tap()
        XCTAssertTrue(mold.isSelected, app.debugDescription)
        XCTAssertFalse(loose.isSelected)
        XCTAssertTrue(text(of: weight).contains("700 g"), text(of: weight))
        capture(app, "21b-fermento-recipiente")

        pot.tap()
        XCTAssertTrue(pot.isSelected, app.debugDescription)
        XCTAssertTrue(text(of: weight).contains("700 g"), text(of: weight))

        app.navigationBars["Pan de trigo"].buttons.element(boundBy: 0).tap()
        let rye = app.buttons[AccessibilityID.newPlanRecipe("rye")]
        XCTAssertTrue(rye.appears(timeout: 10), app.debugDescription)
        rye.tap()
        next(app, from: "bread", to: "Pan de centeno con escaldado")
        let ryeMold = app.buttons[AccessibilityID.newPlanVessel("mold")]
        XCTAssertTrue(ryeMold.appears(timeout: 5), app.debugDescription)
        XCTAssertTrue(ryeMold.isSelected)
        XCTAssertFalse(app.buttons[AccessibilityID.newPlanVessel("loose")].exists, app.debugDescription)
        XCTAssertFalse(app.buttons[AccessibilityID.newPlanVessel("pot")].exists, app.debugDescription)
    }

    /// «¿Cuándo?»: «Horno con luz · Usar», encendido por defecto, con la temperatura del horno con
    /// luz de los ajustes (27 °C); apagado, la temperatura no sale.
    @MainActor
    func testElHornoConLaLuzEnCuando() {
        let app = openNewPlan()
        next(app, from: "bread", to: "Pan de trigo")
        next(app, from: "ferment", to: "¿Cuándo?")
        let toggle = app.switches[AccessibilityID.newPlanCanUseOvenLight]
        XCTAssertTrue(toggle.appears(timeout: 5), app.debugDescription)
        app.scrollTo(toggle)
        XCTAssertEqual(toggle.value as? String, "1")
        let ovenLight = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Temperatura")).firstMatch
        XCTAssertTrue(ovenLight.appears(timeout: 5), app.debugDescription)
        XCTAssertTrue(ovenLight.label.contains("27 °C"), ovenLight.label)
        capture(app, "22b-cuando-horno-con-la-luz")

        toggle.switches.firstMatch.tap()
        XCTAssertTrue(ovenLight.waitForNonExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(toggle.value as? String, "0")
    }

    /// «Tu plan» enseña también las fermentaciones, con dónde van; el interruptor de una fermentación
    /// la mete en el horno con luz o la saca, y la lista lo dice.
    @MainActor
    func testElHornoConLuzEnTuPlan() {
        let app = openNewPlan()
        next(app, from: "bread", to: "Pan de trigo")
        app.buttons[AccessibilityID.newPlanFerment("freshYeast")].tap()
        next(app, from: "ferment", to: "¿Cuándo?")
        next(app, from: "when", to: "Tu plan")
        let bulk = app.descendants(matching: .any)[AccessibilityID.newPlanStep("bulk")]
        XCTAssertTrue(bulk.appears(timeout: 5), app.debugDescription)
        XCTAssertTrue(bulk.label.contains("Primera fermentación"), bulk.label)

        let toggle = app.switches[AccessibilityID.newPlanOvenLight("proof")]
        app.scrollTo(toggle)
        XCTAssertTrue(toggle.exists, app.debugDescription)
        let wasOn = toggle.value as? String == "1"
        toggle.switches.firstMatch.tap()
        // El plan se rehace y la lista puede crecer («Saca la masa a la encimera»): el interruptor
        // baja y hay que volver a buscarlo.
        app.scrollTo(toggle)
        let expected = wasOn ? "0" : "1"
        XCTAssertTrue(toggle.hasValue(prefix: expected, timeout: 10), "\(String(describing: toggle.value)): \(app.debugDescription)")
        capture(app, "23b-plan-horno-con-luz")
        let proof = app.descendants(matching: .any)[AccessibilityID.newPlanStep("proof")]
        for _ in 0..<8 where !proof.isHittable { app.swipeDown() }
        XCTAssertTrue(proof.exists, app.debugDescription)
        XCTAssertEqual(proof.label.contains("en el horno con luz"), !wasOn, proof.label)
    }

    /// «Tu plan» deja mandar la fermentación final a la nevera con su interruptor, y la lista lo dice.
    @MainActor
    func testLaNeveraEnTuPlan() {
        let app = openNewPlan()
        next(app, from: "bread", to: "Pan de trigo")
        app.buttons[AccessibilityID.newPlanFerment("freshYeast")].tap()
        next(app, from: "ferment", to: "¿Cuándo?")
        next(app, from: "when", to: "Tu plan")

        let toggle = app.switches[AccessibilityID.newPlanFridgeProof]
        app.scrollTo(toggle)
        XCTAssertTrue(toggle.exists, app.debugDescription)
        let wasOn = toggle.value as? String == "1"
        toggle.switches.firstMatch.tap()
        app.scrollTo(toggle)
        let expected = wasOn ? "0" : "1"
        XCTAssertTrue(toggle.hasValue(prefix: expected, timeout: 10), "\(String(describing: toggle.value)): \(app.debugDescription)")
        capture(app, "23c-plan-nevera")
        let proof = app.descendants(matching: .any)[AccessibilityID.newPlanStep("proof")]
        for _ in 0..<8 where !proof.isHittable { app.swipeDown() }
        XCTAssertTrue(proof.exists, app.debugDescription)
        XCTAssertEqual(proof.label.contains("en la nevera"), !wasOn, proof.label)
    }

    // MARK: - Ayudas

    /// La etiqueta y el valor de un elemento, juntos (un `Stepper` lleva el número en uno u otro).
    @MainActor
    private func text(of element: XCUIElement) -> String {
        "\(element.label) \(element.value as? String ?? "")"
    }

    /// Arranca sin datos y abre «Nuevo plan» desde «Hoy».
    @MainActor
    private func openNewPlan() -> XCUIApplication {
        let app = XCUIApplication.launchDemo(.emptyData)
        let start = app.buttons[AccessibilityID.todayStartBake]
        XCTAssertTrue(start.appears(timeout: 20), app.debugDescription)
        start.tap()
        XCTAssertTrue(app.navigationBars["Nuevo plan"].appears(timeout: 10), app.debugDescription)
        return app
    }

    /// «Siguiente» (o «Hacer el plan») del paso `stage` y espera al paso con ese título.
    @MainActor
    private func next(_ app: XCUIApplication, from stage: String, to title: String) {
        let next = app.buttons[AccessibilityID.newPlanNext(stage)]
        XCTAssertTrue(next.appears(timeout: 5), app.debugDescription)
        next.tap()
        XCTAssertTrue(app.navigationBars[title].appears(timeout: 10), "No se abrió «\(title)»: \(app.debugDescription)")
    }
}
