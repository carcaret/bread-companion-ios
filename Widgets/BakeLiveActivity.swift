import ActivityKit
import SwiftUI
import WidgetKit

/// La extensión de widget de la app: solo la actividad en directo de la horneada, en la pantalla de
/// bloqueo y en la Dynamic Island. Los textos llegan hechos de la app (`BakeActivityAttributes`).
@main
struct BreadWidgets: WidgetBundle {
    var body: some Widget {
        BakeLiveActivity()
    }
}

struct BakeLiveActivity: Widget {
    /// El marrón de la maqueta, el del icono.
    static let brown = Color(red: 0x9A / 255, green: 0x5B / 255, blue: 0x2E / 255)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BakeActivityAttributes.self) { context in
            LockScreenView(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(nil)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "oven").foregroundStyle(Self.brown)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Countdown(state: context.state).font(.headline.monospacedDigit())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.nextText).font(.headline)
                        Text(context.state.readyText).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                Image(systemName: "oven").foregroundStyle(Self.brown)
            } compactTrailing: {
                Countdown(state: context.state).monospacedDigit().frame(maxWidth: 56)
            } minimal: {
                Image(systemName: "oven").foregroundStyle(Self.brown)
            }
        }
    }
}

/// Pantalla de bloqueo: el pan y su hora de listo, el siguiente paso y la cuenta atrás hasta él.
private struct LockScreenView: View {
    let attributes: BakeActivityAttributes
    let state: BakeActivityAttributes.ContentState

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "oven")
                .font(.title2)
                .foregroundStyle(BakeLiveActivity.brown)
            VStack(alignment: .leading, spacing: 2) {
                Text(attributes.recipe).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                Text(state.nextText).font(.headline).lineLimit(2)
                Text(state.readyText).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Countdown(state: state).font(.title3.monospacedDigit().weight(.semibold))
        }
        .padding()
    }
}

/// La cuenta atrás hasta el siguiente paso, que avanza sola sin la app; a su hora, «Ahora».
private struct Countdown: View {
    let state: BakeActivityAttributes.ContentState

    var body: some View {
        if let nextAt = state.nextAt, nextAt > .now {
            Text(timerInterval: Date.now...nextAt, countsDown: true)
                .multilineTextAlignment(.trailing)
        } else if state.nextAt != nil {
            Text(state.nowText)
        }
    }
}
