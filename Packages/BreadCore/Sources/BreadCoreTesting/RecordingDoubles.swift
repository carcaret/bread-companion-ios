import Application

/// Doble de los avisos: apunta cada sustitución, en orden.
@MainActor
public final class RecordingReminders: Reminders {
    /// Cada lista con la que se sustituyeron los avisos; la última es la que queda programada.
    public private(set) var replacements: [[Reminder]] = []

    public init() {}

    public func replace(with reminders: [Reminder]) async {
        replacements.append(reminders)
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
