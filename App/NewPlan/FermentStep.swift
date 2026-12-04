import Presentation
import SwiftUI
import ViewModels

/// «Fermento y cantidad»: los fermentos de la receta (con la masa madre que tienes, o el aviso de
/// que falta) y las piezas y el peso por pieza.
struct FermentStep: View {
    @Bindable var model: NewPlanModel

    /// Lo que se puede pedir con los `Stepper`.
    private static let pieceRange = 1...8
    private static let weightRange = 200.0...2000.0
    private static let weightStep = 10.0

    var body: some View {
        List {
            Section(NewPlanText.fermentSection) {
                ForEach(model.ferments, id: \.self) { kind in
                    ChoiceRow(title: NewPlanText.fermentName(kind),
                              detail: NewPlanText.fermentDetail(kind, starters: model.starters),
                              isSelected: model.draft.ferment == kind,
                              identifier: AccessibilityID.newPlanFerment(kind.rawValue)) {
                        model.draft.ferment = kind
                    }
                }
                if let missing = model.missingStarter {
                    MissingStarterNotice(text: missing)
                }
            }
            Section(NewPlanText.amountSection) {
                Stepper(value: $model.draft.pieces, in: Self.pieceRange) {
                    LabeledContent(NewPlanText.pieces, value: "\(model.draft.pieces)")
                }
                Stepper(value: $model.draft.pieceWeight, in: Self.weightRange, step: Self.weightStep) {
                    LabeledContent(NewPlanText.pieceWeight, value: NewPlanText.grams(model.draft.pieceWeight))
                }
            }
        }
        .navigationTitle(recipeName)
        .navigationSubtitle(NewPlanText.fermentSubtitle)
        .navigationBarTitleDisplayMode(.large)
        .safeAreaInset(edge: .bottom) {
            BottomButton(title: NewPlanText.next, identifier: AccessibilityID.newPlanNext("ferment")) { model.next() }
        }
    }

    private var recipeName: String {
        model.recipes.first { $0.id == model.draft.recipeID }?.name ?? TodayText.newPlan
    }
}

/// Falta la masa madre del fermento elegido: dónde añadirla. Sin ella no hay «Empezar».
struct MissingStarterNotice: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.subheadline)
            .foregroundStyle(Theme.warn)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(AccessibilityID.newPlanMissingStarter)
    }
}
