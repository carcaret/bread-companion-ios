import Application
import Domain
import RecipeCatalog
import Testing

@Suite("Borrador de un plan nuevo")
struct PlanDraftTests {
    // El 2026-10-02 es viernes. Hora de verano (+2 h).
    private let offset = 7200

    private func day(_ iso: String) throws -> LocalDate {
        try #require(LocalDate(iso: iso))
    }

    private func at(_ iso: String, _ hour: Int, _ minute: Int = 0, second: Int = 0, offset: Int = 7200) throws -> Instant {
        let date = try day(iso)
        return try #require(Instant(date, hour: hour, minute: minute, second: second, utcOffsetSeconds: offset))
    }

    private func recipe(_ id: String) throws -> Recipe {
        try #require(try RecipeCatalog.all().first { $0.id == id })
    }

    private func trigo(grams: Double = 15) throws -> StarterState {
        StarterState(id: "trigo", kind: .wheatStarter, grams: grams, hydration: 1, lastRefreshed: try day("2026-09-23"), factor: 1)
    }

    /// Una receta de trigo con la levadura antes que la masa madre, para ver qué fermento se elige.
    private func yeastFirst() throws -> Recipe {
        let wheat = try recipe("wheat")
        let ferments = [wheat.ferments.first { $0.kind == .freshYeast }, wheat.ferments.first { $0.kind == .wheatStarter }].compactMap { $0 }
        return Recipe(id: "yeast-first", name: wheat.name, hydration: wheat.hydration, saltRatio: wheat.saltRatio, extras: wheat.extras,
                      scald: wheat.scald, ferments: ferments, steps: wheat.steps, pieceWeight: wheat.pieceWeight,
                      vessels: wheat.vessels, defaultVessel: wheat.defaultVessel,
                      rules: wheat.rules, controls: wheat.controls)
    }

    private func data(starters: [StarterState] = [], molds: [Int] = []) -> BreadData {
        var data = BreadData.initial
        data.starters = starters
        data.settings.home = Home(day: 24, night: 20, ovenLight: 27)
        data.settings.equipment = Equipment(pots: 1, molds: molds)
        return data
    }

    // MARK: - Valores por defecto

    @Test("por defecto: la receta, su recipiente (el trigo, suelto), 2 piezas y su peso, listo mañana a las 14:00, empezar a los 15 min siguientes y la casa de los ajustes")
    func defaults() throws {
        let wheat = try recipe("wheat")
        let draft = PlanDraft(recipe: wheat, data: data(starters: [try trigo()]), now: try at("2026-10-02", 11, 20), utcOffsets: UTCOffsets(fixed: offset))
        #expect(draft.recipeID == "wheat")
        #expect(draft.ferment == .wheatStarter)
        #expect(draft.vessel == .loose)
        #expect(draft.pieces == 2)
        #expect(draft.pieceWeight == 960)
        #expect(draft.anchor == .readyBy(try at("2026-10-03", 14)))
        #expect(draft.earliestStart == (try at("2026-10-02", 11, 30)))
        #expect(draft.day == 24)
        #expect(draft.night == 20)
        #expect(draft.ovenLight == 27)
        #expect(draft.canUseOvenLight)
        #expect(draft.extraBlocked.isEmpty)
    }

    @Test("con molde, tantas piezas como moldes y el peso de la receta (700 g el centeno)")
    func moldPieces() throws {
        let draft = PlanDraft(recipe: try recipe("rye"), data: data(molds: [20, 20, 20]), now: try at("2026-10-02", 11), utcOffsets: UTCOffsets(fixed: offset))
        #expect(draft.recipeID == "rye")
        #expect(draft.vessel == .mold(cm: 20))
        #expect(draft.pieces == 3)
        #expect(draft.pieceWeight == 700)
    }

    @Test("con molde y sin ningún molde en los ajustes, una pieza")
    func moldPiecesWithoutMolds() throws {
        let draft = PlanDraft(recipe: try recipe("rye"), data: data(molds: []), now: try at("2026-10-02", 11), utcOffsets: UTCOffsets(fixed: offset))
        #expect(draft.pieces == 1)
    }

    @Test("no antes de ahora: «empezar desde» pasa a los 15 min siguientes a ahora; si ya era después, se queda")
    func notBefore() throws {
        var draft = PlanDraft(recipe: try recipe("wheat"), data: data(), now: try at("2026-10-02", 11), utcOffsets: UTCOffsets(fixed: offset))
        draft.earliestStart = try at("2026-10-02", 9)
        draft.anchor = .startAt(try at("2026-10-02", 9))
        draft.notBefore(try at("2026-10-02", 11, 20))
        #expect(draft.earliestStart == (try at("2026-10-02", 11, 30)))
        #expect(draft.anchor == .startAt(try at("2026-10-02", 11, 30)))

        draft.earliestStart = try at("2026-10-02", 15)
        draft.anchor = .readyBy(try at("2026-10-03", 14))
        draft.notBefore(try at("2026-10-02", 11, 20))
        #expect(draft.earliestStart == (try at("2026-10-02", 15)))
        #expect(draft.anchor == .readyBy(try at("2026-10-03", 14)))
    }

    @Test("el fermento es el primero de la receta con masa madre en el tarro; si no hay ninguna, el primero de la receta")
    func defaultFerment() throws {
        let recipe = try yeastFirst()
        let now = try at("2026-10-02", 11)
        #expect(PlanDraft(recipe: recipe, data: data(starters: [try trigo()]), now: now, utcOffsets: UTCOffsets(fixed: offset)).ferment == .wheatStarter)
        #expect(PlanDraft(recipe: recipe, data: data(), now: now, utcOffsets: UTCOffsets(fixed: offset)).ferment == .freshYeast)
        let rye = StarterState(id: "centeno", kind: .ryeStarter, grams: 30, hydration: 1, lastRefreshed: try day("2026-09-23"), factor: 1)
        #expect(PlanDraft(recipe: recipe, data: data(starters: [rye]), now: now, utcOffsets: UTCOffsets(fixed: offset)).ferment == .freshYeast)
    }

    @Test("empezar se redondea a los 15 min siguientes; en punto, se queda")
    func earliestStartRounding() throws {
        let wheat = try recipe("wheat")
        func earliest(_ now: Instant) -> Instant {
            PlanDraft(recipe: wheat, data: data(), now: now, utcOffsets: UTCOffsets(fixed: offset)).earliestStart
        }
        #expect(earliest(try at("2026-10-02", 11, 30)) == (try at("2026-10-02", 11, 30)))
        #expect(earliest(try at("2026-10-02", 11, 30, second: 1)) == (try at("2026-10-02", 11, 45)))
        #expect(earliest(try at("2026-10-02", 23, 50)) == (try at("2026-10-03", 0, 0)))
    }

    @Test("«mañana» es el día local siguiente al de ahora: a las 00:30 del sábado, el domingo")
    func tomorrowIsLocal() throws {
        let wheat = try recipe("wheat")
        // Sábado 00:30 en España es viernes 22:30 en UTC.
        let draft = PlanDraft(recipe: wheat, data: data(), now: try at("2026-10-03", 0, 30), utcOffsets: UTCOffsets(fixed: offset))
        #expect(draft.anchor == .readyBy(try at("2026-10-04", 14)))
    }

    @Test("«mañana a las 14:00» usa la diferencia con UTC de mañana (el cambio de hora de octubre)")
    func tomorrowAfterTimeChange() throws {
        let wheat = try recipe("wheat")
        let offsets = UTCOffsets([(from: try day("2026-03-29"), seconds: 7200),
                                  (from: try day("2026-10-25"), seconds: 3600)])
        let draft = PlanDraft(recipe: wheat, data: data(), now: try at("2026-10-24", 10), utcOffsets: offsets)
        #expect(draft.anchor == .readyBy(try at("2026-10-25", 14, offset: 3600)))
    }

    @Test("elegir otra receta cambia el fermento, el recipiente, las piezas y el peso; lo demás se queda")
    func chooseRecipe() throws {
        let data = data(starters: [try trigo()], molds: [20, 20])
        var draft = PlanDraft(recipe: try recipe("wheat"), data: data, now: try at("2026-10-02", 11), utcOffsets: UTCOffsets(fixed: offset))
        draft.day = 22
        let before = draft
        draft.choose(try recipe("rye"), data: data)
        #expect(draft.recipeID == "rye")
        #expect(draft.ferment == .ryeStarter)
        #expect(draft.vessel == .mold(cm: 20))
        #expect(draft.pieces == 2)
        #expect(draft.pieceWeight == 700)
        #expect(draft.anchor == before.anchor)
        #expect(draft.earliestStart == before.earliestStart)
        #expect(draft.day == 22)
    }

    // MARK: - El recipiente

    @Test("elegir el recipiente: el peso que pasa de su máximo baja al máximo; las piezas se quedan")
    func chooseVessel() throws {
        let wheat = try recipe("wheat")
        var draft = PlanDraft(recipe: wheat, data: data(), now: try at("2026-10-02", 11), utcOffsets: UTCOffsets(fixed: offset))
        draft.pieceWeight = 1000
        draft.choose(vessel: .pot, in: wheat)
        #expect(draft.vessel == .pot)
        #expect(draft.pieceWeight == 1000)
        draft.choose(vessel: .mold(cm: 20), in: wheat)
        #expect(draft.vessel == .mold(cm: 20))
        #expect(draft.pieceWeight == 700)
        #expect(draft.pieces == 2)
        draft.choose(vessel: .loose, in: wheat)
        #expect(draft.pieceWeight == 700)
    }

    @Test("un recipiente que la receta no admite no se elige")
    func chooseVesselNotAdmitted() throws {
        let rye = try recipe("rye")
        var draft = PlanDraft(recipe: rye, data: data(), now: try at("2026-10-02", 11), utcOffsets: UTCOffsets(fixed: offset))
        draft.choose(vessel: .loose, in: rye)
        #expect(draft.vessel == .mold(cm: 20))
    }

    @Test("el peso por pieza no pasa del máximo del recipiente")
    func maxPieceWeight() throws {
        let wheat = try recipe("wheat")
        var draft = PlanDraft(recipe: wheat, data: data(), now: try at("2026-10-02", 11), utcOffsets: UTCOffsets(fixed: offset))
        #expect(draft.maxPieceWeight == 1000)
        draft.choose(vessel: .pot, in: wheat)
        #expect(draft.maxPieceWeight == 2000)
        // Puesto a mano por encima, la petición lo deja en el máximo.
        draft.choose(vessel: .loose, in: wheat)
        draft.pieceWeight = 1500
        let request = try #require(draft.request(recipes: [wheat], data: data(), offsets: UTCOffsets(fixed: offset)))
        #expect(request.pieceWeight == 1000)
    }

    // MARK: - La petición

    @Test("la petición lleva los huecos de los ajustes, las masas madre y la levadura de los datos, el equipo, la casa del borrador y las diferencias con UTC dadas")
    func request() throws {
        var data = data(starters: [try trigo()])
        data.yeastFactor = 1.3
        let work = Gap(weekdays: [1, 2, 3, 4, 5], start: TimeOfDay(hour: 9, minute: 0), end: TimeOfDay(hour: 14, minute: 0))
        data.settings.gaps.append(NamedGap(id: "work", name: "Trabajo", gap: work))
        let wheat = try recipe("wheat")
        var draft = PlanDraft(recipe: wheat, data: data, now: try at("2026-10-02", 11, 20), utcOffsets: UTCOffsets(fixed: offset))
        draft.day = 22
        draft.night = 18
        let extra = Span(start: try at("2026-10-02", 18), end: try at("2026-10-02", 20))
        draft.extraBlocked = [extra]
        let offsets = UTCOffsets([(from: try day("2026-03-29"), seconds: 7200),
                                  (from: try day("2026-10-25"), seconds: 3600)])

        let request = try #require(draft.request(recipes: try RecipeCatalog.all(), data: data, offsets: offsets))

        #expect(request.recipe == wheat)
        #expect(request.ferment == .wheatStarter)
        #expect(request.pieces == 2)
        #expect(request.pieceWeight == 960)
        #expect(request.vessel == .loose)
        #expect(request.anchor == draft.anchor)
        #expect(request.earliestStart == draft.earliestStart)
        #expect(request.home == Home(day: 22, night: 18, ovenLight: 27))
        #expect(request.gaps == [BreadData.initial.settings.gaps[0].gap, work])
        #expect(request.extraBlocked == [extra])
        #expect(request.equipment == data.settings.equipment)
        #expect(request.starters == data.starters)
        #expect(request.yeastFactor == 1.3)
        #expect(request.utcOffsets == offsets)
        #expect(request.ovenLightAllowed)
    }

    @Test("el horno con la luz de este plan: su temperatura, si se puede usar, las esperas sin él y las encendidas van en la petición")
    func ovenLightInRequest() throws {
        let wheat = try recipe("wheat")
        var draft = PlanDraft(recipe: wheat, data: data(), now: try at("2026-10-02", 11), utcOffsets: UTCOffsets(fixed: offset))
        #expect(draft.ovenLightRefused.isEmpty)
        draft.ovenLight = 29
        draft.canUseOvenLight = false
        draft.ovenLightRefused = [.bulk]
        draft.ovenLightForced = [.proof]
        let request = try #require(draft.request(recipes: [wheat], data: data(), offsets: UTCOffsets(fixed: offset)))
        #expect(request.home == Home(day: 24, night: 20, ovenLight: 29))
        #expect(!request.ovenLightAllowed)
        #expect(request.ovenLightRefused == [.bulk])
        #expect(request.ovenLightForced == [.proof])
    }

    @Test("sin la receta del borrador no hay petición")
    func requestWithoutRecipe() throws {
        var draft = PlanDraft(recipe: try recipe("wheat"), data: data(), now: try at("2026-10-02", 11), utcOffsets: UTCOffsets(fixed: offset))
        draft.recipeID = "focaccia"
        #expect(draft.request(recipes: try RecipeCatalog.all(), data: data(), offsets: UTCOffsets(fixed: offset)) == nil)
    }
}
