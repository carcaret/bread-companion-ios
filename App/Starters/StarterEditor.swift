import Domain
import Presentation
import SwiftUI
import ViewModels

/// Añadir una masa madre (el tipo, cuánta hay y cuándo se refrescó) o corregir una: su tipo ya no
/// cambia.
struct StarterEditor: View {
    let model: StartersModel
    /// `nil` para una nueva.
    let starterID: String?
    let today: LocalDate
    @State private var kind: FermentKind
    @State private var grams: String
    @State private var refreshed: LocalDate
    @Environment(\.dismiss) private var dismiss
    @Environment(\.timeZone) private var timeZone

    init(model: StartersModel, starterID: String?, today: LocalDate) {
        self.model = model
        self.starterID = starterID
        self.today = today
        let starter = starterID.flatMap { model.starter(id: $0) }
        _kind = State(initialValue: starter?.kind ?? model.kinds[0])
        _grams = State(initialValue: starter.map { "\(Int($0.grams.rounded()))" } ?? "")
        _refreshed = State(initialValue: starter?.lastRefreshed ?? today)
    }

    var body: some View {
        Form {
            if starterID == nil {
                Section(StarterText.kindLabel) {
                    ForEach(model.kinds, id: \.self) { option in
                        ChoiceRow(title: StarterText.kind(option), detail: nil, isSelected: kind == option,
                                  identifier: AccessibilityID.starterKind(option.rawValue)) { kind = option }
                    }
                }
            }
            Section {
                LabeledContent(StarterText.gramsLabel) {
                    HStack(spacing: 4) {
                        TextField("0", text: $grams)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .accessibilityIdentifier(AccessibilityID.starterGrams)
                        Text("g").foregroundStyle(.secondary)
                    }
                }
                .frame(minHeight: TouchTarget.minimum)
                DatePicker(StarterText.refreshedLabel, selection: Binding(localDate: $refreshed, timeZone: timeZone),
                           in: ...latestDay,
                           displayedComponents: .date)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(StarterText.save) { save() }
                    .disabled(gramsValue == nil)
                    .accessibilityIdentifier(AccessibilityID.starterSave)
            }
        }
    }

    private var title: String {
        guard let starterID else { return StarterText.add }
        return model.rows.first { $0.id == starterID }?.title ?? StarterText.add
    }

    /// Hasta hoy: un refresco no se apunta antes de hacerlo.
    private var latestDay: Date {
        Binding(localDate: .constant(today), timeZone: timeZone).wrappedValue
    }

    /// Los gramos escritos, al gramo; `nil` si no hay un número.
    private var gramsValue: Double? {
        Int(grams.trimmingCharacters(in: .whitespaces)).map(Double.init)
    }

    private func save() {
        guard let gramsValue else { return }
        Task {
            if let starterID {
                await model.edit(id: starterID, grams: gramsValue, lastRefreshed: refreshed)
            } else {
                await model.add(kind: kind, grams: gramsValue, lastRefreshed: refreshed)
            }
            dismiss()
        }
    }
}
