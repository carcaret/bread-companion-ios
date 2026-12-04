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

    /// Desplaza la pantalla hacia arriba hasta que se pueda tocar el elemento (como mucho, `swipes` veces).
    @MainActor
    func scrollTo(_ element: XCUIElement, swipes: Int = 8) {
        var count = 0
        while !element.isHittable, count < swipes {
            swipeUp()
            count += 1
        }
    }
}
