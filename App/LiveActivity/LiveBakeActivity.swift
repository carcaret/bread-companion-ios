import ActivityKit
import Application
import Domain
import Foundation

/// La actividad en directo de la horneada (ActivityKit): una por horneada, que se pone al día tras
/// cada cambio y se quita al terminarla. Solo la actualiza la app, sin notificaciones push.
///
/// iOS la quita sola a las 8 horas: cuando la app vuelve a ponerla al día (al abrirla o tras un
/// cambio), si ya no está activa, crea otra.
@MainActor
final class LiveBakeActivity: BakeActivity {
    func show(_ status: BakeStatus?) async {
        let current = Activity<BakeActivityAttributes>.activities
        guard let status else {
            for activity in current { await activity.end(nil, dismissalPolicy: .immediate) }
            return
        }
        let content = ActivityContent(state: Self.state(status), staleDate: nil)
        var updated = false
        for activity in current {
            if !updated, activity.attributes.bakeID == status.bakeID, activity.activityState == .active {
                await activity.update(content)
                updated = true
            } else {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        guard !updated, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        _ = try? Activity.request(attributes: BakeActivityAttributes(bakeID: status.bakeID, recipe: status.recipe),
                                  content: content, pushType: nil)
    }

    private static func state(_ status: BakeStatus) -> BakeActivityAttributes.ContentState {
        .init(readyText: status.readyText, nextText: status.nextText,
              nextAt: status.nextAt.map { Date(timeIntervalSince1970: TimeInterval($0.secondsSinceEpoch)) },
              nowText: status.nowText)
    }
}
