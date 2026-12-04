#if canImport(UserNotifications)
import Foundation
@preconcurrency import UserNotifications

/// Con la app abierta, iOS no enseña ni hace sonar un aviso local salvo que su delegado lo pida.
/// Este lo pide: banner, sonido y en el centro de notificaciones, para que quien está mirando la
/// guía o los pasos se entere de que toca amasar o mirar la masa. Se pone como delegado al crearlo;
/// el centro no lo retiene, así que quien lo crea lo guarda mientras viva la app.
public final class ForegroundReminderPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    /// Cómo se enseña un aviso con la app abierta.
    static let options: UNNotificationPresentationOptions = [.banner, .sound, .list]

    public init(center: UNUserNotificationCenter = .current()) {
        super.init()
        center.delegate = self
    }

    public func userNotificationCenter(_ center: UNUserNotificationCenter,
                                       willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        Self.options
    }
}
#endif
