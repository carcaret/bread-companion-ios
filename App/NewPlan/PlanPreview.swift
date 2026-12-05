import Domain
import Presentation
import SwiftUI
import ViewModels

/// «Tu plan»: la barra de tiempo y la lista corta de los pasos con manos. Si no encaja, arriba por
/// qué y, si hay un plan cercano, «Empezar con este plan». «Empezar» vuelve a «Hoy».
struct PlanPreview: View {
    let model: NewPlanModel
    let close: () -> Void
    @State private var isStarting = false

    var body: some View {
        List {
            if case .noFit(let message, _) = model.result {
                Section {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .foregroundStyle(Theme.warn)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier(AccessibilityID.newPlanNoFit)
                }
            }
            if let plan, let request = model.planRequest {
                Section {
                    PlanTimeline(bar: PlanBar(plan: plan, request: request))
                        .padding(.vertical, 6)
                }
                Section {
                    ForEach(NewPlanText.handRows(plan)) { row in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(row.time)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                            Spacer(minLength: 0)
                            Text(row.title)
                                .multilineTextAlignment(.trailing)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier(AccessibilityID.newPlanHand(row.id.rawValue))
                    }
                }
            }
        }
        .navigationTitle(NewPlanText.planTitle)
        .navigationSubtitle(subtitle)
        .navigationBarTitleDisplayMode(.large)
        .safeAreaBar(edge: .bottom) {
            if model.canBegin {
                BottomButton(title: isPlan ? NewPlanText.begin : NewPlanText.beginClosest,
                             identifier: AccessibilityID.newPlanBegin) {
                    guard !isStarting else { return }
                    isStarting = true
                    Task {
                        // Si no empieza (el plan ya no encaja desde ahora), el resultado nuevo dice por qué.
                        if await model.begin() { close() }
                        isStarting = false
                    }
                }
                .disabled(isStarting)
            }
        }
    }

    /// El plan que se enseña: el calculado o, si no encaja, el más cercano.
    private var plan: Plan? {
        switch model.result {
        case .plan(let plan): plan
        case .noFit(_, let closest): closest
        case nil: nil
        }
    }

    private var isPlan: Bool {
        if case .plan = model.result { true } else { false }
    }

    private var subtitle: String {
        guard let plan, let request = model.planRequest else { return "" }
        return NewPlanText.subtitle(request, plan: plan)
    }
}
