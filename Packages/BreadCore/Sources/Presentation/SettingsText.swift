/// Los textos de «Ajustes»: la pantalla principal (una fila por pantalla, con su resumen), los
/// huecos, las temperaturas de la casa y del horno con la luz, y el equipo. Los del editor de huecos
/// están en `GapText`; los de las conexiones, en `SyncText` y `HomeAssistantText`.
public enum SettingsText {
    // La pantalla principal
    public static let houseSection = "Casa"
    public static let connectionsSection = "Conexiones"
    public static let gapsRow = "Cuándo no puedo"
    public static let temperaturesRow = "Temperaturas"

    /// Los huecos, en su fila: el nombre si hay uno («Dormir»), cuántos si hay más, «Ninguno» si no hay.
    public static func gapsSummary(_ names: [String]) -> String {
        switch names.count {
        case 0: "Ninguno"
        case 1: names[0]
        default: "\(names.count) huecos"
        }
    }

    /// Las temperaturas, en su fila: «21 / 19 °C · horno 27 °C» (casa de día y de noche, y el horno
    /// con la luz).
    public static func temperaturesSummary(day: Double, night: Double, ovenLight: Double) -> String {
        "\(Int(day.rounded())) / \(celsius(night)) · horno \(celsius(ovenLight))"
    }

    /// El equipo, en su fila: «2 sueltos · 1 olla · 2 moldes de 20 cm»; lo que no hay no sale (suelto
    /// siempre cabe uno).
    public static func equipmentSummary(loose: Int, pots: Int, molds: Int, centimeters: Int) -> String {
        var parts = [loose == 1 ? "1 suelto" : "\(loose) sueltos"]
        if pots > 0 { parts.append(pots == 1 ? "1 olla" : "\(pots) ollas") }
        if molds > 0 { parts.append((molds == 1 ? "1 molde" : "\(molds) moldes") + " de \(self.centimeters(centimeters))") }
        return parts.joined(separator: " · ")
    }

    /// Cómo llegan los avisos de la horneada, en su fila. Si no es como alarma, la fila lleva a los
    /// Ajustes del iPhone para dar el permiso.
    public static let remindersRow = "Avisos"
    public static let remindersAsAlarms = "Alarmas: suenan también en silencio"
    public static let remindersAsNotifications = "Notificaciones: con el iPhone en silencio no suenan. Toca para permitir las alarmas"
    public static let remindersOff = "Sin permiso: no avisan. Toca para permitirlos"

    // Las pantallas
    public static let gapsSection = "Cuándo no puedo actuar"
    public static let addGap = "Añadir hueco"
    public static let homeDay = "Casa de día"
    public static let homeNight = "Casa de noche"
    public static let ovenLight = PlaceText.ovenLight
    /// Debajo de los sitios: la casa es solo la propuesta de cada plan.
    public static let homeFooter = "Cada plan empieza con estas temperaturas de casa, y en él puedes cambiarlas."
    public static let equipmentSection = "Equipo"
    public static let loose = "Panes sueltos a la vez"
    public static let pots = "Ollas de hierro"
    public static let molds = "Moldes"
    public static let moldSize = "Tamaño de los moldes"
    public static let delete = "Borrar"

    /// «2 × 20 cm»; sin moldes, «Ninguno».
    public static func molds(count: Int, centimeters: Int) -> String {
        count > 0 ? "\(count) × \(self.centimeters(centimeters))" : "Ninguno"
    }

    /// «20 cm».
    public static func centimeters(_ value: Int) -> String {
        "\(value) cm"
    }

    /// «21 °C».
    public static func celsius(_ value: Double) -> String {
        NewPlanText.celsius(value)
    }
}
