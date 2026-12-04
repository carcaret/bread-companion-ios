import Presentation
import SwiftUI

/// «Terminar»: una nota opcional y «Guardar», que lleva la horneada al historial.
struct FinishSheet: View {
    let save: @MainActor (String) async -> Void
    let cancel: () -> Void
    @State private var note = ""
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            Form {
                TextField(TodayText.notePlaceholder, text: $note, axis: .vertical)
                    .lineLimit(3...8)
                    .accessibilityIdentifier(AccessibilityID.finishNote)
            }
            .navigationTitle(TodayText.finishTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(TodayText.cancel, action: cancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(TodayText.save) {
                        isSaving = true
                        Task { await save(note) }
                    }
                    .disabled(isSaving)
                    .accessibilityIdentifier(AccessibilityID.finishSave)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
