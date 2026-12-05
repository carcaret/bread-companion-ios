/// Los textos de «Ajustes»: los huecos, la casa por defecto, el horno con la luz y el equipo. Los
/// del editor de huecos están en `GapText`.
public enum SettingsText {
    public static let gapsSection = "Cuándo no puedo actuar"
    public static let addGap = "Añadir hueco"
    public static let homeSection = "Sitios"
    public static let homeDay = "Casa de día"
    public static let homeNight = "Casa de noche"
    public static let ovenLight = "Horno apagado con la luz"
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
