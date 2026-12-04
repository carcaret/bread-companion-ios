import Presentation
import SwiftUI
import ViewModels

/// La raíz: las pestañas de la maqueta, cada una con su pila de navegación, y el aviso de que un
/// cambio no se pudo guardar. Hasta que se leen los datos, solo un indicador de carga (las pestañas
/// saldrían con los datos iniciales); si no se pueden leer, en lugar de las pestañas lo dice (y no
/// deja tocar nada).
struct RootView: View {
    let root: CompositionRoot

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
        // Letra grande del iPhone (Dynamic Type) hasta el primer tamaño de accesibilidad.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var tabs: some View {
        TabView {
            Tab(TabText.today, systemImage: "oven") {
                NavigationStack {
                    TodayScreen(model: root.today, guide: root.guide)
                        .navigationTitle(TabText.today)
                }
            }
            Tab(TabText.starters, systemImage: "flask") { stack(TabText.starters) }
            Tab(TabText.history, systemImage: "book.closed") { stack(TabText.history) }
            Tab(TabText.guide, systemImage: "book") { stack(TabText.guide) }
            Tab(TabText.settings, systemImage: "gearshape") { stack(TabText.settings) }
        }
        // Si un cambio no se pudo guardar, cualquier pantalla lo dice.
        .alert(DataErrorText.saveTitle,
               isPresented: Binding(presentedWhile: { root.model.saveError != nil }, onDismiss: { root.model.dismissSaveError() }),
               presenting: root.model.saveError) { _ in
            Button(DataErrorText.ok) { root.model.dismissSaveError() }
        } message: { error in
            Text(error)
        }
    }

    /// Por ahora, un marcador con el nombre de la pantalla (las pantallas llegan en las tareas
    /// siguientes del plan).
    private func stack(_ title: String) -> some View {
        NavigationStack {
            ContentUnavailableView(title, systemImage: "hammer", description: Text("En construcción"))
                .navigationTitle(title)
        }
    }
}
