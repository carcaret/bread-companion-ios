import XCTest

/// «Nuevo plan» desde el primer arranque (`-demo -sin-datos`: vie 2 oct a las 22:55, sin masas
/// madre, la casa a 21 °C de día y 19 °C de noche, dormir de 23:30 a 7:30). Que ni con levadura
/// fresca ni con fermento de víspera llega a las 14:00 (amasar a las 23:00 dejaría la masa sola toda
/// la noche) lo fija un test de `NewPlanModel` en Linux.
final class NewPlanTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// El pan, el fermento (sin masa madre, el aviso; con levadura, nada), cuándo y el plan, que no
    /// llega a las 14:00 sin dejar la masa sola de noche: el más cercano amasa por la mañana.
    /// «Empezar con este plan» vuelve a «Hoy», que enseña el primer paso con manos del plan.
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
        XCTAssertTrue(app.buttons[AccessibilityID.newPlanAddGap].exists, app.debugDescription)
        capture(app, "22-cuando")

        next(app, from: "when", to: "Tu plan")
        XCTAssertTrue(app.descendants(matching: .any)[AccessibilityID.newPlanTimeline].appears(timeout: 5), app.debugDescription)
        let noFit = app.descendants(matching: .any)[AccessibilityID.newPlanNoFit]
        XCTAssertTrue(noFit.exists, app.debugDescription)
        XCTAssertTrue(noFit.label.hasPrefix("No llega a la hora"), noFit.label)
        let firstHand = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", AccessibilityID.newPlanHandPrefix)).firstMatch
        XCTAssertTrue(firstHand.appears(timeout: 5), app.debugDescription)
        let firstStepID = String(firstHand.identifier.dropFirst(AccessibilityID.newPlanHandPrefix.count))
        let begin = app.buttons[AccessibilityID.newPlanBegin]
        XCTAssertTrue(begin.exists, app.debugDescription)
        XCTAssertEqual(begin.label, "Empezar con este plan")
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

    /// Con fermento de víspera no llega a las 14:00: el mensaje arriba, el plan más cercano y
    /// «Empezar con este plan».
    @MainActor
    func testNoLlegaYEmpiezaConElMasCercano() {
        let app = openNewPlan()
        next(app, from: "bread", to: "Pan de trigo")
        let preferment = app.buttons[AccessibilityID.newPlanFerment("yeastPreferment")]
        XCTAssertTrue(preferment.appears(timeout: 5), app.debugDescription)
        preferment.tap()
        next(app, from: "ferment", to: "¿Cuándo?")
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

    // MARK: - Ayudas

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
