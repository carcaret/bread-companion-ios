import Presentation
import Testing

@Suite("Textos de la copia en GitHub")
struct SyncTextTests {
    @Test("la sección de Ajustes se llama «Copia en GitHub»")
    func section() {
        #expect(SyncText.section == "Copia en GitHub")
    }

    @Test("el estado en palabras llanas: sin configurar, al día, subiendo, con cambios sin subir o en conflicto")
    func states() {
        #expect(SyncText.notConfigured == "Sin configurar")
        #expect(SyncText.unverified == "Sin comprobar")
        #expect(SyncText.upToDate == "Al día")
        #expect(SyncText.uploading == "Subiendo…")
        #expect(SyncText.pending == "Hay cambios sin subir")
        #expect(SyncText.conflictTitle == "Conflicto con GitHub")
    }

    // Como en gym (repaso de la HIG, 2026-10-28): qué pasa y qué revisar, con los nombres de los
    // campos de la sección; sin códigos de error ni jerga.
    @Test("los errores dicen qué pasa y qué revisar, sin códigos ni jerga")
    func reasons() {
        #expect(SyncText.offline == "Sin conexión con GitHub.")
        #expect(SyncText.tokenRejected == "GitHub no acepta el token. Revisa el token y el repositorio.")
        #expect(SyncText.remoteNotFound == "GitHub no encuentra el repositorio, la rama o el fichero. Revísalos.")
        #expect(SyncText.invalidRemoteContent == "Lo que hay en GitHub no son datos de esta app.")
        #expect(SyncText.remoteFailed == "GitHub ha respondido con un error. Prueba más tarde.")
        let all = [SyncText.writeRejected, SyncText.offline, SyncText.tokenRejected, SyncText.remoteNotFound, SyncText.invalidRemoteContent, SyncText.remoteFailed,
                   SyncText.uploadFailed(SyncText.offline), SyncText.downloadFailed(SyncText.offline)]
        for text in all {
            #expect(!text.contains(where: \.isNumber) && !text.contains("PAT") && !text.contains("sha") && !text.contains(".json"), "\(text)")
        }
    }

    @Test("un fallo al subir o al bajar dice cuál y por qué")
    func failures() {
        #expect(SyncText.uploadFailed(SyncText.offline) == "No se pudo subir a GitHub. Sin conexión con GitHub.")
        #expect(SyncText.downloadFailed(SyncText.tokenRejected)
            == "No se pudo bajar de GitHub. GitHub no acepta el token. Revisa el token y el repositorio.")
    }

    // Como en gym (2026-10-27): qué datos se quedan, sin flechas ni nombres de fichero.
    @Test("el conflicto y la descarga dicen qué datos se quedan, sin flechas ni nombres de fichero")
    func choices() {
        #expect(SyncText.keepLocal == "Usar los de este iPhone")
        #expect(SyncText.keepRemote == "Usar los de GitHub")
        #expect(SyncText.conflictMessage == "GitHub tiene datos distintos de los de este iPhone. ¿Cuáles quieres conservar?")
        #expect(SyncText.downloadConfirm == "Sustituir")
        for text in [SyncText.conflictMessage, SyncText.downloadMessage] {
            #expect(!text.contains(".json") && !text.contains("→"), "\(text)")
        }
    }

    @Test("lo que abre otra cosa lleva «…»; lo que se hace al momento, no")
    func ellipsis() {
        #expect(SyncText.resolveConflict.hasSuffix("…"))
        #expect(SyncText.download.hasSuffix("…"))
        #expect(!SyncText.syncNow.hasSuffix("…"))
        #expect(!SyncText.save.hasSuffix("…"))
    }

    @Test("los valores por defecto se dicen en los campos vacíos: rama main y fichero bread-data.json")
    func prompts() {
        #expect(SyncText.branchPrompt == "master")
        #expect(SyncText.pathPrompt == "bread-data.json")
    }
}
