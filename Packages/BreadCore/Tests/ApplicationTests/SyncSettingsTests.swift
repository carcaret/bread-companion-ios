import Application
import Testing

@Suite("Qué versiones de GitHub son de este iPhone")
struct SyncSettingsTests {
    private func version(_ number: Int) -> RemoteVersion { RemoteVersion("sha_\(number)") }

    @Test("la última conocida y las enviadas sin confirmar; ninguna otra")
    func own() {
        var settings = SyncSettings(version: version(1))
        settings.noteSent(version(2))
        settings.noteSent(version(3))
        #expect([1, 2, 3].allSatisfy { settings.isOwn(version($0)) })
        #expect(!settings.isOwn(version(4)))
    }

    @Test("al confirmar una versión, lo enviado antes se olvida")
    func confirm() {
        var settings = SyncSettings(version: version(1))
        settings.noteSent(version(2))
        settings.confirm(version(3))
        #expect(settings == SyncSettings(version: version(3)))
        #expect(!settings.isOwn(version(2)))
    }

    @Test("enviar lo mismo otra vez no la repite: pasa a ser la más nueva")
    func resent() {
        var settings = SyncSettings()
        for number in [1, 2, 1] { settings.noteSent(version(number)) }
        #expect(settings.sentVersions == [version(2), version(1)])
    }

    @Test("se recuerdan las 100 últimas")
    func limit() {
        var settings = SyncSettings()
        for number in 1...101 { settings.noteSent(version(number)) }
        #expect(settings.sentVersions == (2...101).map(version))
    }
}
