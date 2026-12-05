import Application
import Domain

/// Los datos de los tests de sincronización. El arnés que los usa es `SyncHarness`. El token es
/// falso: el repo es público.
public enum SyncFixtures {
    /// Dom 25 oct 2026, 10:00 en Madrid (+2 h).
    public static let now: Instant = {
        guard let date = LocalDate(iso: "2026-10-25"), let now = Instant(date, hour: 10, minute: 0, utcOffsetSeconds: 7200) else {
            fatalError("la hora de los tests de sincronización es imposible")
        }
        return now
    }()
    public static var today: LocalDate { now.localDate }
    public static let location = SyncLocation(repository: "u/r", branch: "master", path: "bread-data.json")
    public static let token = "token_falso_de_prueba"

    /// Lo que hay en el iPhone y en GitHub en la mayoría de los tests: los iniciales con una masa
    /// madre de trigo.
    public static let base: BreadData = {
        var data = BreadData.initial
        data.starters = [starter("trigo", grams: 15)]
        return data
    }()

    /// `data` con otra masa madre.
    public static func adding(starter id: String, grams: Double = 20, to data: BreadData = base) -> BreadData {
        var data = data
        data.starters.append(starter(id, grams: grams))
        return data
    }

    /// `data` con otro factor de la levadura (un cambio cualquiera).
    public static func yeast(_ factor: Double, in data: BreadData = base) -> BreadData {
        var data = data
        data.yeastFactor = factor
        return data
    }

    private static func starter(_ id: String, grams: Double) -> StarterState {
        StarterState(id: id, kind: .wheatStarter, grams: grams, hydration: 1, lastRefreshed: today, factor: 1)
    }
}
