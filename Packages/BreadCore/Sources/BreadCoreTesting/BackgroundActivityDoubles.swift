import Application

/// Doble de la tarea en segundo plano: hace el trabajo y cuenta cuántas veces se pidió tiempo.
public actor RecordingBackgroundActivity: BackgroundActivity {
    public private(set) var runs = 0

    public init() {}

    public func run(_ work: @escaping @Sendable () async -> Void) async {
        runs += 1
        await work()
    }
}
