import Presentation
import SwiftUI
import ViewModels

/// La raíz: las pestañas de la maqueta, cada una con su pila de navegación, y el aviso de que un
/// cambio no se pudo guardar. Hasta que se leen los datos, solo un indicador de carga (las pestañas
/// saldrían con los datos iniciales); si no se pueden leer, en lugar de las pestañas lo dice (y no
/// deja tocar nada).
struct RootView: View {
    let root: CompositionRoot
    /// Si «Hoy» tiene una hoja abierta: entonces el aviso de guardado lo enseña la hoja.
    @State private var isTodayPresenting = false

    var body: some View {
        Group {
            if root.model.loadError != nil {
                DataLoadErrorView(model: root.model)
            } else if root.model.isLoaded {
                tabs
            } else {
                ProgressView()
            }
        }
        // La app está solo en español: selectores de fecha y hora también.
        .environment(\.locale, Locale(identifier: "es_ES"))
        .environment(\.timeZone, root.timeZone)
        // Letra grande del iPhone (Dynamic Type) hasta el primer tamaño de accesibilidad.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var tabs: some View {
        TabView {
            Tab(TabText.today, systemImage: "oven") {
                NavigationStack {
                    TodayScreen(model: root.today, app: root.model, guide: root.guide, newPlan: root.newPlan, isPresenting: $isTodayPresenting)
                        .navigationTitle(TabText.today)
                }
            }
            Tab(TabText.starters, systemImage: "flask") {
                NavigationStack { StartersScreen(model: root.starters, app: root.model, today: root.currentDay) }
            }
            Tab(TabText.history, systemImage: "book.closed") {
                NavigationStack { HistoryScreen(model: root.history) }
            }
            Tab(TabText.guide, systemImage: "book") {
                NavigationStack { GuideScreen(model: root.guide) }
            }
            Tab(TabText.settings, systemImage: "gearshape") {
                NavigationStack { SettingsScreen(model: root.settings, sync: root.sync, homeAssistant: root.homeAssistant) }
            }
            // Un conflicto con GitHub espera a que se elija en Ajustes: la pestaña lo señala.
            .badge(root.sync.hasConflict ? 1 : 0)
        }
        // Si un cambio no se pudo guardar, cualquier pantalla lo dice (las hojas, también: ver
        // `saveErrorAlert`).
        .saveErrorAlert(root.model, isActive: !isTodayPresenting)
    }
}
