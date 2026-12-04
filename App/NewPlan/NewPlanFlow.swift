import Domain
import Presentation
import SwiftUI
import ViewModels

/// «Nuevo plan» en una pila: el pan → el fermento y la cantidad → cuándo → el plan. La pila sigue a
/// `NewPlanModel.stage`: «Siguiente» la hace avanzar y el «‹» del sistema, retroceder.
struct NewPlanFlow: View {
    let model: NewPlanModel
    /// Cierra la hoja: al cancelar o tras «Empezar» (vuelve a «Hoy»).
    let close: () -> Void

    var body: some View {
        NavigationStack(path: path) {
            BreadStep(model: model)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(NewPlanText.cancel, action: close)
                            .accessibilityIdentifier(AccessibilityID.newPlanCancel)
                    }
                }
                .navigationDestination(for: NewPlanModel.Stage.self) { stage in
                    switch stage {
                    case .bread: BreadStep(model: model)
                    case .ferment: FermentStep(model: model)
                    case .when: WhenStep(model: model)
                    case .plan: PlanPreview(model: model, close: close)
                    }
                }
        }
        // La hora de la pantalla, la del plan (en la demo, la de su reloj; en el iPhone, la misma).
        .environment(\.timeZone, TimeZone(secondsFromGMT: model.draft.earliestStart.utcOffsetSeconds) ?? .current)
    }

    /// Los pasos apilados encima del primero, según el modelo. Al volver atrás con el sistema, el
    /// modelo retrocede hasta quedar igual.
    private var path: Binding<[NewPlanModel.Stage]> {
        Binding(
            get: { Self.stack(for: model.stage) },
            set: { newValue in
                while Self.stack(for: model.stage).count > newValue.count, model.stage != .bread {
                    model.back()
                }
            }
        )
    }

    private static func stack(for stage: NewPlanModel.Stage) -> [NewPlanModel.Stage] {
        switch stage {
        case .bread: []
        case .ferment: [.ferment]
        case .when: [.ferment, .when]
        case .plan: [.ferment, .when, .plan]
        }
    }
}

/// El botón de abajo de cada paso («Siguiente», «Hacer el plan», «Empezar»), siempre a mano.
struct BottomButton: View {
    let title: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .accessibilityIdentifier(identifier)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

/// Una fila que se elige (una receta, un fermento): título, detalle y la marca si es la elegida.
struct ChoiceRow: View {
    let title: String
    let detail: String?
    let isSelected: Bool
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.body).foregroundStyle(.primary)
                    if let detail {
                        Text(detail).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .opacity(isSelected ? 1 : 0)
            }
            .frame(minHeight: TouchTarget.minimum)
            .contentShape(.rect)
        }
        // Los títulos en negro, como en la maqueta: lo elegido lo dice la marca.
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension Binding where Value == Date {
    /// Un selector de fecha y hora sobre un `Instant`: lo que elige el usuario pasa por `instant` (al
    /// minuto y con la diferencia con UTC de su día).
    @MainActor
    init(instant get: @escaping @MainActor () -> Instant, model: NewPlanModel, set: @escaping @MainActor (Instant) -> Void) {
        self.init(
            get: { MainActor.assumeIsolated { Date(timeIntervalSince1970: TimeInterval(get().secondsSinceEpoch)) } },
            set: { date in
                MainActor.assumeIsolated {
                    set(model.instant(secondsSinceEpoch: Int(date.timeIntervalSince1970.rounded(.down))))
                }
            }
        )
    }
}
