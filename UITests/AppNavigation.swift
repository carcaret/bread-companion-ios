import XCTest

// Los recorridos que repiten los tests de interfaz.
extension XCUIApplication {
    /// La app arrancada con los datos de ejemplo y el reloj parado (`-demo`) y lo que se pida además.
    @MainActor
    static func launchDemo(_ extra: LaunchArgument..., arguments: [String] = [], environment: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [LaunchArgument.demo.rawValue] + extra.map(\.rawValue) + arguments
        app.launchEnvironment = environment
        app.launch()
        return app
    }

    /// Toca una pestaña y espera a que salga su pantalla (el título de su barra).
    @MainActor
    func openTab(_ title: String, timeout: TimeInterval = 10) {
        tabBars.buttons[title].tap()
        XCTAssertTrue(navigationBars[title].appears(timeout: timeout), "No se abrió \(title)")
    }

    /// Abre Ajustes y, en su pantalla principal, la fila `row` (`AccessibilityID.settings…`).
    @MainActor
    func openSettings(_ row: String, timeout: TimeInterval = 20) {
        openTab("Ajustes", timeout: timeout)
        let link = buttons[row]
        XCTAssertTrue(link.appears(timeout: 5), debugDescription)
        link.tap()
    }

    /// Desplaza la pantalla hacia arriba hasta que se pueda tocar el elemento (como mucho, `swipes`
    /// veces): que se pueda tocar y que no lo tape el botón que flota abajo en cada paso de «Nuevo
    /// plan» (`isHittable` no lo ve tapado, y el toque iría a ese botón).
    @MainActor
    func scrollTo(_ element: XCUIElement, swipes: Int = 8) {
        var count = 0
        while !element.isHittable || isUnderFloatingButton(element), count < swipes {
            swipeUp()
            count += 1
        }
    }

    /// Lo que tiene que quedar el elemento por encima del botón flotante para tocarlo sin tocar la barra.
    private static let floatingMargin: CGFloat = 24

    /// El elemento queda debajo de un botón flotante de «Nuevo plan» que se ve ahora.
    @MainActor
    private func isUnderFloatingButton(_ element: XCUIElement) -> Bool {
        let floating = [AccessibilityID.newPlanNext("bread"), AccessibilityID.newPlanNext("ferment"),
                        AccessibilityID.newPlanNext("when"), AccessibilityID.newPlanBegin]
        guard element.exists, !floating.contains(element.identifier) else { return false }
        // La barra que lo lleva recoge los toques un poco por encima del botón: se pide margen.
        return floating.map { buttons[$0] }.contains { button in
            button.exists && button.isHittable && element.frame.maxY > button.frame.minY - Self.floatingMargin
        }
    }
}
