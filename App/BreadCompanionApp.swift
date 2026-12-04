import SwiftUI

@main
struct BreadCompanionApp: App {
    private let root = CompositionRoot()

    var body: some Scene {
        WindowGroup {
            RootView(root: root)
                .task { await root.model.start() }
        }
    }
}
