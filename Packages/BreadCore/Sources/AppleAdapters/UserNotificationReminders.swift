#if canImport(UserNotifications)
import Application
import Domain
import Foundation
@preconcurrency import UserNotifications

/// Los avisos de la horneada como notificaciones locales del iPhone, con el sonido por defecto. Se
/// pide permiso la primera vez que hay avisos que programar (no al abrir la app). Solo toca los
/// suyos: los que empiezan por `pan-`.
@MainActor
public final class UserNotificationReminders: Reminders {
    static let prefix = "pan-"

    private let center: UNUserNotificationCenter
    /// Si ya se pidió permiso en esta ejecución: iOS solo pregunta una vez, pero así no se pide en
    /// cada cambio.
    private var authorized: Bool?

    public init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    public func replace(with reminders: [Reminder]) async {
        let pending = await center.pendingNotificationRequests()
        let ours = pending.map(\.identifier).filter { $0.hasPrefix(Self.prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ours)
        guard !reminders.isEmpty, await isAuthorized() else { return }
        for reminder in reminders {
            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = reminder.body
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: Self.components(reminder.at), repeats: false)
            let request = UNNotificationRequest(identifier: Self.prefix + reminder.id, content: content, trigger: trigger)
            try? await center.add(request)
        }
    }

    public func delivery() async -> ReminderDelivery? {
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: .notifications
        case .denied: .off
        case .notDetermined: nil
        @unknown default: nil
        }
    }

    private func isAuthorized() async -> Bool {
        if let authorized { return authorized }
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        authorized = granted
        return granted
    }

    /// La fecha y la hora locales del aviso en el calendario del iPhone.
    private static func components(_ instant: Instant) -> DateComponents {
        let date = Date(timeIntervalSince1970: TimeInterval(instant.secondsSinceEpoch))
        return Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
    }
}
#endif
