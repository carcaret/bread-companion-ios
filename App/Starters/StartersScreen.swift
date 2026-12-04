import Domain
import Presentation
import SwiftUI
import ViewModels

/// «Masas madre»: cuánta hay de cada una y cuándo se refrescó. «+» añade una; tocar una la corrige;
/// deslizar la borra (salvo la del pan en marcha, que lo dice). Son datos, no cambian el plan en curso.
struct StartersScreen: View {
    let model: StartersModel
    /// Para no confundir un borrado que no se pudo guardar con el de la masa madre en uso.
    let app: AppModel
    /// El día de hoy, el que propone una masa madre nueva como último refresco.
    let today: @MainActor () -> LocalDate
    @State private var isAdding = false
    @State private var showsInUse = false

    var body: some View {
        List {
            ForEach(model.rows) { row in
                NavigationLink(value: row.id) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(row.title)
                        Text(row.detail).font(.footnote).foregroundStyle(.secondary)
                    }
                    .frame(minHeight: TouchTarget.minimum, alignment: .leading)
                }
                .accessibilityIdentifier(AccessibilityID.starterRow(row.id))
                .swipeActions {
                    // Sin `role: .destructive`: la fila se quitaría aunque no se pueda borrar.
                    Button(StarterText.delete, systemImage: "trash") { delete(row.id) }
                        .tint(.red)
                }
            }
        }
        .overlay {
            if model.rows.isEmpty {
                ContentUnavailableView(StarterText.empty, systemImage: "flask", description: Text(StarterText.emptyHint))
            }
        }
        .navigationTitle(TabText.starters)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(StarterText.add, systemImage: "plus") { isAdding = true }
                    .accessibilityIdentifier(AccessibilityID.startersAdd)
            }
        }
        .navigationDestination(for: String.self) { id in
            StarterEditor(model: model, starterID: id, today: today())
        }
        .navigationDestination(isPresented: $isAdding) {
            StarterEditor(model: model, starterID: nil, today: today())
        }
        .alert(StarterText.inUseTitle, isPresented: $showsInUse) {
            Button(StarterText.ok) {}
        } message: {
            Text(StarterText.inUseMessage)
        }
    }

    private func delete(_ id: String) {
        Task {
            let deleted = await model.delete(id: id)
            // Si no se pudo guardar, ya lo dice el aviso de guardado.
            if !deleted, app.saveError == nil, model.starter(id: id) != nil { showsInUse = true }
        }
    }
}
