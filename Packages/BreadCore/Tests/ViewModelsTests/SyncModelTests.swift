import Application
import BreadCoreTesting
import Domain
import Presentation
import Testing
import ViewModels

private typealias F = SyncFixtures

// La sincronización vista desde la sección «Copia en GitHub» de Ajustes. Port por comportamiento de
// `SyncModelTests` de gym-companion-ios: lo que allí es el aviso aquí es `message`, debajo de la
// sección, y lo que es el menú de la nube, los botones de la sección.
@MainActor
@Suite("Copia en GitHub: el estado", .timeLimit(.minutes(1)))
struct SyncStatusModelTests {
    @Test("sin GitHub: «Sin configurar», sin nada que sincronizar ni conflicto")
    func disabled() async throws {
        let (_, sync) = try await syncModels(SyncHarness(configured: false))
        #expect(sync.statusText == SyncText.notConfigured)
        #expect(sync.statusDetail == nil)
        #expect(!sync.isConfigured)
        #expect(!sync.hasConflict)
    }

    @Test("todo subido: «Al día»")
    func upToDate() async throws {
        let (_, sync) = try await syncModels(SyncHarness())
        #expect(sync.statusText == SyncText.upToDate)
        #expect(sync.isConfigured)
    }

    @Test("con algo pendiente: «Hay cambios sin subir»; si falló, debajo, por qué")
    func pending() async throws {
        let (_, sync) = try await syncModels(SyncHarness(pending: true))
        #expect(sync.statusText == SyncText.pending)
        #expect(sync.statusDetail == nil)

        let offline = SyncHarness(pending: true)
        await offline.remote.fail(fetch: .unreachable, push: .unreachable)
        let (_, failing) = try await syncModels(offline)
        await failing.synchronize()
        #expect(failing.statusText == SyncText.pending)
        #expect(failing.statusDetail == SyncText.offline)
    }

    @Test("cada fallo dice lo suyo")
    func reasons() {
        #expect(SyncModel.reason(.unreachable) == SyncText.offline)
        #expect(SyncModel.reason(.unauthorized) == SyncText.tokenRejected)
        #expect(SyncModel.reason(.notFound) == SyncText.remoteNotFound)
        #expect(SyncModel.reason(.invalidContent) == SyncText.invalidRemoteContent)
        #expect(SyncModel.reason(.failed) == SyncText.remoteFailed)
    }

    @Test("subiendo: «Subiendo…»; al terminar, «Al día», por los eventos del repositorio")
    func uploadingThenUpToDate() async throws {
        let harness = SyncHarness()
        let repository = harness.repositoryWithoutTimer()
        let (app, sync) = try await syncModels(harness, repository: repository)
        let observing = Task { await sync.observe() }
        await app.update { $0.yeastFactor = 1.3 }
        await harness.remote.holdPushes()
        let flush = Task { await sync.flush() }
        await harness.remote.waitForHeldPush()
        while sync.statusText != SyncText.uploading { await Task.yield() }
        await harness.remote.releasePushes()
        await flush.value
        while sync.statusText != SyncText.upToDate { await Task.yield() }
        #expect(sync.message == nil)
        observing.cancel()
    }

    @Test("con un conflicto: «Conflicto con GitHub» y la sección ofrece resolverlo")
    func conflict() async throws {
        let (_, sync) = try await conflicted(SyncHarness())
        #expect(sync.statusText == SyncText.conflictTitle)
        #expect(sync.hasConflict)
    }

    @Test("los campos se rellenan con lo guardado; sin configurar, con el repositorio de los datos del pan")
    func form() async throws {
        let (_, sync) = try await syncModels(SyncHarness())
        #expect(sync.repository == F.location.repository)
        #expect(sync.branch == F.location.branch)
        #expect(sync.path == F.location.path)
        #expect(sync.token == F.token)

        let (_, fresh) = try await syncModels(SyncHarness(configured: false))
        #expect(fresh.repository == "carcaret/bread-data")
        #expect(fresh.branch == "master")
        #expect(fresh.path == "bread-data.json")
        #expect(fresh.token == "")
    }
}

/// La app con un cambio que chocó con GitHub al subirlo.
@MainActor
private func conflicted(_ harness: SyncHarness) async throws -> (AppModel, SyncModel) {
    await harness.remote.fail(push: .conflict)
    let repository = harness.repositoryWithoutTimer()
    let (app, sync) = try await syncModels(harness, repository: repository)
    await app.update { $0.yeastFactor = 1.3 }
    await sync.flush()
    await sync.refresh()
    return (app, sync)
}

@MainActor
@Suite("Copia en GitHub: al arrancar, al volver a la app y al volver la red", .timeLimit(.minutes(1)))
struct SyncSynchronizeModelTests {
    @Test("GitHub distinto y nada pendiente: lo remoto se ve al momento y lo dice")
    func remoteApplied() async throws {
        let remote = F.adding(starter: "centeno")
        let (app, sync) = try await syncModels(SyncHarness(remote: remote))
        await sync.synchronize()
        #expect(app.data == remote)
        #expect(sync.message == SyncText.remoteApplied)
    }

    @Test("lo remoto que se aplica pone al día la actividad en directo (y los avisos) de su horneada")
    func remoteReschedules() async throws {
        let remote = BreadDataStoreContract.sample
        let activity = RecordingBakeActivity()
        let (_, sync) = try await syncModels(SyncHarness(remote: remote), activity: activity)
        #expect(activity.shown == [nil])
        await sync.synchronize()
        let bake = try #require(remote.activeBake)
        #expect(activity.shown.last == BakeStatusPlanner.status(for: bake))
    }

    @Test("GitHub igual: sin mensaje; GitHub inaccesible al arrancar: tampoco")
    func quiet() async throws {
        let (_, same) = try await syncModels(SyncHarness())
        await same.synchronize()
        #expect(same.message == nil)

        let offline = SyncHarness()
        await offline.remote.fail(fetch: .unreachable)
        let (_, sync) = try await syncModels(offline)
        await sync.synchronize()
        #expect(sync.message == nil)
    }

    @Test("lo pendiente se sube sin mensaje: lo dice el estado")
    func uploadsQuietly() async throws {
        let harness = SyncHarness(pending: true)
        let (_, sync) = try await syncModels(harness)
        await sync.synchronize()
        #expect(sync.message == nil)
        #expect(sync.statusText == SyncText.upToDate)
        #expect(await harness.remote.data == F.base)
    }

    @Test("un cambio encargado antes de sincronizar llega antes al repositorio: se sube, no lo pisa lo remoto")
    func changeBeforeSynchronize() async throws {
        let harness = SyncHarness(remote: F.yeast(1.5))
        let repository = harness.repositoryWithoutTimer()
        let (app, sync) = try await syncModels(harness, repository: repository)
        let change = Task { await app.update { $0.yeastFactor = 1.3 } }
        while app.data.yeastFactor != 1.3 { await Task.yield() }
        await sync.synchronize()
        await change.value
        #expect(app.data == F.yeast(1.3))
        #expect(await harness.savedLocally == F.yeast(1.3))
        #expect(await harness.remote.data == F.yeast(1.3))
    }

    @Test("un cambio mientras se pregunta a GitHub gana: lo que se ve y lo guardado son lo del iPhone")
    func changeDuringSynchronize() async throws {
        let harness = SyncHarness(remote: F.yeast(1.5))
        let repository = harness.repositoryWithoutTimer()
        let (app, sync) = try await syncModels(harness, repository: repository)
        await harness.remote.holdFetches()
        let pull = Task { await sync.synchronize() }
        await harness.remote.waitForHeldFetch()
        let change = Task { await app.update { $0.yeastFactor = 1.3 } }
        // El cambio se ve al momento, aunque su guardado espere a la sincronización.
        while app.data.yeastFactor != 1.3 { await Task.yield() }
        await harness.remote.releaseFetches()
        await pull.value
        await change.value

        #expect(app.data == F.yeast(1.3))
        #expect(await harness.savedLocally == F.yeast(1.3))
        #expect(await harness.hasPendingUpload)
        #expect(sync.message == nil)
        // La siguiente vez, lo del iPhone se sube encima.
        await sync.synchronize()
        #expect(await harness.remote.data == F.yeast(1.3))
    }
}

@MainActor
@Suite("Copia en GitHub: los botones", .timeLimit(.minutes(1)))
struct SyncActionsModelTests {
    @Test("«Sincronizar ahora» con todo igual dice que tienen lo mismo")
    func syncNowSame() async throws {
        let (_, sync) = try await syncModels(SyncHarness())
        await sync.syncNow()
        #expect(sync.message == SyncText.synced)
    }

    @Test("«Sincronizar ahora» con GitHub distinto lo aplica y lo dice")
    func syncNowApplies() async throws {
        let remote = F.adding(starter: "centeno")
        let (app, sync) = try await syncModels(SyncHarness(remote: remote))
        await sync.syncNow()
        #expect(app.data == remote)
        #expect(sync.message == SyncText.remoteApplied)
    }

    @Test("«Sincronizar ahora» sin red: lo pendiente sigue y no hay mensaje (el estado dice por qué)")
    func syncNowOffline() async throws {
        let harness = SyncHarness(pending: true)
        await harness.remote.fail(fetch: .unreachable, push: .unreachable)
        let (_, sync) = try await syncModels(harness)
        await sync.syncNow()
        #expect(sync.message == nil)
        #expect(sync.statusDetail == SyncText.offline)
    }

    @Test("«Sincronizar ahora» con un conflicto abre la elección")
    func syncNowConflict() async throws {
        let (_, sync) = try await conflicted(SyncHarness())
        await sync.syncNow()
        #expect(sync.isConflictPresented)
    }

    @Test("conflicto → Resolver: abre la elección; Cancelar no hace nada")
    func resolveAndCancel() async throws {
        let (_, sync) = try await conflicted(SyncHarness())
        sync.resolveConflict()
        #expect(sync.isConflictPresented)
        sync.cancelConflict()
        #expect(!sync.isConflictPresented)
        #expect(sync.hasConflict)
    }

    @Test("conflicto → Usar los de este iPhone: se sube, se cierra y se acaba el conflicto")
    func keepLocal() async throws {
        let harness = SyncHarness()
        let (_, sync) = try await conflicted(harness)
        await harness.remote.fail()
        sync.resolveConflict()
        await sync.keepLocal()
        #expect(sync.message == SyncText.uploaded)
        #expect(!sync.isConflictPresented)
        #expect(!sync.hasConflict)
        #expect(sync.statusText == SyncText.upToDate)
        #expect(await harness.remote.data == F.yeast(1.3))
    }

    @Test("conflicto → Usar los de este iPhone sin red: lo dice, se cierra y el conflicto sigue")
    func keepLocalOffline() async throws {
        let harness = SyncHarness()
        let (_, sync) = try await conflicted(harness)
        await harness.remote.fail(fetch: .unreachable, push: .unreachable)
        sync.resolveConflict()
        await sync.keepLocal()
        #expect(sync.message == SyncText.uploadFailed(SyncText.offline))
        #expect(!sync.isConflictPresented)
        #expect(sync.hasConflict)
    }

    @Test("conflicto → Usar los de este iPhone que vuelve a chocar (una rama protegida): lo dice y lo del iPhone se queda")
    func keepLocalRejected() async throws {
        let harness = SyncHarness()
        let (app, sync) = try await conflicted(harness)
        await sync.keepLocal()
        #expect(sync.message == SyncText.writeRejected)
        #expect(sync.hasConflict)
        #expect(app.data == F.yeast(1.3))
    }

    @Test("conflicto → Usar los de GitHub: lo remoto se ve al momento y se acaba el conflicto")
    func keepRemote() async throws {
        let harness = SyncHarness()
        let (app, sync) = try await conflicted(harness)
        sync.resolveConflict()
        await sync.keepRemote()
        #expect(app.data == F.base)
        #expect(sync.message == SyncText.remoteApplied)
        #expect(!sync.isConflictPresented)
        #expect(!sync.hasConflict)
    }

    @Test("conflicto → Usar los de GitHub sin red: lo dice y el conflicto sigue")
    func keepRemoteOffline() async throws {
        let harness = SyncHarness()
        let (app, sync) = try await conflicted(harness)
        await harness.remote.fail(fetch: .unreachable)
        await sync.keepRemote()
        #expect(sync.message == SyncText.downloadFailed(SyncText.offline))
        #expect(sync.hasConflict)
        #expect(app.data == F.yeast(1.3))
    }

    @Test("«Sustituir por los datos de GitHub»: lo remoto se ve al momento; si falla, lo dice")
    func download() async throws {
        let remote = F.adding(starter: "centeno")
        let harness = SyncHarness(local: F.yeast(1.3), remote: remote, pending: true)
        let (app, sync) = try await syncModels(harness)
        await sync.download()
        #expect(app.data == remote)
        #expect(sync.message == SyncText.remoteApplied)

        await harness.remote.fail(fetch: .unauthorized)
        await sync.download()
        #expect(sync.message == SyncText.downloadFailed(SyncText.tokenRejected))
    }
}

@MainActor
@Suite("Copia en GitHub: configurar", .timeLimit(.minutes(1)))
struct SyncConfigureModelTests {
    @Test("sin repositorio o sin token no se puede guardar")
    func canSave() async throws {
        let (_, sync) = try await syncModels(SyncHarness(configured: false))
        #expect(!sync.canSave)
        sync.token = "  "
        #expect(!sync.canSave)
        sync.token = F.token
        #expect(sync.canSave)
        sync.repository = " "
        #expect(!sync.canSave)
    }

    @Test("guarda el repositorio y el token (sin espacios); la rama y el fichero vacíos toman los de siempre")
    func saves() async throws {
        let harness = SyncHarness(configured: false)
        let (_, sync) = try await syncModels(harness)
        sync.repository = " u/r "
        sync.branch = ""
        sync.path = " "
        sync.token = " token_falso_nuevo "
        await sync.configure()
        #expect(await harness.credentials.token == "token_falso_nuevo")
        #expect(await harness.settings.settings.location == SyncLocation(repository: "u/r", branch: "master", path: "bread-data.json"))
        #expect(sync.isConfigured)
        #expect(sync.branch == "master")
        #expect(sync.path == "bread-data.json")
    }

    @Test("con la app vacía baja los datos de GitHub y se ven al momento")
    func freshDownloads() async throws {
        let remote = BreadDataStoreContract.sample
        let harness = SyncHarness(local: nil, remote: remote, configured: false)
        let (app, sync) = try await syncModels(harness)
        sync.token = F.token
        await sync.configure()
        #expect(app.data == remote)
        #expect(sync.message == SyncText.remoteApplied)
        #expect(await harness.remote.pushAttempts == 0)
    }

    @Test("con la app vacía y sin poder bajar, lo dice y queda configurada «Sin comprobar», nunca «Al día»")
    func freshDownloadFails() async throws {
        let harness = SyncHarness(local: nil, configured: false)
        await harness.remote.fail(fetch: .unauthorized)
        let (_, sync) = try await syncModels(harness)
        sync.token = F.token
        await sync.configure()
        #expect(sync.message == SyncText.downloadFailed(SyncText.tokenRejected))
        #expect(sync.isConfigured)
        #expect(sync.statusText == SyncText.unverified)
        #expect(sync.statusDetail == SyncText.tokenRejected)
    }

    @Test("con la app vacía y GitHub sin el fichero, lo crea")
    func freshCreates() async throws {
        let harness = SyncHarness(local: nil, remote: nil, configured: false)
        let (_, sync) = try await syncModels(harness)
        sync.token = F.token
        await sync.configure()
        #expect(sync.message == SyncText.uploaded)
        #expect(sync.statusText == SyncText.upToDate)
        #expect(await harness.remote.data == .initial)
    }

    @Test("con datos en el iPhone y otros en GitHub, abre la elección al momento y no pisa nada")
    func withDataConflict() async throws {
        let harness = SyncHarness(remote: F.adding(starter: "centeno"), configured: false)
        let (_, sync) = try await syncModels(harness)
        sync.token = F.token
        await sync.configure()
        #expect(sync.isConflictPresented)
        #expect(sync.hasConflict)
        #expect(await harness.remote.data == F.adding(starter: "centeno"))
    }

    @Test("con datos en el iPhone y GitHub sin el fichero, los sube y lo dice")
    func withDataUploads() async throws {
        let harness = SyncHarness(remote: nil, configured: false)
        let (_, sync) = try await syncModels(harness)
        sync.token = F.token
        await sync.configure()
        #expect(sync.message == SyncText.uploaded)
        #expect(sync.statusText == SyncText.upToDate)
        #expect(await harness.remote.data == F.base)
    }

    @Test("si el Llavero no deja guardar el token, lo dice con palabras de la app")
    func keychainFails() async throws {
        let harness = SyncHarness(configured: false)
        await harness.credentials.failSaving()
        let (_, sync) = try await syncModels(harness)
        sync.token = F.token
        await sync.configure()
        #expect(sync.message == SyncText.configureFailed)
        #expect(!sync.isConfigured)
    }
}
