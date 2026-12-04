import Presentation
import SwiftUI

/// «Hoy» sin horneada en curso: lo dice y ofrece empezar un pan.
struct EmptyToday: View {
    let startBake: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(TodayText.noBake, systemImage: "oven")
        } description: {
            Text(TodayText.noBakeMessage)
        } actions: {
            Button(TodayText.startBake, action: startBake)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier(AccessibilityID.todayStartBake)
        }
    }
}

/// «Nuevo plan», por ahora un marcador: la pantalla llega en la tarea siguiente del plan.
struct NewPlanPlaceholder: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(TodayText.newPlan, systemImage: "hammer", description: Text("En construcción"))
                .navigationTitle(TodayText.newPlan)
        }
    }
}
