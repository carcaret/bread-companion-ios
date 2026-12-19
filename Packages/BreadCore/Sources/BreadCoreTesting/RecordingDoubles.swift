import Application

/// Doble de los avisos: apunta cada sustitución, en orden.
@MainActor
public final class RecordingReminders: Reminders {
    /// Cada lista con la que se sustituyeron los avisos; la última es la que queda programada.
    public private(set) var replacements: [[Reminder]] = []
    /// Lo que contesta `delivery()`.
    public var currentDelivery: ReminderDelivery?

    public init(delivery: ReminderDelivery? = .alarms) {
        currentDelivery = delivery
    }

    public func replace(with reminders: [Reminder]) async {
        replacements.append(reminders)
    }

    public func delivery() async -> ReminderDelivery? {
        currentDelivery
    }
}

/// Doble del portapapeles: apunta cada texto copiado, en orden.
@MainActor
public final class RecordingClipboard: Clipboard {
    public private(set) var copied: [String] = []

    public init() {}

    public func copy(_ text: String) {
        copied.append(text)
    }
}

/// Doble de la actividad en directo: apunta cada estado enseñado, en orden (`nil` = quitada).
@MainActor
public final class RecordingBakeActivity: BakeActivity {
    public private(set) var shown: [BakeStatus?] = []

    public init() {}

    public func show(_ status: BakeStatus?) async {
        shown.append(status)
    }
}
