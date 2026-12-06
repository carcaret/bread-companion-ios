import Domain
import Presentation
import SwiftUI
import ViewModels

/// «¿Cuándo?»: listo a una hora o empezar a una hora, desde cuándo se puede empezar, la casa de día y
/// de noche, el horno con luz de este plan (si se usa y a cuánto), los huecos de los ajustes (solo
/// se leen) y los huecos solo para este plan.
struct WhenStep: View {
    @Bindable var model: NewPlanModel

    private static let celsiusRange = 10.0...35.0

    var body: some View {
        List {
            Section {
                Picker(NewPlanText.readyBy, selection: $model.isReadyBy) {
                    Text(NewPlanText.readyBy).tag(true)
                    Text(NewPlanText.startAt).tag(false)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            Section {
                DatePicker(model.isReadyBy ? NewPlanText.readyAt : NewPlanText.startsAt,
                           selection: anchor, displayedComponents: [.date, .hourAndMinute])
                if model.isReadyBy {
                    DatePicker(NewPlanText.earliestStart, selection: earliestStart,
                               displayedComponents: [.date, .hourAndMinute])
                }
            }
            Section(NewPlanText.homeSection) {
                Stepper(value: $model.draft.day, in: Self.celsiusRange) {
                    LabeledContent(NewPlanText.day, value: NewPlanText.celsius(model.draft.day))
                }
                .accessibilityIdentifier(AccessibilityID.newPlanDay)
                Stepper(value: $model.draft.night, in: Self.celsiusRange) {
                    LabeledContent(NewPlanText.night, value: NewPlanText.celsius(model.draft.night))
                }
            }
            Section(NewPlanText.ovenLightSection) {
                Toggle(NewPlanText.useOvenLight, isOn: $model.draft.canUseOvenLight)
                    .frame(minHeight: TouchTarget.minimum)
                    .accessibilityIdentifier(AccessibilityID.newPlanCanUseOvenLight)
                if model.draft.canUseOvenLight {
                    Stepper(value: $model.draft.ovenLight, in: Self.celsiusRange) {
                        LabeledContent(NewPlanText.ovenLightTemperature, value: NewPlanText.celsius(model.draft.ovenLight))
                    }
                }
            }
            Section(NewPlanText.gapsSection) {
                ForEach(model.gaps) { gap in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(gap.name)
                        Text("\(GapText.line(gap.gap)) · \(NewPlanText.fromSettings)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                ForEach(model.draft.extraBlocked.indices, id: \.self) { index in
                    extraGap(at: index)
                }
                Button {
                    model.addExtraGap()
                } label: {
                    Label(NewPlanText.addGap, systemImage: "plus")
                        .frame(minHeight: TouchTarget.minimum)
                }
                .accessibilityIdentifier(AccessibilityID.newPlanAddGap)
            }
        }
        .navigationTitle(NewPlanText.whenTitle)
        .navigationSubtitle(NewPlanText.whenSubtitle)
        .navigationBarTitleDisplayMode(.large)
        .safeAreaBar(edge: .bottom) {
            BottomButton(title: NewPlanText.makePlan, identifier: AccessibilityID.newPlanNext("when")) { model.next() }
        }
    }

    /// Un hueco solo para este plan: su inicio, su fin y «Quitar».
    private func extraGap(at index: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(NewPlanText.extraGap)
                Spacer()
                // La zona de toque (44 pt) va en la etiqueta: fuera del botón solo agranda el hueco.
                Button(role: .destructive) {
                    model.removeExtraGap(at: index)
                } label: {
                    Text(NewPlanText.removeGap)
                        .frame(minWidth: TouchTarget.minimum, minHeight: TouchTarget.minimum)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier(AccessibilityID.newPlanRemoveGap)
            }
            DatePicker(NewPlanText.gapStart, selection: extraGapBinding(index, start: true),
                       displayedComponents: [.date, .hourAndMinute])
            DatePicker(NewPlanText.gapEnd, selection: extraGapBinding(index, start: false),
                       displayedComponents: [.date, .hourAndMinute])
        }
    }

    private var anchor: Binding<Date> {
        Binding(instant: {
            switch model.draft.anchor {
            case .readyBy(let instant), .startAt(let instant): instant
            }
        }, model: model) { instant in
            model.draft.anchor = model.isReadyBy ? .readyBy(instant) : .startAt(instant)
        }
    }

    private var earliestStart: Binding<Date> {
        Binding(instant: { model.draft.earliestStart }, model: model) { model.draft.earliestStart = $0 }
    }

    /// El inicio de un hueco solo para este plan (lo mueve entero) o su fin.
    private func extraGapBinding(_ index: Int, start: Bool) -> Binding<Date> {
        Binding(instant: {
            guard model.draft.extraBlocked.indices.contains(index) else { return model.draft.earliestStart }
            let span = model.draft.extraBlocked[index]
            return start ? span.start : span.end
        }, model: model) { instant in
            if start { model.setExtraGap(at: index, start: instant) } else { model.setExtraGap(at: index, end: instant) }
        }
    }
}
