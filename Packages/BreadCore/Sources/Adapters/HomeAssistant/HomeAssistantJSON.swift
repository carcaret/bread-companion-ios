import Domain
import Foundation

/// Lo que se lee y escribe en las respuestas de la API REST de Home Assistant.
enum HomeAssistantJSON {
    /// Los grados de `/api/states/<sensor>`: `{"state": "26.4", …}`. `nil` si no es un número
    /// (`unavailable`, `unknown`: el termómetro sin pilas o sin conexión).
    static func celsius(state body: Data) -> Double? {
        guard let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              let state = object["state"] as? String
        else { return nil }
        return number(state)
    }

    /// Las lecturas de `/api/history/period` con `minimal_response`: una lista por entidad, cada una
    /// con `state` y `last_changed`. Las que no son un número (sin pilas) no cuentan. `nil` si no es
    /// eso; sin lecturas en ese rato, la lista vacía (Home Assistant da `[]`).
    static func readings(history body: Data) -> [TemperatureReading]? {
        guard let lists = try? JSONSerialization.jsonObject(with: body) as? [[[String: Any]]] else { return nil }
        return (lists.first ?? []).compactMap { entry in
            guard let state = entry["state"] as? String, let celsius = number(state),
                  let changed = entry["last_changed"] as? String, let at = instant(changed)
            else { return nil }
            return TemperatureReading(at: at, celsius: celsius)
        }
    }

    /// El instante como lo pide Home Assistant en la ruta y en `end_time`: en UTC, sin fracciones
    /// («2026-10-02T09:30:00Z»; sin el «+» de una diferencia, que en una URL sería un espacio).
    static func timestamp(_ instant: Instant) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(instant.secondsSinceEpoch)))
    }

    /// «2026-10-02T09:30:12.345678+00:00» (los segundos sueltos se descartan), en UTC.
    static func instant(_ text: String) -> Instant? {
        // Sin la fracción de segundo, que no hace falta y que no todas las versiones de Foundation leen.
        var plain = text
        if let dot = text.firstIndex(of: ".") {
            let zone = text[dot...].dropFirst().drop { $0.isNumber }
            plain = String(text[..<dot]) + zone
        }
        guard let date = ISO8601DateFormatter().date(from: plain) else { return nil }
        return Instant(secondsSinceEpoch: Int(date.timeIntervalSince1970), utcOffsetSeconds: 0)
    }

    private static func number(_ text: String) -> Double? {
        guard let value = Double(text), value.isFinite else { return nil }
        return value
    }
}
