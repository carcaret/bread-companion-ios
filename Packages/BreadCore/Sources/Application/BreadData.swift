import Domain

/// Un hueco recurrente con nombre («Dormir»), que el usuario puede cambiar.
public struct NamedGap: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public var name: String
    public var gap: Gap

    public init(id: String, name: String, gap: Gap) {
        self.id = id
        self.name = name
        self.gap = gap
    }
}

/// Los ajustes de la casa: huecos, temperaturas y utensilios.
public struct Settings: Codable, Sendable, Equatable {
    public var gaps: [NamedGap]
    public var home: Home
    public var equipment: Equipment

    public init(gaps: [NamedGap], home: Home, equipment: Equipment) {
        self.gaps = gaps
        self.home = home
        self.equipment = equipment
    }
}

/// Todo lo que guarda la app: las masas madre, lo aprendido de la levadura, los ajustes, la
/// horneada en curso y el historial (la más reciente primero).
public struct BreadData: Codable, Sendable, Equatable {
    public var starters: [StarterState]
    public var yeastFactor: Double
    public var settings: Settings
    public var activeBake: Bake?
    public var history: [Bake]

    public init(starters: [StarterState], yeastFactor: Double, settings: Settings, activeBake: Bake?, history: [Bake]) {
        self.starters = starters
        self.yeastFactor = yeastFactor
        self.settings = settings
        self.activeBake = activeBake
        self.history = history
    }

    /// El primer arranque: sin masas madre, la levadura sin aprender, dormir de 23:30 a 7:30 todos
    /// los días, 21 °C de día y 19 °C de noche, el horno con luz a 27 °C, una olla y dos moldes de 20 cm.
    public static let initial = BreadData(
        starters: [],
        yeastFactor: 1,
        settings: Settings(
            gaps: [NamedGap(id: "sleep", name: "Dormir",
                            gap: Gap(weekdays: [1, 2, 3, 4, 5, 6, 7], start: TimeOfDay(hour: 23, minute: 30), end: TimeOfDay(hour: 7, minute: 30)))],
            home: Home(day: 21, night: 19, ovenLight: 27),
            equipment: Equipment(pots: 1, molds: [20, 20])
        ),
        activeBake: nil,
        history: []
    )

    /// Empieza una horneada: pasa a ser la activa.
    public mutating func start(_ bake: Bake) {
        activeBake = bake
    }

    /// Sustituye la horneada activa (tras marcar un paso, responder un control o replanificar).
    public mutating func replaceActive(_ bake: Bake) {
        activeBake = bake
    }

    /// Termina la horneada activa: aprende de ella (`SpeedLearning`), guarda la nota y la pasa al
    /// principio del historial. Las masas madre aprendidas sustituyen a las de los datos con el mismo
    /// id; las que se añadieron durante la horneada se conservan. Sin horneada activa, no hace nada.
    public mutating func finishActiveBake(note: String?) {
        guard var bake = activeBake else { return }
        let learned = SpeedLearning.learn(from: bake)
        starters = starters.map { current in learned.starters.first { $0.id == current.id } ?? current }
        yeastFactor = learned.yeastFactor
        bake.note = note
        history.insert(bake, at: 0)
        activeBake = nil
    }

    /// Añade una masa madre y devuelve su id: «trigo», «centeno», «trigo-2»…
    public mutating func addStarter(kind: FermentKind, grams: Double, lastRefreshed: LocalDate) -> String {
        let base: String
        switch kind {
        case .wheatStarter: base = "trigo"
        case .ryeStarter: base = "centeno"
        default: base = kind.rawValue
        }
        var id = base
        var number = 2
        while starters.contains(where: { $0.id == id }) {
            id = "\(base)-\(number)"
            number += 1
        }
        starters.append(StarterState(id: id, kind: kind, grams: grams, hydration: 1, lastRefreshed: lastRefreshed, factor: 1))
        return id
    }

    /// Quita una masa madre. `false` (y no la quita) si no existe o es la que usa la horneada activa.
    public mutating func removeStarter(id: String) -> Bool {
        guard starters.contains(where: { $0.id == id }), !isUsedByActiveBake(id) else { return false }
        starters.removeAll { $0.id == id }
        return true
    }

    /// La masa madre del plan de la horneada activa es la primera del tipo de fermento pedido.
    private func isUsedByActiveBake(_ id: String) -> Bool {
        guard let request = activeBake?.request, request.ferment.isStarter else { return false }
        return request.starters.first { $0.kind == request.ferment }?.id == id
    }
}
