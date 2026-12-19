import Application
import Domain
import Observation
import Presentation

/// «Ajustes»: cuándo no se puede (los huecos), la casa por defecto, el horno con la luz y el equipo,
/// cada uno con el resumen de su fila en la pantalla principal.
@MainActor
@Observable
public final class SettingsModel {
    public struct GapRow: Equatable, Sendable, Identifiable {
        public let id: String
        public let name: String
        /// «Todos los días · 23:30 → 07:30».
        public let detail: String

        public init(id: String, name: String, detail: String) {
            self.id = id
            self.name = name
            self.detail = detail
        }
    }

    /// El tamaño de molde que se propone si aún no hay ninguno.
    public static let defaultMoldCentimeters = 20

    private let app: AppModel

    public init(app: AppModel) {
        self.app = app
    }

    private var settings: Settings { app.data.settings }

    // MARK: - La pantalla principal

    /// «Dormir», «2 huecos» o «Ninguno».
    public var gapsSummary: String { SettingsText.gapsSummary(settings.gaps.map(\.name)) }
    /// «21 / 19 °C · horno 27 °C».
    public var temperaturesSummary: String {
        SettingsText.temperaturesSummary(day: home.day, night: home.night, ovenLight: home.ovenLight)
    }
    /// «2 sueltos · 1 olla · 2 moldes de 20 cm».
    public var equipmentSummary: String {
        SettingsText.equipmentSummary(loose: loose, pots: pots, molds: moldCount, centimeters: moldCentimeters)
    }

    // MARK: - Avisos

    /// Cómo llegan los avisos de la horneada; `nil` si aún no se sabe o no hay avisos (la demo). Se
    /// pregunta al abrir «Ajustes» (`refreshReminders`): el permiso se cambia en los Ajustes del iPhone.
    public private(set) var reminderDelivery: ReminderDelivery?

    public func refreshReminders() async {
        reminderDelivery = await app.reminderDelivery()
    }

    /// Lo que dice la fila de los avisos; `nil` (sin fila) si aún no se sabe.
    public var remindersSummary: String? {
        switch reminderDelivery {
        case .alarms: SettingsText.remindersAsAlarms
        case .notifications: SettingsText.remindersAsNotifications
        case .off: SettingsText.remindersOff
        case nil: nil
        }
    }

    /// Si los avisos pueden no sonar: la fila en naranja, y tocarla lleva a dar el permiso.
    public var remindersWarn: Bool {
        reminderDelivery == .notifications || reminderDelivery == .off
    }

    // MARK: - Huecos

    public var gaps: [GapRow] {
        settings.gaps.map { GapRow(id: $0.id, name: $0.name, detail: GapText.line($0.gap)) }
    }

    /// El hueco con ese id, para editarlo.
    public func gap(id: String) -> NamedGap? {
        settings.gaps.first { $0.id == id }
    }

    /// Añade un hueco y devuelve su id («gap-1», «gap-2»…, sin repetir).
    @discardableResult
    public func addGap(name: String, gap: Gap) async -> String {
        var number = 1
        while settings.gaps.contains(where: { $0.id == "gap-\(number)" }) { number += 1 }
        let id = "gap-\(number)"
        await app.update { $0.settings.gaps.append(NamedGap(id: id, name: name, gap: gap)) }
        return id
    }

    public func editGap(id: String, name: String, gap: Gap) async {
        guard self.gap(id: id) != nil else { return }
        await app.update { data in
            guard let index = data.settings.gaps.firstIndex(where: { $0.id == id }) else { return }
            data.settings.gaps[index].name = name
            data.settings.gaps[index].gap = gap
        }
    }

    public func deleteGap(id: String) async {
        guard gap(id: id) != nil else { return }
        await app.update { $0.settings.gaps.removeAll { $0.id == id } }
    }

    // MARK: - Casa y equipo

    /// La casa de día y de noche por defecto (cada plan puede cambiarla) y el horno con la luz.
    public var home: Home { settings.home }
    /// Los panes sueltos que caben a la vez en el horno.
    public var loose: Int { settings.equipment.loose }
    public var pots: Int { settings.equipment.pots }
    public var moldCount: Int { settings.equipment.molds.count }
    /// El tamaño de los moldes (todos iguales); sin moldes, el de por defecto.
    public var moldCentimeters: Int { settings.equipment.molds.first ?? Self.defaultMoldCentimeters }

    public func setHome(day: Double, night: Double) async {
        await app.update { $0.settings.home = Home(day: day, night: night, ovenLight: $0.settings.home.ovenLight) }
    }

    public func setOvenLight(_ celsius: Double) async {
        await app.update { $0.settings.home = Home(day: $0.settings.home.day, night: $0.settings.home.night, ovenLight: celsius) }
    }

    /// Los panes sueltos a la vez (nunca menos de 1: suelto siempre cabe uno).
    public func setLoose(_ count: Int) async {
        await app.update {
            let equipment = $0.settings.equipment
            $0.settings.equipment = Equipment(pots: equipment.pots, molds: equipment.molds, loose: max(1, count))
        }
    }

    /// Las ollas (nunca menos de 0).
    public func setPots(_ count: Int) async {
        await app.update {
            let equipment = $0.settings.equipment
            $0.settings.equipment = Equipment(pots: max(0, count), molds: equipment.molds, loose: equipment.loose)
        }
    }

    /// `count` moldes de `centimeters` cm (nunca menos de 0).
    public func setMolds(count: Int, centimeters: Int) async {
        let molds = Array(repeating: centimeters, count: max(0, count))
        await app.update {
            let equipment = $0.settings.equipment
            $0.settings.equipment = Equipment(pots: equipment.pots, molds: molds, loose: equipment.loose)
        }
    }
}
