import Presentation
import SwiftUI
import ViewModels

/// Las pantallas de Ajustes, para navegar a ellas.
enum SettingsRoute: Hashable {
    case gaps, temperatures, equipment, sync, homeAssistant
}

/// «Ajustes»: una fila por pantalla con su resumen debajo, como los Ajustes del iPhone. La casa (cuándo no
/// se puede actuar, las temperaturas y el equipo) y las conexiones (la copia en GitHub y Home
/// Assistant, en naranja si hay algo que mirar). Cada cambio dentro se guarda al momento.
struct SettingsScreen: View {
    let model: SettingsModel
    let sync: SyncModel
    let homeAssistant: HomeAssistantModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    var body: some View {
        List {
            Section(SettingsText.houseSection) {
                row(.gaps, SettingsText.gapsRow, systemImage: "moon.zzz", value: model.gapsSummary, id: AccessibilityID.settingsGaps)
                row(.temperatures, SettingsText.temperaturesRow, systemImage: "thermometer.medium", value: model.temperaturesSummary,
                    id: AccessibilityID.settingsTemperatures)
                row(.equipment, SettingsText.equipmentSection, systemImage: "frying.pan", value: model.equipmentSummary,
                    id: AccessibilityID.settingsEquipment)
            }
            Section(SettingsText.connectionsSection) {
                row(.sync, SyncText.section, systemImage: "icloud", value: sync.statusText,
                    warns: sync.hasConflict || sync.statusDetail != nil, id: AccessibilityID.settingsSync)
                    // Un conflicto espera a que se elija dentro: la fila lo señala, como la pestaña.
                    .badge(sync.hasConflict ? 1 : 0)
                row(.homeAssistant, HomeAssistantText.section, systemImage: "house", value: homeAssistant.summary,
                    warns: homeAssistant.hasProblem, id: AccessibilityID.settingsHomeAssistant)
                if let summary = model.remindersSummary { remindersRow(summary) }
            }
        }
        .navigationTitle(TabText.settings)
        // Al abrir Ajustes y al volver a la app: el permiso de las alarmas se cambia fuera.
        .task { await model.refreshReminders() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.refreshReminders() } }
        }
        .navigationDestination(for: SettingsRoute.self) { route in
            switch route {
            case .gaps: GapsScreen(model: model)
            case .temperatures: TemperaturesScreen(model: model)
            case .equipment: EquipmentScreen(model: model)
            case .sync: SyncScreen(sync: sync)
            case .homeAssistant: HomeAssistantScreen(model: homeAssistant)
            }
        }
    }

    /// Una fila: su icono, su nombre y, debajo, el resumen (en naranja si hay algo que mirar). Debajo y
    /// no a la derecha: los resúmenes largos («2 sueltos · 1 olla · 2 moldes de 20 cm») no caben al lado
    /// del nombre y se partían.
    private func row(_ route: SettingsRoute, _ title: String, systemImage: String, value: String, warns: Bool = false,
                     id: String) -> some View {
        NavigationLink(value: route) {
            Label {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                    Text(value)
                        .font(.subheadline)
                        .foregroundStyle(warns ? .orange : .secondary)
                }
            } icon: {
                Image(systemName: systemImage)
            }
            .frame(minHeight: TouchTarget.minimum, alignment: .leading)
        }
        .accessibilityIdentifier(id)
    }

    /// Cómo llegan los avisos. Si pueden no sonar (en naranja), tocarla abre los Ajustes del iPhone
    /// de la app, donde se da el permiso; si suenan, no lleva a ningún sitio.
    @ViewBuilder
    private func remindersRow(_ summary: String) -> some View {
        let label = Label {
            VStack(alignment: .leading, spacing: 3) {
                Text(SettingsText.remindersRow)
                    .foregroundStyle(.primary)
                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(model.remindersWarn ? .orange : .secondary)
            }
        } icon: {
            Image(systemName: "alarm")
        }
        .frame(minHeight: TouchTarget.minimum, alignment: .leading)
        if model.remindersWarn {
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            } label: { label }
                .accessibilityIdentifier(AccessibilityID.settingsReminders)
        } else {
            label
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(AccessibilityID.settingsReminders)
        }
    }
}

/// Un valor del modelo que, al cambiarlo, se guarda (los `Stepper` de Ajustes).
@MainActor
func savingBinding<Value: Sendable>(_ value: Value, set: @escaping @MainActor (Value) async -> Void) -> Binding<Value> {
    Binding(get: { value }, set: { newValue in
        MainActor.assumeIsolated { _ = Task { await set(newValue) } }
    })
}
