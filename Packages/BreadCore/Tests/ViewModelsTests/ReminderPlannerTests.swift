import Application
import BreadCoreTesting
@testable import Domain
import Presentation
import Testing
import ViewModels

@Suite("Qué avisos programar")
struct ReminderPlannerTests {
    /// La horneada de los datos de ejemplo: trigo con masa madre, con el primer paso hecho.
    private func sampleBake() throws -> Bake {
        try #require(BreadDataStoreContract.sample.activeBake)
    }

    @Test("un aviso por paso con manos o control no hecho y futuro, a su hora; nada de esperas, horno ni pasos hechos")
    func onlyFutureHandsAndControls() throws {
        let bake = try sampleBake()
        let steps = bake.plan.steps
        // Ahora: a la hora del tercer paso con manos o control. Ese paso ya no es futuro.
        let attended = steps.filter { $0.kind == .hands || $0.kind == .control }
        try #require(attended.count > 3)
        let now = attended[2].start

        let reminders = ReminderPlanner.reminders(for: bake, now: now)

        let quietUntil = try #require(bake.lastActed).adding(minutes: ReminderPlanner.leadMinutes)
        let expected = attended.filter { bake.done[$0.id] == nil && $0.start > now && $0.start >= quietUntil }
        #expect(reminders.map(\.id) == expected.map { "pan-\(bake.id)-\($0.id)" })
        #expect(reminders.map(\.at) == expected.map(\.start))
        #expect(!reminders.contains { $0.id == "pan-\(bake.id)-\(attended[2].id)" })
    }

    /// Dos pliegues a las 16:21 y a las 16:51, con la mezcla marcada a `marked`.
    private func folds(marked: Instant) throws -> (bake: Bake, first: Instant) {
        let first = try #require(Instant(LocalDate(year: 2026, month: 12, day: 18)!, hour: 16, minute: 21, utcOffsetSeconds: 3600))
        let steps = [
            PlannedStep(id: "mix", action: .mix, kind: .hands, start: first.adding(minutes: -60), minutes: 20),
            PlannedStep(id: .fold(1), action: .fold(1), kind: .hands, start: first, minutes: 5),
            PlannedStep(id: .fold(2), action: .fold(2), kind: .hands, start: first.adding(minutes: 30), minutes: 5),
        ]
        let plan = Plan(options: PlanOptions(fermentRatio: 0.2, lastRefreshInoculum: nil, bulkPlace: .ambient, proofPlace: .ambient,
                                             yeastBoost: false),
                        steps: steps, doughCelsius: 24)
        var bake = Bake(id: "b", request: try sampleBake().request, plan: plan)
        bake.done["mix"] = marked
        return (bake, first)
    }

    @Test("un paso que empieza menos de 10 min después de lo último hecho no avisa (quien lo ha hecho está delante de la app); a los 10 min, sí")
    func noReminderRightAfterActing() throws {
        let first = try #require(Instant(LocalDate(year: 2026, month: 12, day: 18)!, hour: 16, minute: 21, utcOffsetSeconds: 3600))
        #expect(ReminderPlanner.leadMinutes == 10)
        for (minutesBefore, reminds) in [(5, false), (9, false), (10, true)] {
            let (bake, _) = try folds(marked: first.adding(minutes: -minutesBefore))
            let ids = ReminderPlanner.reminders(for: bake, now: first.adding(minutes: -minutesBefore)).map(\.id)
            #expect(ids.contains("pan-b-fold-1") == reminds, "marcada \(minutesBefore) min antes")
            #expect(ids.contains("pan-b-fold-2"))
        }
    }

    @Test("reprogramar los avisos poco antes de un paso (al abrir la app, al sincronizar) no le quita el suyo")
    func reschedulingKeepsAnImminentStep() throws {
        // La mezcla, marcada a las 15:26; a las 16:16 se abre la app y se reprograma todo.
        let (bake, first) = try folds(marked: try #require(Instant(LocalDate(year: 2026, month: 12, day: 18)!, hour: 15, minute: 26,
                                                                    utcOffsetSeconds: 3600)))
        let reminders = ReminderPlanner.reminders(for: bake, now: first.adding(minutes: -5))
        #expect(reminders.map(\.id) == ["pan-b-fold-1", "pan-b-fold-2"])
        #expect(reminders.first?.at == first)
        // A su hora ya no es futuro: no se programa una alarma para un momento que ya ha pasado.
        #expect(ReminderPlanner.reminders(for: bake, now: first).map(\.id) == ["pan-b-fold-2"])
    }

    @Test("sin nada hecho todavía, avisa todo lo futuro")
    func nothingDoneRemindsEverythingAhead() throws {
        let (marked, first) = try folds(marked: Instant(secondsSinceEpoch: 0, utcOffsetSeconds: 3600))
        let bake = Bake(id: "b", request: marked.request, plan: marked.plan)
        #expect(bake.lastActed == nil)
        // La mezcla ya ha pasado; los dos pliegues, no, aunque el primero toque en 2 min.
        #expect(ReminderPlanner.reminders(for: bake, now: first.adding(minutes: -2)).map(\.id) == ["pan-b-fold-1", "pan-b-fold-2"])
    }

    @Test("un paso hecho no avisa aunque su hora sea futura")
    func doneStepsDoNotRemind() throws {
        let bake = try sampleBake()
        let first = try #require(bake.plan.steps.first)
        try #require(bake.done[first.id] != nil)
        let reminders = ReminderPlanner.reminders(for: bake, now: first.start.adding(minutes: -60))
        #expect(!reminders.contains { $0.id == "pan-\(bake.id)-\(first.id)" })
        #expect(!reminders.isEmpty)
    }

    @Test("los ids son estables: la misma horneada da los mismos avisos")
    func stableIDs() throws {
        let bake = try sampleBake()
        let now = try #require(bake.plan.steps.first).start
        #expect(ReminderPlanner.reminders(for: bake, now: now) == ReminderPlanner.reminders(for: bake, now: now))
        #expect(ReminderPlanner.reminders(for: bake, now: now).allSatisfy { $0.id.hasPrefix("pan-\(bake.id)-") })
    }

    @Test("título del paso; cuerpo con su primera línea y, en un control, «Mira si está lista»")
    func titleAndBody() throws {
        let bake = try sampleBake()
        let now = try #require(bake.plan.steps.first).start
        let reminders = ReminderPlanner.reminders(for: bake, now: now)
        for reminder in reminders {
            let id = String(reminder.id.dropFirst("pan-\(bake.id)-".count))
            let step = try #require(bake.plan.steps.first { $0.id.rawValue == id })
            #expect(reminder.title == StepText.title(step, in: bake.plan))
            if step.kind == .control {
                #expect(reminder.body == "Mira si está lista")
            } else if let line = StepText.lines(step).first {
                #expect(reminder.body == line)
            }
        }
        #expect(reminders.contains { $0.body == "Mira si está lista" })
    }

    @Test("como mucho 60 avisos, los primeros")
    func cappedAtSixty() throws {
        let start = try #require(Instant(LocalDate(year: 2026, month: 10, day: 2)!, hour: 8, minute: 0, utcOffsetSeconds: 7200))
        let steps = (1...80).map { index in
            PlannedStep(id: .fold(index), action: .fold(index), kind: .hands, start: start.adding(minutes: index * 10), minutes: 5)
        }
        let plan = Plan(options: PlanOptions(fermentRatio: 0.2, lastRefreshInoculum: nil, bulkPlace: .ambient, proofPlace: .ambient,
                                             yeastBoost: false),
                        steps: steps, doughCelsius: 24)
        let bake = Bake(id: "b", request: try sampleBake().request, plan: plan)

        let reminders = ReminderPlanner.reminders(for: bake, now: start)

        #expect(reminders.count == 60)
        #expect(reminders.first?.id == "pan-b-fold-1")
        #expect(reminders.last?.id == "pan-b-fold-60")
    }
}
