import Foundation
import Testing
@testable import ThreeDoCore

@Suite struct Papierkorb {
    private let day = "2026-12-30"

    /// Löscht wie die App: erst festhalten, dann entfernen.
    private func delete(_ id: String, _ plan: inout DayPlan, _ projects: inout Projects, _ topics: inout Topics) throws -> Deleted {
        let deleted = try #require(Deleted(id, plan: plan, projects: projects, topics: topics))
        if projects.contains(id) { projects.remove(id: id) } else if !topics.remove(id: id) { plan.remove(id: id) }
        #expect(Deleted(id, plan: plan, projects: projects, topics: topics) == nil)
        return deleted
    }

    @Test func allesKommtAnSeinenPlatzZurueck() throws {
        var plan = DayPlan(day: day), projects = Projects(["p1", "p2", "p3"]), topics = Topics([Topic(title: "a", projects: Projects(["x", "y", "z"])), Topic(title: "b", projects: Projects(["w"]))])
        for t in ["1", "2", "3"] { plan.add(t) }
        for t in ["s1", "s2", "s3"] {
            plan.addStep(t, to: plan.todos[1].id)
            projects.addStep(t, to: projects.items[1].id)
            let id = topics.items[0].projects.items[1].id
            topics.change(project: id) { $0.addStep(t, to: id) }
        }
        projects.toggleMark(id: projects.items[2].id)
        let before = (plan, projects, topics)
        let y = topics.items[0].projects.items[1]
        let ids = [plan.todos[1].id, plan.todos[1].steps[0].id, projects.items[0].id, projects.items[2].id, projects.items[2].steps[1].id, topics.items[0].id, y.id, y.steps[2].id]
        for id in ids {
            let deleted = try delete(id, &plan, &projects, &topics)
            #expect((plan, projects, topics) != before)
            // Auch nach dem Speichern und Laden.
            let again = try JSONDecoder().decode(Deleted.self, from: JSONEncoder().encode(deleted))
            let done = again.restore(plan: &plan, projects: &projects, topics: &topics)
            #expect(again == deleted && done && (plan, projects, topics) == before)
        }
    }

    @Test func dreiBleibtDrei() throws {
        var plan = DayPlan(day: day), projects = Projects(), topics = Topics()
        for t in ["1", "2", "3"] { plan.add(t) }
        let gone = try delete(plan.todos[0].id, &plan, &projects, &topics)
        plan.add("4")
        let refused = gone.restore(plan: &plan, projects: &projects, topics: &topics)
        #expect(!refused && plan.todos.map(\.title) == ["2", "3", "4"] && gone.obstacle(plan: plan, projects: projects, topics: topics) == .todosFull)
        // Ist eines abgehakt, kommt es als Zusatz zurück.
        plan.toggle(id: plan.todos[0].id)
        let back = gone.restore(plan: &plan, projects: &projects, topics: &topics)
        #expect(back && plan.extras.map(\.title) == ["1"] && plan.openCount == 3)

        let made = topics.add(), first = try #require(made)
        topics.rename(id: first, to: "a")
        let topic = try delete(first, &plan, &projects, &topics)
        let ids = (0..<4).map { _ in topics.add() }
        #expect(ids.compactMap { $0 }.count == 3 && ids[3] == nil && !topics.canAdd)
        #expect(topic.obstacle(plan: plan, projects: projects, topics: topics) == .topicsFull)
        // Ein leeres Thema ist nichts zum Zurückholen.
        #expect(Deleted(topics.items[0].id, plan: plan, projects: projects, topics: topics) == nil)
    }

    @Test func amNaechstenTagOffenZurueck() throws {
        var plan = DayPlan(day: day), projects = Projects(), topics = Topics()
        plan.add("1")
        plan.toggle(id: plan.todos[0].id)
        let gone = try delete(plan.todos[0].id, &plan, &projects, &topics)
        plan.roll(to: "2026-12-31")
        gone.restore(plan: &plan, projects: &projects, topics: &topics)
        #expect(plan.todos.map(\.title) == ["1"] && plan.openCount == 1)
    }

    @Test func fehlendesThemaUndFehlendesProjekt() throws {
        var plan = DayPlan(day: day), projects = Projects(), topics = Topics([Topic(title: "a", projects: Projects(["x", "y"]))])
        let x = topics.items[0].projects.items[0].id
        topics.change(project: x) { $0.addStep("s", to: x) }
        let step = try delete(topics.items[0].projects.items[0].steps[0].id, &plan, &projects, &topics)
        let project = try delete(x, &plan, &projects, &topics)
        _ = try delete(topics.items[0].id, &plan, &projects, &topics)
        #expect(step.obstacle(plan: plan, projects: projects, topics: topics) == .ownerMissing)
        project.restore(plan: &plan, projects: &projects, topics: &topics)
        step.restore(plan: &plan, projects: &projects, topics: &topics)
        #expect(projects.items.map(\.title) == ["x"] && projects.items[0].steps.map(\.title) == ["s"])
    }

    @Test func nachDreissigTagenWeg() throws {
        var trash = Trash()
        for d in ["2026-11-29", "2026-11-30", day] { trash.add(Deleted(content: .project(Project(title: d), topic: nil), index: 0, day: d)) }
        let old = trash.prune(today: day)
        #expect(old.map(\.day) == ["2026-11-29"] && trash.items.map(\.day) == [day, "2026-11-30"])
        trash.remove(id: trash.items[0].id)
        let again = try JSONDecoder().decode(Trash.self, from: JSONEncoder().encode(trash))
        #expect(again == trash && trash.items.count == 1)
    }

    @Test func themenZeigenHoechstensDrei() {
        let topics = Topics((1...5).map { Topic(id: "\($0)", title: "\($0)") })
        #expect(topics.shown(hiding: []).items.map(\.id) == ["1", "2", "3"] && topics.shown(hiding: ["1", "3"]).items.map(\.id) == ["2", "4", "5"] && !topics.canAdd)
    }

    @Test func themaGekuerztUndGerollt() {
        func topic(_ n: Int) -> Topic { Topic(title: "t", projects: Projects((0..<n).map { "\($0)" })) }
        func titles(_ rows: [ListItem]) -> [String] { rows.compactMap { if case .project(let p, _) = $0 { p.title } else { nil } } }
        // Bis fünf bleibt alles stehen.
        let five = topic(5)
        #expect(ListItem.items(for: five, short: true, offset: 0) == ListItem.items(for: five, offset: 0))
        let short = ListItem.items(for: topic(8), short: true, offset: 3)
        #expect(titles(short) == (0..<5).map { "\($0)" } && short.count == 7 && short.last == .peek)
        #expect(titles(ListItem.items(for: topic(8), offset: 0)).count == 8)
        let long = ListItem.items(for: topic(14), offset: 2)
        #expect(titles(long) == (2..<12).map { "\($0)" } && long.last == .addProject(above: 2, below: 2))
    }
}
