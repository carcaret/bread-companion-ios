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

        let expected = attended.filter { bake.done[$0.id] == nil && $0.start >= now.adding(minutes: ReminderPlanner.leadMinutes) }
        #expect(reminders.map(\.id) == expected.map { "pan-\(bake.id)-\($0.id)" })
        #expect(reminders.map(\.at) == expected.map(\.start))
        #expect(!reminders.contains { $0.id == "pan-\(bake.id)-\(attended[2].id)" })
    }

    @Test("un paso que empieza en menos de 10 min no avisa (quien acaba de empezar está delante de la app); a los 10 min, sí")
    func noReminderForImminentStep() throws {
        let bake = try sampleBake()
        let attended = bake.plan.steps.filter { ($0.kind == .hands || $0.kind == .control) && bake.done[$0.id] == nil }
        let next = try #require(attended.first)
        let id = "pan-\(bake.id)-\(next.id)"
        #expect(ReminderPlanner.leadMinutes == 10)
        #expect(!ReminderPlanner.reminders(for: bake, now: next.start.adding(minutes: -5)).contains { $0.id == id })
        #expect(!ReminderPlanner.reminders(for: bake, now: next.start.adding(minutes: -9)).contains { $0.id == id })
        #expect(ReminderPlanner.reminders(for: bake, now: next.start.adding(minutes: -10)).contains { $0.id == id })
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
