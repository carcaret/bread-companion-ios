import AlarmKit
import Application
import Domain
import Foundation
import SwiftUI

/// Los avisos de la horneada como alarmas de verdad (AlarmKit): suenan y vibran como las del Reloj,
/// también con el iPhone en silencio o en Concentración, y se paran desde la pantalla completa.
///
/// Está en la app y no en `AppleAdapters` porque AlarmKit pide un `Color` de SwiftUI.
///
/// La primera vez que hay avisos que programar pide permiso. Si se niega (o AlarmKit falla), los
/// mismos avisos van como notificaciones normales (`fallback`); nunca los dos a la vez.
@MainActor
final class AlarmReminders: Reminders {
    /// AlarmKit pide un tipo de metadatos; las alarmas del pan no llevan ninguno.
    struct Metadata: AlarmMetadata {}

    private let fallback: any Reminders

    init(fallback: any Reminders) {
        self.fallback = fallback
    }

    func replace(with reminders: [Reminder]) async {
        Self.cancelOurAlarms()
        guard !reminders.isEmpty else {
            await fallback.replace(with: [])
            return
        }
        guard await Self.isAuthorized() else {
            await fallback.replace(with: reminders)
            return
        }
        if await Self.schedule(reminders) {
            await fallback.replace(with: [])
        } else {
            // Sin sitio para más alarmas u otro fallo: todo como notificaciones, para no dejar
            // la horneada a medias entre alarmas y avisos.
            Self.cancelOurAlarms()
            await fallback.replace(with: reminders)
        }
    }

    // `AlarmManager` no es `Sendable`: se usa `shared` dentro de cada función, fuera del actor
    // principal, en vez de guardarlo y pasarlo de un lado a otro.

    /// `alarms` solo da las de esta app: todas son de la horneada.
    private nonisolated static func cancelOurAlarms() {
        let manager = AlarmManager.shared
        for alarm in (try? manager.alarms) ?? [] {
            try? manager.cancel(id: alarm.id)
        }
    }

    private nonisolated static func isAuthorized() async -> Bool {
        let manager = AlarmManager.shared
        switch manager.authorizationState {
        case .authorized: return true
        case .denied: return false
        case .notDetermined: return (try? await manager.requestAuthorization()) == .authorized
        @unknown default: return false
        }
    }

    /// Programa todas; false si alguna falla.
    private nonisolated static func schedule(_ reminders: [Reminder]) async -> Bool {
        let manager = AlarmManager.shared
        do {
            for reminder in reminders {
                _ = try await manager.schedule(id: UUID(), configuration: configuration(for: reminder))
            }
            return true
        } catch {
            return false
        }
    }

    /// Una alarma a la hora del paso, con su título («Amasar», «¿Está lista la masa madre?») y lo
    /// primero que hace falta. Se para con el botón del sistema.
    private nonisolated static func configuration(for reminder: Reminder) -> AlarmManager.AlarmConfiguration<Metadata> {
        let date = Date(timeIntervalSince1970: TimeInterval(reminder.at.secondsSinceEpoch))
        let title = LocalizedStringResource(stringLiteral: "\(reminder.title) · \(reminder.body)")
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: title)
        } else {
            alert = AlarmPresentation.Alert(
                title: title,
                stopButton: AlarmButton(text: "Parar", textColor: .white, systemImageName: "stop.circle")
            )
        }
        let attributes = AlarmAttributes<Metadata>(presentation: AlarmPresentation(alert: alert), tintColor: .accentColor)
        return .alarm(schedule: .fixed(date), attributes: attributes)
    }
}
