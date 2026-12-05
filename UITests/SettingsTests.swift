import XCTest

/// «Ajustes» con la demo (`-demo`): dormir de 23:30 a 7:30 todos los días.
final class SettingsTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// «Añadir hueco», «Trabajo», de lunes a viernes de 9:00 a 17:00 (lo que propone uno nuevo) y
    /// «Guardar»: sale en la lista, debajo de «Dormir».
    @MainActor
    func testAnadirUnHuecoTrabajo() {
        let app = XCUIApplication.launchDemo()
        app.openTab("Ajustes", timeout: 20)
        XCTAssertTrue(app.buttons[AccessibilityID.gapRow("sleep")].appears(timeout: 5), app.debugDescription)
        capture(app, "35-ajustes")

        let add = app.buttons[AccessibilityID.settingsAddGap]
        XCTAssertTrue(add.exists, app.debugDescription)
        XCTAssertGreaterThanOrEqual(add.frame.height, 44)
        add.tap()
        let name = app.textFields[AccessibilityID.gapName]
        XCTAssertTrue(name.appears(timeout: 10), app.debugDescription)
        // De lunes a viernes, marcados; sábado y domingo, no.
        for weekday in 1...5 {
            XCTAssertTrue(app.buttons[AccessibilityID.gapWeekday(weekday)].isSelected, "Día \(weekday)")
        }
        XCTAssertFalse(app.buttons[AccessibilityID.gapWeekday(6)].isSelected)
        XCTAssertFalse(app.buttons[AccessibilityID.gapWeekday(7)].isSelected)
        let save = app.buttons[AccessibilityID.gapSave]
        XCTAssertFalse(save.isEnabled, "Sin nombre no se guarda")
        name.tap()
        name.typeText("Trabajo")
        capture(app, "36-hueco")
        XCTAssertTrue(save.isEnabled, app.debugDescription)
        save.tap()

        let row = app.buttons[AccessibilityID.gapRow("gap-1")]
        XCTAssertTrue(row.appears(timeout: 10), app.debugDescription)
        XCTAssertTrue(row.label.contains("Trabajo"), row.label)
        XCTAssertTrue(row.label.contains("L–V · 09:00 → 17:00"), row.label)
    }

    /// «Equipo»: los panes sueltos que caben a la vez, 2 por defecto, encima de las ollas y los moldes.
    @MainActor
    func testPanesSueltosALaVez() {
        let app = XCUIApplication.launchDemo()
        app.openTab("Ajustes", timeout: 20)
        // Un botón del `Stepper`: su etiqueta lleva el texto y el número («Panes sueltos a la vez, 2, Aumento»).
        let loose = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Panes sueltos a la vez")).firstMatch
        app.scrollTo(loose)
        XCTAssertTrue(loose.appears(timeout: 5), app.debugDescription)
        let text = "\(loose.label) \(loose.value as? String ?? "")"
        XCTAssertTrue(text.contains("Panes sueltos a la vez"), text)
        XCTAssertTrue(text.contains("2"), text)
    }
}
