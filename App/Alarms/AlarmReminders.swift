import AlarmKit
import Application
import CryptoKit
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
///
/// Cada alarma lleva un id sacado de su aviso (paso, hora y textos): al reprogramar, las que no
/// cambian se quedan como están, las nuevas se programan antes de quitar las que sobran y nunca hay
/// un rato sin alarma. Una que está sonando no se quita: se para desde su botón.
@MainActor
final class AlarmReminders: Reminders {
    /// AlarmKit pide un tipo de metadatos; las alarmas del pan no llevan ninguno.
    struct Metadata: AlarmMetadata {}

    private let fallback: any Reminders
    /// Si la última vez no se pudieron programar las alarmas y los avisos fueron como notificaciones.
    private var schedulingFailed = false

    init(fallback: any Reminders) {
        self.fallback = fallback
    }

    func replace(with reminders: [Reminder]) async {
        guard !reminders.isEmpty else {
            Self.cancelOurAlarms(except: [])
            await fallback.replace(with: [])
            return
        }
        guard await Self.isAuthorized() else {
            Self.cancelOurAlarms(except: [])
            await fallback.replace(with: reminders)
            return
        }
        let wanted = Set(reminders.map(Self.alarmID(for:)))
        var scheduled = await Self.scheduleMissing(reminders)
        if !scheduled {
            // Puede que no quepan junto a las que sobran: fuera esas y otra vez.
            Self.cancelOurAlarms(except: wanted)
            scheduled = await Self.scheduleMissing(reminders)
        }
        schedulingFailed = !scheduled
        if scheduled {
            Self.cancelOurAlarms(except: wanted)
            await fallback.replace(with: [])
        } else {
            // Sin sitio para más alarmas u otro fallo: todo como notificaciones, para no dejar
            // la horneada a medias entre alarmas y avisos.
            Self.cancelOurAlarms(except: [])
            await fallback.replace(with: reminders)
        }
    }

    func delivery() async -> ReminderDelivery? {
        switch AlarmManager.shared.authorizationState {
        case .authorized where !schedulingFailed: return .alarms
        case .notDetermined: return nil
        default: return await fallback.delivery()
        }
    }

    // `AlarmManager` no es `Sendable`: se usa `shared` dentro de cada función, fuera del actor
    // principal, en vez de guardarlo y pasarlo de un lado a otro.

    /// Quita las alarmas de esta app (`alarms` solo da las suyas: todas son de la horneada) salvo las
    /// de `kept` y las que están sonando.
    private nonisolated static func cancelOurAlarms(except kept: Set<UUID>) {
        let manager = AlarmManager.shared
        for alarm in (try? manager.alarms) ?? [] where !kept.contains(alarm.id) && alarm.state != .alerting {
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

    /// Programa las que aún no están; false si alguna falla.
    private nonisolated static func scheduleMissing(_ reminders: [Reminder]) async -> Bool {
        let manager = AlarmManager.shared
        let existing = Set(((try? manager.alarms) ?? []).map(\.id))
        do {
            for reminder in reminders where !existing.contains(alarmID(for: reminder)) {
                _ = try await manager.schedule(id: alarmID(for: reminder), configuration: configuration(for: reminder))
            }
            return true
        } catch {
            return false
        }
    }

    /// El id de la alarma de un aviso: el mismo mientras no cambien su paso, su hora ni sus textos.
    private nonisolated static func alarmID(for reminder: Reminder) -> UUID {
        let key = "\(reminder.id)|\(reminder.at.secondsSinceEpoch)|\(reminder.title)|\(reminder.body)"
        let digest = Array(SHA256.hash(data: Data(key.utf8)))
        return digest.withUnsafeBufferPointer { NSUUID(uuidBytes: $0.baseAddress) as UUID }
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
