import Application
import BreadCoreTesting
import Domain
import Testing

// La sincronización de gym-companion-ios (`TrainingRepositorySyncTests` y `TrainingRepositoryTests`,
// que vienen de los e2e de su PWA), sin lo del entreno: lo que en gym es "no subir durante el
// entreno" aquí no existe, cada cambio se sube a los 500 ms.

private typealias F = SyncFixtures

@Suite("Datos con copia en GitHub: arranque y cambios", .timeLimit(.minutes(1)))
struct BreadRepositoryTests {
    @Test("sin GitHub configurado, el estado es desactivado y no se toca la red")
    func disabled() async throws {
        let harness = SyncHarness(configured: false)
        let repository = harness.repository()
        _ = try await repository.start()
        #expect(await repository.status == SyncStatus(state: .disabled))
        #expect(await repository.synchronize() == .nothing)
        try await repository.update(F.yeast(1.3))
        await repository.flush()
        #expect(await harness.remote.fetches == 0)
        #expect(await harness.remote.pushAttempts == 0)
        #expect(await repository.status.state == .disabled)
        #expect(await harness.savedLocally == F.yeast(1.3))
    }

    @Test("al arrancar da lo guardado; sin nada guardado ni GitHub, los datos iniciales, sin guardarlos")
    func start() async throws {
        #expect(try await SyncHarness().repository().start() == F.base)
        let fresh = SyncHarness(local: nil, configured: false)
        #expect(try await fresh.repository().start() == .initial)
        #expect(await fresh.local.saves == 0)
    }

    @Test("con lo guardado ilegible, arrancar lanza (no se machaca)")
    func unreadableThrows() async throws {
        let harness = SyncHarness()
        await harness.local.fail(loading: true)
        await #expect(throws: (any Error).self) { try await harness.repository().start() }
    }

    @Test("con el sync.json ilegible, arrancar lanza: si no, lo pendiente se olvidaría y lo remoto lo pisaría")
    func unreadableSettingsThrows() async throws {
        let harness = SyncHarness(pending: true)
        await harness.settings.failLoading()
        await #expect(throws: (any Error).self) { try await harness.repository().start() }
    }

    @Test("con cambios pendientes, arranca en pendiente")
    func startsPending() async throws {
        let repository = SyncHarness(pending: true).repository()
        _ = try await repository.start()
        #expect(await repository.status == SyncStatus(state: .pending))
    }

    @Test("el primer arranque con GitHub configurado baja los datos de GitHub y los guarda")
    func firstLaunchDownloads() async throws {
        let harness = SyncHarness(local: nil, remote: F.yeast(1.3))
        #expect(try await harness.repository().start() == F.yeast(1.3))
        #expect(await harness.savedLocally == F.yeast(1.3))
    }

    @Test("el primer arranque sin poder bajar de GitHub arranca con los datos iniciales")
    func firstLaunchOffline() async throws {
        let harness = SyncHarness(local: nil)
        await harness.remote.fail(fetch: .unreachable)
        #expect(try await harness.repository().start() == .initial)
    }

    @Test("un cambio antes de arrancar no se guarda (no machaca lo que no se ha leído)")
    func updateBeforeStart() async throws {
        let harness = SyncHarness()
        await #expect(throws: BreadRepository.NotLoaded.self) { try await harness.repository().update(F.yeast(1.3)) }
        #expect(await harness.local.saves == 0)
    }

    @Test("cada cambio se guarda al momento y queda pendiente; a los 500 ms se sube")
    func updateUploads() async throws {
        let harness = SyncHarness()
        let delays = DelayLog()
        let repository = harness.repository(uploadDelay: .milliseconds(500), sleep: { await delays.append($0) })
        _ = try await repository.start()
        try await repository.update(F.yeast(1.3))
        #expect(await harness.savedLocally == F.yeast(1.3))
        await repository.nextAutoSave()
        #expect(await delays.all == [.milliseconds(500)])
        #expect(await harness.remote.pushes.map(\.data) == [F.yeast(1.3)])
        #expect(await harness.remote.pushes.first?.day == F.today)
        #expect(await harness.hasPendingUpload == false)
        #expect(await repository.status == SyncStatus(state: .ok))
    }

    @Test("varios cambios seguidos se suben de una vez")
    func debounce() async throws {
        let harness = SyncHarness()
        let repository = harness.repositoryWithoutTimer()
        _ = try await repository.start()
        try await repository.update(F.yeast(1.1))
        try await repository.update(F.yeast(1.2))
        try await repository.update(F.yeast(1.3))
        await repository.flush()
        #expect(await harness.remote.pushes.map(\.data) == [F.yeast(1.3)])
    }

    @Test("una subida diferida que se cancela con un cambio nuevo no sale dos veces")
    func rescheduling() async throws {
        let harness = SyncHarness()
        let repository = harness.repository()
        _ = try await repository.start()
        try await repository.update(F.yeast(1.1))
        await repository.nextAutoSave()
        try await repository.update(F.yeast(1.3))
        await repository.nextAutoSave()
        #expect(await harness.remote.pushes.last?.data == F.yeast(1.3))
        #expect(await harness.hasPendingUpload == false)
    }

    @Test("mientras sube, el estado dice que está subiendo")
    func uploadingState() async throws {
        let harness = SyncHarness()
        let repository = harness.repositoryWithoutTimer()
        _ = try await repository.start()
        try await repository.update(F.yeast(1.3))
        await harness.remote.holdPushes()
        let flush = Task { await repository.flush() }
        await harness.remote.waitForHeldPush()
        #expect(await repository.status == SyncStatus(state: .uploading))
        await harness.remote.releasePushes()
        await flush.value
        #expect(await repository.status == SyncStatus(state: .ok))
    }

    @Test("un cambio mientras se sube sigue pendiente: no se marca como subido lo que no se subió")
    func editDuringUpload() async throws {
        let harness = SyncHarness()
        let repository = harness.repositoryWithoutTimer()
        _ = try await repository.start()
        try await repository.update(F.yeast(1.3))
        await harness.remote.holdPushes()
        let flush = Task { await repository.flush() }
        await harness.remote.waitForHeldPush()
        let edited = F.adding(starter: "nuevo", to: F.yeast(1.3))
        try await repository.update(edited)
        await harness.remote.releasePushes()
        await flush.value

        #expect(await harness.hasPendingUpload)
        #expect(await repository.status.state == .pending)
        await repository.flush()
        #expect(await harness.remote.pushes.last?.data == edited)
        #expect(await harness.hasPendingUpload == false)
    }

    @Test("dos subidas a la vez van una detrás de otra, sin falso conflicto")
    func serialUploads() async throws {
        let harness = SyncHarness(pending: true)
        let repository = harness.repositoryWithoutTimer()
        _ = try await repository.start()
        async let first = repository.synchronize()
        async let second = repository.synchronize()
        #expect(await first == .uploaded)
        #expect(await second == .uploaded)
        // La segunda ya no tiene nada que subir.
        #expect(await harness.remote.pushes.count == 1)
        #expect(await repository.status == SyncStatus(state: .ok))
    }

    @Test("sin red, lo pendiente queda pendiente y el estado dice por qué")
    func offlineFailure() async throws {
        let harness = SyncHarness()
        await harness.remote.fail(fetch: .unreachable, push: .unreachable)
        let repository = harness.repositoryWithoutTimer()
        _ = try await repository.start()
        try await repository.update(F.yeast(1.3))
        await repository.flush()
        #expect(await repository.status == SyncStatus(state: .pending, failure: .unreachable))
        #expect(await harness.hasPendingUpload)
        await harness.remote.fail()
        #expect(await repository.synchronize() == .uploaded)
        #expect(await repository.status == SyncStatus(state: .ok))
    }

    @Test("GitHub rechaza el token: queda pendiente y el estado lo dice")
    func unauthorizedFailure() async throws {
        let harness = SyncHarness(pending: true)
        await harness.remote.fail(fetch: .unauthorized, push: .unauthorized)
        let repository = harness.repository()
        _ = try await repository.start()
        #expect(await repository.synchronize() == .failed)
        #expect(await repository.status == SyncStatus(state: .pending, failure: .unauthorized))
    }

    @Test("al pasar a segundo plano, la subida programada sale ya pidiendo tiempo al sistema")
    func flushKeepsAlive() async throws {
        let harness = SyncHarness()
        let repository = harness.repositoryWithoutTimer()
        _ = try await repository.start()
        try await repository.update(F.yeast(1.3))
        #expect(await harness.remote.pushes.isEmpty)
        await repository.flush()
        #expect(await harness.remote.pushes.count == 1)
        #expect(await harness.background.runs == 1)
        #expect(await harness.hasPendingUpload == false)
    }

    @Test("sin nada programado, pasar a segundo plano no sube ni pide tiempo")
    func nothingToFlush() async throws {
        let harness = SyncHarness()
        let repository = harness.repository()
        _ = try await repository.start()
        await repository.flush()
        #expect(await harness.remote.pushes.isEmpty)
        #expect(await harness.background.runs == 0)
    }

    @Test("la subida diferida no pide tiempo al sistema")
    func scheduledUploadNoKeepAlive() async throws {
        let harness = SyncHarness()
        let repository = harness.repository()
        _ = try await repository.start()
        try await repository.update(F.yeast(1.3))
        await repository.nextAutoSave()
        #expect(await harness.remote.pushes.count == 1)
        #expect(await harness.background.runs == 0)
    }

    @Test("el estado nuevo llega por los eventos")
    func statusEvents() async throws {
        let harness = SyncHarness()
        let repository = harness.repository()
        _ = try await repository.start()
        let seen = Task {
            var states: [SyncState] = []
            for await event in repository.events {
                if case .status(let status) = event { states.append(status.state) }
                if case .autoSaved = event { break }
            }
            return states
        }
        try await repository.update(F.yeast(1.3))
        // El primero, el del arranque.
        #expect(await seen.value == [.ok, .pending, .uploading, .ok])
    }
}

/// Las esperas que se piden, en orden.
private actor DelayLog {
    private(set) var all: [Duration] = []

    func append(_ delay: Duration) {
        all.append(delay)
    }
}

// Los canónicos de la sincronización de gym (de los e2e de su PWA, `sync-canonicos.spec.js`), con
// sus letras.
@Suite("Al arrancar, al volver a la app y al volver la red", .timeLimit(.minutes(1)))
struct BreadRepositorySynchronizeTests {
    @Test("Canónico A: un cambio con GitHub caído se guarda en el iPhone y se sube en el siguiente arranque")
    func canonicalA() async throws {
        let harness = SyncHarness()
        await harness.remote.fail(fetch: .unreachable, push: .unreachable)
        let first = harness.repositoryWithoutTimer()
        _ = try await first.start()
        try await first.update(F.yeast(1.3))
        await first.flush()
        #expect(await harness.savedLocally == F.yeast(1.3))

        await harness.remote.fail()
        let second = harness.repository()
        _ = try await second.start()
        #expect(await second.synchronize() == .uploaded)
        #expect(await second.status.state == .ok)
        #expect(await harness.remote.data == F.yeast(1.3))
    }

    @Test("Canónico C y H: con cambios pendientes y GitHub sin cambiar desde la última vez, lo del iPhone no se toca y se sube")
    func canonicalH() async throws {
        let local = F.adding(starter: "solo-aqui")
        let harness = SyncHarness(local: local, remote: F.base, pending: true)
        let repository = harness.repository()
        _ = try await repository.start()
        #expect(await repository.synchronize() == .uploaded)
        #expect(await harness.savedLocally == local)
        #expect(await harness.remote.data == local)
        #expect(await harness.remote.pushes.first?.replacing == RemoteVersion("sha_remote"))
    }

    // Revisión de la PR #7 (I1): la versión vivía solo en memoria; al reiniciar se pedía la actual y
    // se subía encima de lo que alguien hubiera cambiado en GitHub.
    @Test("I1: con cambios pendientes y GitHub cambiado mientras la app estaba cerrada, conflicto, no pisa")
    func pendingAfterRemoteChange() async throws {
        let harness = SyncHarness(local: F.adding(starter: "solo-aqui"), remote: F.base, pending: true)
        await harness.remote.replace(with: F.yeast(1.5), version: "sha_cambiado_a_mano")
        let repository = harness.repository()
        _ = try await repository.start()
        #expect(await repository.synchronize() == .failed)
        #expect(await harness.remote.data == F.yeast(1.5))
        #expect(await repository.status.conflict)
    }

    @Test("I1: un conflicto abierto sigue al reiniciar la app: no se sube nada hasta que se elija")
    func conflictSurvivesRestart() async throws {
        let harness = SyncHarness()
        await harness.remote.fail(push: .conflict)
        let first = harness.repositoryWithoutTimer()
        _ = try await first.start()
        try await first.update(F.yeast(1.3))
        await first.flush()
        #expect(await first.status.conflict)

        await harness.remote.fail()
        let second = harness.repository()
        _ = try await second.start()
        #expect(await second.status == SyncStatus(state: .pending, conflict: true))
        #expect(await second.synchronize() == .nothing)
        try await second.update(F.yeast(1.4))
        await second.flush()
        #expect(await harness.remote.pushes.isEmpty)
        #expect(await second.keepLocal() == .uploaded)
        #expect(await harness.remote.data == F.yeast(1.4))
    }

    @Test("la versión conocida se guarda en sync.json tras subir y tras bajar")
    func versionPersisted() async throws {
        let harness = SyncHarness()
        let repository = harness.repository()
        _ = try await repository.start()
        try await repository.update(F.yeast(1.3))
        await repository.nextAutoSave()
        let uploaded = await harness.remote.version
        #expect(await harness.settings.settings.version == uploaded)

        await harness.remote.replace(with: F.yeast(1.5), version: "sha_nuevo")
        _ = await repository.synchronize()
        #expect(await harness.settings.settings.version == RemoteVersion("sha_nuevo"))
    }

    @Test("Canónico E: sin nada pendiente, al día y sin subir nada")
    func canonicalE() async throws {
        let harness = SyncHarness()
        let repository = harness.repository()
        _ = try await repository.start()
        #expect(await repository.status.state == .ok)
        _ = await repository.synchronize()
        #expect(await repository.status.state == .ok)
        #expect(await harness.remote.pushes.isEmpty)
    }

    @Test("Canónico F: GitHub igual que el iPhone → pregunta, no cambia nada, y guarda el sha para la próxima subida")
    func canonicalF() async throws {
        let harness = SyncHarness(remoteVersion: "sha_igual")
        let repository = harness.repository()
        _ = try await repository.start()
        #expect(await repository.synchronize() == .nothing)
        #expect(await harness.remote.fetches == 1)
        #expect(await harness.remote.pushes.isEmpty)
        #expect(await harness.local.saves == 0)

        try await repository.update(F.yeast(1.3))
        await repository.nextAutoSave()
        #expect(await harness.remote.fetches == 1)
        #expect(await harness.remote.pushes.first?.replacing == RemoteVersion("sha_igual"))
    }

    @Test("Canónico G: sin nada pendiente y GitHub distinto → lo de GitHub sustituye a lo del iPhone")
    func canonicalG() async throws {
        let remote = F.adding(starter: "centeno", to: F.yeast(1.2))
        let harness = SyncHarness(remote: remote)
        let repository = harness.repository()
        _ = try await repository.start()
        #expect(await repository.synchronize() == .remoteApplied(remote))
        #expect(await repository.data == remote)
        #expect(await harness.savedLocally == remote)
        #expect(await harness.hasPendingUpload == false)
        #expect(await harness.remote.pushes.isEmpty)
    }

    @Test("Canónico J: un cambio mientras se pregunta a GitHub gana: lo remoto no se aplica")
    func canonicalJ() async throws {
        let harness = SyncHarness(remote: F.yeast(1.5))
        let repository = harness.repositoryWithoutTimer()
        _ = try await repository.start()
        await harness.remote.holdFetches()
        let pull = Task { await repository.synchronize() }
        await harness.remote.waitForHeldFetch()
        let edited = F.adding(starter: "solo-aqui")
        try await repository.update(edited)
        await harness.remote.releaseFetches()

        #expect(await pull.value == .nothing)
        #expect(await harness.savedLocally == edited)
        #expect(await repository.data == edited)
    }

    @Test("Canónico K y L: GitHub inaccesible o sin fichero al arrancar → nada cambia, sin error")
    func canonicalKL() async throws {
        let offline = SyncHarness()
        await offline.remote.fail(fetch: .unreachable)
        let first = offline.repository()
        _ = try await first.start()
        #expect(await first.synchronize() == .nothing)
        #expect(await offline.savedLocally == F.base)
        #expect(await first.status == SyncStatus(state: .ok))

        let missing = SyncHarness(remote: nil)
        let second = missing.repository()
        _ = try await second.start()
        #expect(await second.synchronize() == .nothing)
        #expect(await missing.savedLocally == F.base)
    }

    // Cambiado en la revisión de la PR #7: en gym, sin sha se pedía el actual y se subía encima.
    @Test("Canónico M: pendiente sin sha → mira GitHub: con lo mismo, no sube y guarda el sha; con otra cosa, conflicto")
    func canonicalM() async throws {
        let harness = SyncHarness(remoteVersion: "sha_del_get", pending: true, synced: false)
        let repository = harness.repository()
        _ = try await repository.start()
        #expect(await repository.synchronize() == .uploaded)
        #expect(await harness.remote.fetches == 1)
        #expect(await harness.remote.pushAttempts == 0)
        #expect(await harness.settings.settings.version == RemoteVersion("sha_del_get"))
        #expect(await repository.status == SyncStatus(state: .ok))

        let other = SyncHarness(local: F.yeast(1.3), pending: true, synced: false)
        let second = other.repository()
        _ = try await second.start()
        #expect(await second.synchronize() == .failed)
        #expect(await other.remote.pushAttempts == 0)
        #expect(await second.status.conflict)
    }

    @Test("Canónico N: sin sha y sin poder preguntarlo → no sube y sigue pendiente")
    func canonicalN() async throws {
        let harness = SyncHarness(pending: true, synced: false)
        await harness.remote.fail(fetch: .unreachable, push: .unreachable)
        let repository = harness.repository()
        _ = try await repository.start()
        #expect(await repository.synchronize() == .failed)
        #expect(await repository.status == SyncStatus(state: .pending, failure: .unreachable))
        #expect(await harness.remote.pushAttempts == 0)
    }

    @Test("sin fichero en GitHub, la primera subida lo crea")
    func createsRemoteFile() async throws {
        let harness = SyncHarness(remote: nil, pending: true)
        let repository = harness.repository()
        _ = try await repository.start()
        #expect(await repository.synchronize() == .uploaded)
        #expect(await harness.remote.pushes.first?.replacing == nil)
        #expect(await harness.remote.data == F.base)
    }

    @Test("con lo guardado ilegible no sincroniza: ni sube lo vacío ni pisa el fichero")
    func unreadableDoesNotSync() async throws {
        let harness = SyncHarness(remote: F.yeast(1.5), pending: true)
        await harness.local.fail(loading: true)
        let repository = harness.repository()
        _ = try? await repository.start()
        #expect(await repository.synchronize() == .nothing)
        await repository.flush()
        #expect(await harness.remote.pushAttempts == 0)
        #expect(await harness.local.saves == 0)
    }
}

// El 23 dic 2026 la app pidió elegir versión sin que nadie más hubiera tocado GitHub (en gym había
// pasado el día antes): un 409 solo es un conflicto si lo que hay allí no lo subió este iPhone.
@Suite("Falsos conflictos: un 409 sin que nadie más haya cambiado GitHub", .timeLimit(.minutes(1)))
struct FalseConflictTests {
    /// Un arranque que sube `change` y pierde la respuesta, aunque la subida llega.
    private func lostResponse(_ change: BreadData, in harness: SyncHarness) async throws -> BreadRepository {
        await harness.remote.loseNextPushResponse()
        let repository = harness.repositoryWithoutTimer()
        _ = try await repository.start()
        try await repository.update(change)
        await repository.flush()
        #expect(await repository.status == SyncStatus(state: .pending, failure: .unreachable))
        #expect(await harness.remote.data == change)
        return repository
    }

    @Test("la subida llegó pero se perdió la respuesta: a la siguiente se ve que GitHub ya lo tiene, sin preguntar")
    func acceptsWhatAlreadyArrived() async throws {
        let harness = SyncHarness()
        let repository = try await lostResponse(F.yeast(1.3), in: harness)
        #expect(await repository.synchronize() == .uploaded)
        #expect(await repository.status == SyncStatus(state: .ok))
        #expect(await harness.remote.pushes.count == 1)
        #expect(await harness.settings.settings == SyncSettings(location: F.location, version: await harness.remote.version))
    }

    @Test("se perdió la respuesta y hubo otro cambio después: lo nuevo se sube encima, sin preguntar")
    func changeAfterLostResponse() async throws {
        let harness = SyncHarness()
        let repository = try await lostResponse(F.yeast(1.3), in: harness)
        try await repository.update(F.yeast(1.4))
        await repository.flush()
        #expect(await repository.status == SyncStatus(state: .ok))
        #expect(await harness.remote.data == F.yeast(1.4))
        #expect(await harness.settings.settings == SyncSettings(location: F.location, version: await harness.remote.version))
    }

    @Test("lo mismo si la app se cierra entre medias: lo enviado se recuerda")
    func changeAfterLostResponseAndRestart() async throws {
        let harness = SyncHarness()
        _ = try await lostResponse(F.yeast(1.3), in: harness)
        let second = harness.repositoryWithoutTimer()
        _ = try await second.start()
        try await second.update(F.yeast(1.4))
        await second.flush()
        #expect(await second.status == SyncStatus(state: .ok))
        #expect(await harness.remote.data == F.yeast(1.4))
    }

    @Test("la respuesta perdida era la de crear el fichero: el cambio siguiente se sube encima, sin preguntar")
    func changeAfterLostCreation() async throws {
        let harness = SyncHarness(remote: nil)
        let repository = try await lostResponse(F.yeast(1.3), in: harness)
        try await repository.update(F.yeast(1.4))
        await repository.flush()
        #expect(await repository.status == SyncStatus(state: .ok))
        #expect(await harness.remote.data == F.yeast(1.4))
    }

    @Test("se perdió la respuesta y después alguien cambió GitHub: conflicto, y no se sube nada encima")
    func otherChangeAfterLostResponse() async throws {
        let harness = SyncHarness()
        let repository = try await lostResponse(F.yeast(1.3), in: harness)
        await harness.remote.replace(with: F.adding(starter: "a-mano"), version: "sha_a_mano")
        try await repository.update(F.yeast(1.4))
        await repository.flush()
        #expect(await repository.status == SyncStatus(state: .pending, conflict: true))
        #expect(await harness.remote.data == F.adding(starter: "a-mano"))
    }

    @Test("409 con GitHub sin tocar: se vuelve a subir, sin preguntar")
    func retriesWhenUnchanged() async throws {
        let harness = SyncHarness(local: F.yeast(1.3), pending: true)
        await harness.remote.failNextPush(.conflict)
        let repository = harness.repository()
        _ = try await repository.start()
        #expect(await repository.synchronize() == .uploaded)
        #expect(await harness.remote.pushAttempts == 2)
        #expect(await repository.status == SyncStatus(state: .ok))
    }

    @Test("409 y sin red al mirar si ha cambiado: queda pendiente, sin conflicto")
    func unreachableWhileChecking() async throws {
        let harness = SyncHarness(pending: true)
        await harness.remote.fail(fetch: .unreachable, push: .conflict)
        let repository = harness.repository()
        _ = try await repository.start()
        #expect(await repository.synchronize() == .failed)
        #expect(await repository.status == SyncStatus(state: .pending, failure: .unreachable))
    }

    @Test("sin sha conocido, un cambio mientras se mira GitHub no es un conflicto: se sube encima de lo que había antes")
    func changeWhileComparing() async throws {
        let harness = SyncHarness(pending: true, synced: false)
        let repository = harness.repositoryWithoutTimer()
        _ = try await repository.start()
        await harness.remote.holdFetches()
        let upload = Task { await repository.synchronize() }
        await harness.remote.waitForHeldFetch()
        try await repository.update(F.yeast(1.3))
        await harness.remote.releaseFetches()
        #expect(await upload.value == .uploaded)
        #expect(await harness.remote.data == F.yeast(1.3))
        #expect(await repository.status == SyncStatus(state: .ok))
    }

    @Test("bajar de GitHub mientras una subida choca: gana lo elegido, no se sube lo de antes encima")
    func downloadWhileConflicting() async throws {
        let harness = SyncHarness()
        let repository = harness.repositoryWithoutTimer()
        _ = try await repository.start()
        try await repository.update(F.yeast(1.3))
        await harness.remote.replace(with: F.adding(starter: "a-mano"), version: "sha_a_mano")
        await harness.remote.holdPushes()
        let upload = Task { await repository.flush() }
        await harness.remote.waitForHeldPush()
        #expect(await repository.download() == .applied(F.adding(starter: "a-mano")))
        await harness.remote.releasePushes()
        await upload.value
        #expect(await harness.remote.data == F.adding(starter: "a-mano"))
    }
}

@Suite("Conflicto y bajar de GitHub", .timeLimit(.minutes(1)))
struct BreadRepositoryConflictTests {
    /// Un arranque con un cambio que choca con GitHub al subirlo.
    private func conflicted(_ harness: SyncHarness) async throws -> BreadRepository {
        await harness.remote.fail(push: .conflict)
        let repository = harness.repositoryWithoutTimer()
        _ = try await repository.start()
        try await repository.update(F.yeast(1.3))
        await repository.flush()
        return repository
    }

    @Test("Canónico D: un 409/422 al subir es un conflicto: queda pendiente y no se vuelve a subir solo")
    func canonicalD() async throws {
        let harness = SyncHarness()
        let repository = try await conflicted(harness)
        #expect(await repository.status == SyncStatus(state: .pending, conflict: true))
        let attempts = await harness.remote.pushAttempts
        await harness.remote.fail()
        #expect(await repository.synchronize() == .nothing)
        try await repository.update(F.yeast(1.4))
        await repository.flush()
        #expect(await harness.remote.pushAttempts == attempts)
        #expect(await harness.savedLocally == F.yeast(1.4))
    }

    @Test("conflicto → Usar los de este iPhone: pregunta el sha actual y sube encima")
    func keepLocal() async throws {
        let harness = SyncHarness()
        let repository = try await conflicted(harness)
        await harness.remote.fail()
        await harness.remote.replace(with: F.adding(starter: "a-mano"), version: "sha_a_mano")

        #expect(await repository.keepLocal() == .uploaded)
        #expect(await repository.status == SyncStatus(state: .ok))
        #expect(await harness.remote.data == F.yeast(1.3))
        #expect(await harness.remote.pushes.last?.replacing == RemoteVersion("sha_a_mano"))
    }

    @Test("conflicto → Usar los de este iPhone sin red: sigue el conflicto")
    func keepLocalOffline() async throws {
        let harness = SyncHarness()
        let repository = try await conflicted(harness)
        await harness.remote.fail(fetch: .unreachable, push: .unreachable)
        #expect(await repository.keepLocal() == .failed(.unreachable))
        #expect(await repository.status.conflict)
    }

    // Revisión de la PR #7 (Minor): un 409/422 que no es de versión (una rama protegida) deja el
    // conflicto; se sale sin perder lo local cambiando la rama en los ajustes.
    @Test("conflicto → Usar los de este iPhone que vuelve a chocar: sigue el conflicto y lo del iPhone se queda")
    func keepLocalRejected() async throws {
        let harness = SyncHarness()
        let repository = try await conflicted(harness)
        #expect(await repository.keepLocal() == .conflict)
        #expect(await repository.status.conflict)
        #expect(await harness.savedLocally == F.yeast(1.3))

        await harness.remote.fail()
        let other = SyncLocation(repository: "u/r", branch: "otra", path: "bread-data.json")
        await harness.remote.replace(with: F.yeast(1.3), version: "sha_otra_rama")
        #expect(try await repository.configure(other, token: F.token) == .uploaded)
        #expect(await repository.status == SyncStatus(state: .ok))
    }

    @Test("conflicto → Usar los de GitHub: lo remoto sustituye a lo del iPhone y se acaba el conflicto")
    func keepRemote() async throws {
        let harness = SyncHarness()
        let repository = try await conflicted(harness)
        #expect(await repository.download() == .applied(F.base))
        #expect(await repository.status == SyncStatus(state: .ok))
        #expect(await harness.savedLocally == F.base)
        #expect(await harness.hasPendingUpload == false)
    }

    @Test("conflicto → Usar los de GitHub sin red: sigue el conflicto y lo del iPhone")
    func keepRemoteOffline() async throws {
        let harness = SyncHarness()
        let repository = try await conflicted(harness)
        await harness.remote.fail(fetch: .unreachable)
        #expect(await repository.download() == .failed(.unreachable))
        #expect(await repository.status.conflict)
        #expect(await harness.savedLocally == F.yeast(1.3))
    }

    @Test("Canónico B: sustituir por los datos de GitHub, aunque haya algo pendiente")
    func canonicalB() async throws {
        let remote = F.adding(starter: "centeno")
        let harness = SyncHarness(local: F.yeast(1.3), remote: remote, pending: true)
        let repository = harness.repository()
        _ = try await repository.start()
        #expect(await repository.download() == .applied(remote))
        #expect(await harness.savedLocally == remote)
        #expect(await harness.hasPendingUpload == false)
    }

    @Test("bajar de GitHub cancela la subida programada de lo que había antes")
    func downloadCancelsScheduledUpload() async throws {
        let harness = SyncHarness()
        let repository = harness.repositoryWithoutTimer()
        _ = try await repository.start()
        try await repository.update(F.yeast(1.3))
        _ = await repository.download()
        await repository.flush()
        #expect(await harness.remote.pushes.isEmpty)
    }

    @Test("sin GitHub, ni subir ni bajar")
    func notConfigured() async throws {
        let repository = SyncHarness(configured: false).repository()
        _ = try await repository.start()
        #expect(await repository.download() == .notConfigured)
        #expect(await repository.keepLocal() == .notConfigured)
    }
}

@Suite("Configurar GitHub", .timeLimit(.minutes(1)))
struct BreadRepositoryConfigureTests {
    @Test("con la app vacía baja los datos de GitHub, no sube los vacíos encima")
    func freshInstall() async throws {
        let harness = SyncHarness(local: nil, remote: F.yeast(1.3), configured: false)
        let repository = harness.repository()
        #expect(try await repository.start() == .initial)

        #expect(try await repository.configure(F.location, token: F.token) == .downloaded(F.yeast(1.3)))
        #expect(await harness.remote.pushAttempts == 0)
        #expect(await harness.savedLocally == F.yeast(1.3))
        #expect(await harness.settings.settings.location == F.location)
        #expect(await harness.credentials.token == F.token)
        #expect(await repository.status == SyncStatus(state: .ok))
    }

    @Test("con la app vacía pero los ajustes cambiados, también baja: lo vacío son las masas madre y las horneadas")
    func emptyWithSettings() async throws {
        var local = BreadData.initial
        local.settings.equipment = Equipment(pots: 2, molds: [])
        let harness = SyncHarness(local: local, remote: F.yeast(1.3), configured: false)
        let repository = harness.repository()
        _ = try await repository.start()
        #expect(try await repository.configure(F.location, token: F.token) == .downloaded(F.yeast(1.3)))
    }

    @Test("con la app vacía y GitHub caído, queda configurada y no sube nada")
    func freshOffline() async throws {
        let harness = SyncHarness(local: nil, configured: false)
        let repository = harness.repository()
        _ = try await repository.start()
        await harness.remote.fail(fetch: .unreachable)
        #expect(try await repository.configure(F.location, token: F.token) == .downloadFailed(.unreachable))
        #expect(await harness.settings.settings.location == F.location)
        #expect(await harness.remote.pushAttempts == 0)
        // No dice «Al día»: no se ha podido comparar.
        #expect(await repository.status == SyncStatus(state: .unverified, failure: .unreachable))
    }

    @Test("con la app vacía y GitHub sin el fichero, lo crea con lo del iPhone")
    func freshCreates() async throws {
        let harness = SyncHarness(local: nil, remote: nil, configured: false)
        let repository = harness.repository()
        _ = try await repository.start()
        #expect(try await repository.configure(F.location, token: F.token) == .uploaded)
        #expect(await harness.remote.data == .initial)
        #expect(await repository.status == SyncStatus(state: .ok))
    }

    // Revisión de la PR #7 (C1): tras instalar, un ajuste tocado dejaba algo pendiente; configurar
    // sin poder bajar decía «Al día», y al volver la red se subían los datos iniciales encima del
    // fichero de verdad.
    @Test("C1: con la app vacía, algo pendiente y la bajada fallida, al volver la red no pisa GitHub: conflicto")
    func freshPendingNeverOverwrites() async throws {
        var touched = BreadData.initial
        touched.settings.equipment = Equipment(pots: 2, molds: [])
        let real = BreadDataStoreContract.sample
        let harness = SyncHarness(local: touched, remote: real, configured: false, pending: true)
        let repository = harness.repositoryWithoutTimer()
        _ = try await repository.start()
        await harness.remote.fail(fetch: .unreachable, push: .unreachable)
        #expect(try await repository.configure(F.location, token: F.token) == .downloadFailed(.unreachable))
        #expect(await repository.status.state != .ok)

        await harness.remote.fail()
        _ = await repository.synchronize()
        #expect(await harness.remote.pushAttempts == 0)
        #expect(await harness.remote.data == real)
        #expect(await repository.status.conflict)
    }

    @Test("C1: con la bajada fallida y una masa madre añadida después, tampoco pisa GitHub")
    func freshThenStarterNeverOverwrites() async throws {
        let real = BreadDataStoreContract.sample
        let harness = SyncHarness(local: nil, remote: real, configured: false)
        let repository = harness.repositoryWithoutTimer()
        _ = try await repository.start()
        await harness.remote.fail(fetch: .unreachable, push: .unreachable)
        _ = try await repository.configure(F.location, token: F.token)
        try await repository.update(F.adding(starter: "nueva", to: .initial))
        await repository.flush()

        await harness.remote.fail()
        _ = await repository.synchronize()
        await repository.flush()
        #expect(await harness.remote.pushAttempts == 0)
        #expect(await harness.remote.data == real)
        #expect(await repository.status.conflict)
    }

    // Revisión de la PR #7 (I2): antes subía encima del fichero de GitHub sin mirar, y este test
    // lo daba por bueno.
    @Test("con datos en el iPhone y GitHub sin el fichero, los sube y lo crea")
    func withDataCreates() async throws {
        let harness = SyncHarness(remote: nil, configured: false)
        let repository = harness.repository()
        _ = try await repository.start()
        try await repository.update(F.yeast(1.3))

        #expect(try await repository.configure(F.location, token: F.token) == .uploaded)
        #expect(await harness.remote.data == F.yeast(1.3))
        #expect(await harness.remote.pushes.first?.replacing == nil)
        #expect(await repository.status == SyncStatus(state: .ok))
    }

    @Test("I2: con datos en el iPhone y otros en GitHub, no pisa nada: abre el conflicto")
    func withDataConflicts() async throws {
        let harness = SyncHarness(remote: F.adding(starter: "centeno"), configured: false)
        let repository = harness.repository()
        _ = try await repository.start()
        try await repository.update(F.yeast(1.3))

        #expect(try await repository.configure(F.location, token: F.token) == .conflict)
        #expect(await harness.remote.pushAttempts == 0)
        #expect(await harness.remote.data == F.adding(starter: "centeno"))
        #expect(await harness.savedLocally == F.yeast(1.3))
        #expect(await repository.status == SyncStatus(state: .pending, conflict: true))
        // Y no se sube solo después.
        #expect(await repository.synchronize() == .nothing)
        #expect(await harness.remote.pushAttempts == 0)
    }

    @Test("con datos en el iPhone y lo mismo en GitHub, al día sin subir nada")
    func withSameData() async throws {
        let harness = SyncHarness(remote: F.base, configured: false)
        let repository = harness.repository()
        _ = try await repository.start()
        #expect(try await repository.configure(F.location, token: F.token) == .uploaded)
        #expect(await harness.remote.pushAttempts == 0)
        #expect(await harness.hasPendingUpload == false)
        #expect(await repository.status == SyncStatus(state: .ok))
    }

    @Test("cambiar de repositorio olvida el sha del anterior: con otros datos allí, conflicto, no pisa")
    func reconfigureForgetsVersion() async throws {
        let harness = SyncHarness(remoteVersion: "sha_viejo")
        let repository = harness.repositoryWithoutTimer()
        _ = try await repository.start()
        try await repository.update(F.yeast(1.3))
        await repository.flush()
        await harness.remote.replace(with: F.adding(starter: "otro"), version: "sha_otro_repo")
        let other = SyncLocation(repository: "u/otro", branch: "master", path: "bread-data.json")
        #expect(try await repository.configure(other, token: F.token) == .conflict)
        #expect(await harness.remote.data == F.adding(starter: "otro"))
        #expect(await harness.settings.settings.version == RemoteVersion("sha_otro_repo"))
    }

    @Test("si el Llavero no deja guardar el token, lanza y no queda configurada")
    func keychainFails() async throws {
        let harness = SyncHarness(configured: false)
        await harness.credentials.failSaving()
        let repository = harness.repository()
        _ = try await repository.start()
        await #expect(throws: (any Error).self) { try await repository.configure(F.location, token: F.token) }
        #expect(await harness.settings.settings.location == nil)
        #expect(await repository.status.state == .disabled)
    }

    @Test("lo guardado, para rellenar los ajustes")
    func configuration() async throws {
        let repository = SyncHarness().repository()
        _ = try await repository.start()
        let saved = await repository.configuration
        #expect(saved.location == F.location)
        #expect(saved.token == F.token)
    }
}
