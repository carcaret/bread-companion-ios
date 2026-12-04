import Presentation
import SwiftUI
import ViewModels

/// «¿Qué pan?»: las recetas; la elegida, con su marca.
struct BreadStep: View {
    let model: NewPlanModel

    var body: some View {
        List {
            Section {
                ForEach(model.recipes, id: \.id) { recipe in
                    ChoiceRow(title: recipe.name, detail: NewPlanText.recipeLine(recipe),
                              isSelected: model.draft.recipeID == recipe.id,
                              identifier: AccessibilityID.newPlanRecipe(recipe.id)) {
                        model.choose(recipeID: recipe.id)
                    }
                }
            }
        }
        .navigationTitle(TodayText.newPlan)
        .navigationSubtitle(NewPlanText.breadSubtitle)
        .navigationBarTitleDisplayMode(.large)
        .safeAreaInset(edge: .bottom) {
            BottomButton(title: NewPlanText.next, identifier: AccessibilityID.newPlanNext("bread")) { model.next() }
        }
    }
}
