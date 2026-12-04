import Application
import Domain
import Presentation
import SwiftUI
import ViewModels

/// Añadir o editar un hueco de los ajustes: nombre, días de la semana y horas. Uno nuevo propone de
/// lunes a viernes de 9:00 a 17:00.
struct GapEditor: View {
    let model: SettingsModel
    /// `nil` para uno nuevo.
    let gapID: String?
    @State private var name: String
    @State private var weekdays: Set<Int>
    @State private var start: TimeOfDay
    @State private var end: TimeOfDay
    @Environment(\.dismiss) private var dismiss
    @Environment(\.timeZone) private var timeZone

    init(model: SettingsModel, gapID: String?) {
        self.model = model
        self.gapID = gapID
        let existing = gapID.flatMap { model.gap(id: $0) }
        _name = State(initialValue: existing?.name ?? "")
        _weekdays = State(initialValue: existing?.gap.weekdays ?? Set(1...5))
        _start = State(initialValue: existing?.gap.start ?? TimeOfDay(hour: 9, minute: 0))
        _end = State(initialValue: existing?.gap.end ?? TimeOfDay(hour: 17, minute: 0))
    }

    var body: some View {
        Form {
            Section {
                TextField(GapText.namePlaceholder, text: $name)
                    .accessibilityIdentifier(AccessibilityID.gapName)
                    .frame(minHeight: TouchTarget.minimum)
            } header: {
                Text(GapText.nameLabel)
            }
            Section {
                days
            } header: {
                Text(GapText.daysLabel)
            } footer: {
                Text(GapText.days(weekdays))
            }
            Section {
                DatePicker(GapText.startLabel, selection: Binding(timeOfDay: $start, timeZone: timeZone),
                           displayedComponents: .hourAndMinute)
                DatePicker(GapText.endLabel, selection: Binding(timeOfDay: $end, timeZone: timeZone),
                           displayedComponents: .hourAndMinute)
            } footer: {
                Text(GapText.overnightHint)
            }
        }
        .navigationTitle(gapID.flatMap { model.gap(id: $0)?.name } ?? GapText.newGap)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(GapText.save) { save() }
                    .disabled(trimmedName.isEmpty || weekdays.isEmpty)
                    .accessibilityIdentifier(AccessibilityID.gapSave)
            }
        }
    }

    /// Los siete días, de lunes a domingo: cada uno se marca o se quita.
    private var days: some View {
        HStack(spacing: 0) {
            ForEach(1...7, id: \.self) { weekday in
                let isOn = weekdays.contains(weekday)
                Button {
                    if isOn { weekdays.remove(weekday) } else { weekdays.insert(weekday) }
                } label: {
                    Text(GapText.weekdayInitial(weekday))
                        .font(.body.weight(.semibold))
                        .frame(width: TouchTarget.minimum, height: TouchTarget.minimum)
                        .foregroundStyle(isOn ? Color.white : Color.primary)
                        .background(isOn ? Color.accentColor : Color(uiColor: .tertiarySystemFill), in: .circle)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(GapText.weekdayName(weekday))
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier(AccessibilityID.gapWeekday(weekday))
            }
        }
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func save() {
        let gap = Gap(weekdays: weekdays, start: start, end: end)
        let name = trimmedName
        Task {
            if let gapID {
                await model.editGap(id: gapID, name: name, gap: gap)
            } else {
                await model.addGap(name: name, gap: gap)
            }
            dismiss()
        }
    }
}
