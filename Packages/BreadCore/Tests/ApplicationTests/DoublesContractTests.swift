import Application
import BreadCoreTesting
import Testing

// Los dobles de BreadCoreTesting pasan los mismos tests de contrato que los adaptadores de verdad.

@Suite("Los dobles pasan los contratos")
struct DoublesContractTests {
    @Test(arguments: BreadDataStoreContract.allCases)
    func inMemoryContract(_ check: BreadDataStoreContract) async throws {
        let storage = InMemoryBreadDataStore.Storage()
        let broken = InMemoryBreadDataStore.Storage()
        await broken.fail(loading: true)
        try await check.verify(
            makeStore: { InMemoryBreadDataStore(storage: storage) },
            makeUnreadable: { InMemoryBreadDataStore(storage: broken) })
    }

    @Test(arguments: CredentialStoreContract.allCases)
    func credentialsContract(_ check: CredentialStoreContract) async throws {
        try await check.verify(makeStores: {
            let storage = InMemoryCredentialStore.Storage()
            return { InMemoryCredentialStore(storage: storage) }
        })
    }

    @Test(arguments: SyncSettingsStoreContract.allCases)
    func syncSettingsContract(_ check: SyncSettingsStoreContract) async throws {
        try await check.verify(makeStores: {
            let storage = InMemorySyncSettingsStore.Storage()
            return { InMemorySyncSettingsStore(storage: storage) }
        })
    }

    @Test(arguments: RemoteBreadDataSourceContract.allCases)
    func remoteContract(_ check: RemoteBreadDataSourceContract) async throws {
        try await check.verify(makeSource: { (InMemoryRemote(), SyncFixtures.location, SyncFixtures.token) })
    }

    @Test("el doble cuenta los guardados y falla al guardar si se le pide")
    func counts() async throws {
        let storage = InMemoryBreadDataStore.Storage()
        let store = InMemoryBreadDataStore(storage: storage)
        try await store.save(.initial)
        #expect(await storage.saves == 1)
        await storage.fail(saving: true)
        await #expect(throws: (any Error).self) { try await store.save(.initial) }
        #expect(await storage.saves == 1)
    }
}
