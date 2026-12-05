import Domain
import Presentation
import SwiftUI
import ViewModels

/// «Fermento y cantidad»: los fermentos de la receta (con la masa madre que tienes, o el aviso de
/// que falta), las piezas y el peso por pieza (hasta el máximo del recipiente) y cómo se hornea
/// (los recipientes de la receta, con cuántas piezas caben a la vez).
struct FermentStep: View {
    @Bindable var model: NewPlanModel

    /// Lo que se puede pedir con los `Stepper`.
    private static let pieceRange = 1...8
    private static let minWeight = 200.0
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
                Stepper(value: $model.draft.pieceWeight, in: Self.minWeight...model.maxPieceWeight, step: Self.weightStep) {
                    LabeledContent(NewPlanText.pieceWeight, value: NewPlanText.grams(model.draft.pieceWeight))
                }
            }
            Section(NewPlanText.vesselSection) {
                ForEach(model.vessels, id: \.self) { vessel in
                    ChoiceRow(title: NewPlanText.vesselName(vessel),
                              detail: NewPlanText.vesselDetail(vessel, capacity: model.capacity(for: vessel)),
                              isSelected: model.draft.vessel == vessel,
                              identifier: AccessibilityID.newPlanVessel(vessel.accessibilityKey)) {
                        model.choose(vessel: vessel)
                    }
                }
            }
        }
        .navigationTitle(recipeName)
        .navigationSubtitle(NewPlanText.fermentSubtitle)
        .navigationBarTitleDisplayMode(.large)
        .safeAreaBar(edge: .bottom) {
            BottomButton(title: NewPlanText.next, identifier: AccessibilityID.newPlanNext("ferment")) { model.next() }
        }
    }

    private var recipeName: String {
        model.recipes.first { $0.id == model.draft.recipeID }?.name ?? TodayText.newPlan
    }
}

extension Vessel {
    /// El nombre de un recipiente en los identificadores de accesibilidad: «loose», «mold» o «pot».
    var accessibilityKey: String {
        switch self {
        case .loose: "loose"
        case .mold: "mold"
        case .pot: "pot"
        }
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
