import Domain

/// La temperatura media de una espera en el horno con la luz de una horneada, para guardarla
/// (`BreadData.recordOvenLight`).
public struct OvenLightMeasurement: Hashable, Sendable {
    public let bakeID: String
    public let stepID: StepID
    public let celsius: Double

    public init(bakeID: String, stepID: StepID, celsius: Double) {
        self.bakeID = bakeID
        self.stepID = stepID
        self.celsius = celsius
    }
}

/// El horno con la luz con Home Assistant: el termostato lo hace el usuario a mano (enciende y apaga
/// la luz) y el aviso de temperatura de Home Assistant le dice cuándo. La app pone ese aviso a la
/// temperatura del plan cuando entra algo al horno y lo quita cuando sale todo
/// (`BakeEngine.ovenLightTarget`); lee el termómetro para enseñarlo, y al acabar cada espera guarda
/// la temperatura media que midió. Sin configurar, o sin respuesta de Home Assistant, no hace nada:
/// el pan sigue igual, y lo que no se pudo hacer se vuelve a intentar en el siguiente cambio o al
/// volver a la app.
public actor OvenThermostat {
    /// Lo que hay que hacerle al aviso.
    enum AlertChange: Equatable {
        case arm(Double)
        case disarm
    }

    /// Solo se miden las esperas que acabaron hace menos de esto: Home Assistant borra el historial
    /// pasado un tiempo (30 días en la casa; 10 si no se cambia), y lo de antes no tiene medida.
    static let measurableDays = 10

    private let settingsStore: any HomeAssistantSettingsStore
    private let credentials: any CredentialStore
    private let home: any HomeAssistant
    private var settings = HomeAssistantSettings()
    private var token: String?
    private var isLoaded = false
    private var loading: Task<(HomeAssistantSettings, String?), Never>?

    public init(settings: any HomeAssistantSettingsStore, credentials: any CredentialStore, home: any HomeAssistant) {
        settingsStore = settings
        self.credentials = credentials
        self.home = home
    }

    /// Lo guardado: dónde está Home Assistant y el token.
    public var configuration: (connection: HomeAssistantConnection?, token: String?) {
        get async {
            await load()
            return (settings.connection, token)
        }
    }

    /// «Guardar y probar»: guarda dónde está y el token (al Llavero) y lee el termómetro: lo que marca
    /// o por qué no se pudo. Lanza si no se pudo guardar.
    public func configure(_ connection: HomeAssistantConnection, token newToken: String) async throws -> Result<Double, RemoteError> {
        await load()
        try await credentials.setToken(newToken)
        token = newToken
        settings.connection = connection
        try await settingsStore.save(settings)
        do {
            return .success(try await home.temperature(connection, token: newToken))
        } catch {
            return .failure(error)
        }
    }

    /// Lo que marca ahora el termómetro, o por qué no se sabe; `nil` sin configurar.
    public func temperature() async -> Result<Double, RemoteError>? {
        guard let (connection, token) = await ready() else { return nil }
        do {
            return .success(try await home.temperature(connection, token: token))
        } catch {
            return .failure(error)
        }
    }

    /// Pone el aviso a la temperatura del plan si hay algo dentro del horno con la luz, o quita el que
    /// puso la app si ya no hay nada (`change`).
    public func follow(_ bake: Bake?) async {
        guard let (connection, token) = await ready(),
              let change = Self.change(armed: settings.armedCelsius, wanted: BakeEngine.ovenLightTarget(bake))
        else { return }
        do {
            switch change {
            case .arm(let celsius):
                try await home.setAlert(connection, token: token, celsius: celsius)
                settings.armedCelsius = celsius
            case .disarm:
                try await home.clearAlert(connection, token: token)
                settings.armedCelsius = nil
            }
        } catch {
            return
        }
        // Si no se pudo guardar, la próxima vez lo vuelve a intentar desde lo que recuerda ahora.
        try? await settingsStore.save(settings)
    }

    /// Las medias que faltan de las esperas ya acabadas (`pending`), con lo que midió el termómetro;
    /// las que no tienen lecturas se quedan sin media y se vuelven a pedir la próxima vez.
    public func measure(_ data: BreadData, now: Instant) async -> [OvenLightMeasurement] {
        let pending = Self.pending(data, now: now)
        guard !pending.isEmpty, let (connection, token) = await ready() else { return [] }
        var measured: [OvenLightMeasurement] = []
        for (bakeID, stay) in pending {
            guard let until = stay.until,
                  let readings = try? await home.readings(connection, token: token, from: stay.from, to: until),
                  let celsius = stay.meanCelsius(readings)
            else { continue }
            measured.append(OvenLightMeasurement(bakeID: bakeID, stepID: stay.stepID, celsius: celsius))
        }
        return measured
    }

    // MARK: - Reglas

    /// Qué hacer con el aviso: ponerlo a `wanted` si hay algo dentro y la app no lo ha puesto a esa
    /// temperatura (si lo puso y el usuario lo quitó, no se vuelve a poner); quitarlo si no hay nada
    /// dentro y lo puso la app; si no, nada.
    static func change(armed: Double?, wanted: Double?) -> AlertChange? {
        switch (armed, wanted) {
        case (let armed, let wanted?) where armed != wanted: .arm(wanted)
        case (_?, nil): .disarm
        default: nil
        }
    }

    /// Las esperas que ya han salido del horno con la luz y aún no tienen media, de la horneada en
    /// curso y del historial, si salieron hace menos de `measurableDays`.
    static func pending(_ data: BreadData, now: Instant) -> [(bakeID: String, stay: OvenLightStay)] {
        let oldest = now.adding(minutes: -measurableDays * 24 * 60)
        return ([data.activeBake].compactMap { $0 } + data.history).flatMap { bake in
            BakeEngine.ovenLightStays(bake).compactMap { stay -> (bakeID: String, stay: OvenLightStay)? in
                guard let until = stay.until, until.secondsSinceEpoch >= oldest.secondsSinceEpoch,
                      until.secondsSinceEpoch <= now.secondsSinceEpoch, bake.ovenLightCelsius[stay.stepID] == nil
                else { return nil }
                return (bake.id, stay)
            }
        }
    }

    // MARK: - Privado

    /// Lee lo guardado la primera vez; si no se puede leer, sigue sin configurar. Las llamadas que
    /// llegan mientras se lee (el actor deja pasar otra mientras espera) esperan a esa misma lectura,
    /// y solo la primera que vuelve la apunta: no pisa lo que se haya cambiado después.
    private func load() async {
        guard !isLoaded else { return }
        let task = loading ?? Task { [settingsStore, credentials] in
            ((try? await settingsStore.load()) ?? HomeAssistantSettings(), try? await credentials.token())
        }
        loading = task
        let (savedSettings, savedToken) = await task.value
        guard !isLoaded else { return }
        settings = savedSettings
        token = savedToken
        isLoaded = true
    }

    /// Dónde está Home Assistant y el token, si está configurado.
    private func ready() async -> (HomeAssistantConnection, String)? {
        await load()
        guard let connection = settings.connection, let token, !token.isEmpty else { return nil }
        return (connection, token)
    }
}
