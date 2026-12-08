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
                // Home Assistant, aparte: si no está a tiro, tarda en decirlo y no retrasa nada más.
                .task { await root.homeAssistant.load() }
                .task { await root.sync.observe() }
                .task {
                    for await _ in root.reconnections() {
                        await root.sync.synchronize()
                    }
                }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            // Al volver a la app, lo mismo que al arrancar (el arranque no pasa por aquí), y el aviso
            // del horno con la luz y sus medias, por si antes Home Assistant no estaba a tiro.
            case .active:
                Task { await root.sync.synchronize() }
                Task { await root.model.refreshOven() }
            // Al salir, lo pendiente sale ya, con tiempo pedido al sistema.
            case .background: Task { await root.sync.flush() }
            default: break
            }
        }
    }
}
