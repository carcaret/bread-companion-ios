import SwiftUI

@main
struct BreadCompanionApp: App {
    private let root = CompositionRoot()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView(root: root)
                .task {
                    await root.model.start()
                    await root.sync.load()
                    // Al arrancar: sube lo pendiente o trae lo de GitHub si es distinto.
                    await root.sync.synchronize()
                }
                .task { await root.sync.observe() }
                .task {
                    for await _ in root.reconnections() {
                        await root.sync.synchronize()
                    }
                }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            // Al volver a la app, lo mismo que al arrancar (el arranque no pasa por aquí).
            case .active: Task { await root.sync.synchronize() }
            // Al salir, lo pendiente sale ya, con tiempo pedido al sistema.
            case .background: Task { await root.sync.flush() }
            default: break
            }
        }
    }
}
