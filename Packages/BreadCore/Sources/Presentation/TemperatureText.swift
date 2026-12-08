/// Las temperaturas medidas (las del termómetro del horno), con una cifra decimal y coma: «26,4 °C».
/// Las del plan van en grados enteros (`NewPlanText.celsius`).
public enum TemperatureText {
    /// «26,4 °C»; sin decimal si es redonda: «27 °C».
    public static func measured(_ celsius: Double) -> String {
        let tenths = Int((celsius * 10).rounded())
        let sign = tenths < 0 ? "-" : ""
        let whole = abs(tenths) / 10
        let decimal = abs(tenths) % 10
        return decimal == 0 ? "\(sign)\(whole) °C" : "\(sign)\(whole),\(decimal) °C"
    }
}
