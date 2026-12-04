import Domain
import Foundation
import SwiftUI

extension Binding where Value == Date {
    /// Un selector de fecha sobre un `LocalDate`: el día que elige el usuario, en la zona de las
    /// pantallas (`RootView`). El día se enseña a mediodía, lejos de cualquier cambio de hora.
    init(localDate: Binding<LocalDate>, timeZone: TimeZone) {
        let calendar = Calendar.gregorian(in: timeZone)
        self.init(
            get: {
                let date = localDate.wrappedValue
                return calendar.date(from: DateComponents(year: date.year, month: date.month, day: date.day, hour: 12)) ?? .now
            },
            set: { newValue in
                let parts = calendar.dateComponents([.year, .month, .day], from: newValue)
                if let year = parts.year, let month = parts.month, let day = parts.day,
                   let date = LocalDate(year: year, month: month, day: day) {
                    localDate.wrappedValue = date
                }
            }
        )
    }

    /// Un selector de hora sobre un `TimeOfDay` (sin día): la hora de un día fijo de invierno, en la
    /// zona de las pantallas.
    init(timeOfDay: Binding<TimeOfDay>, timeZone: TimeZone) {
        let calendar = Calendar.gregorian(in: timeZone)
        self.init(
            get: {
                let time = timeOfDay.wrappedValue
                return calendar.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: time.hour, minute: time.minute)) ?? .now
            },
            set: { newValue in
                let parts = calendar.dateComponents([.hour, .minute], from: newValue)
                timeOfDay.wrappedValue = TimeOfDay(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
            }
        )
    }
}

private extension Calendar {
    static func gregorian(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}
