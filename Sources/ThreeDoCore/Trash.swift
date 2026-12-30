import Foundation

public typealias TrashFile = JSONFile<Trash>

/// Etwas Gelöschtes, das sich zurückholen lässt.
public struct Deleted: Codable, Equatable, Sendable, Identifiable {
    public enum Content: Codable, Equatable, Sendable {
        case todo(Todo)
        /// `topic`: Kennung seines Themas. Leer, wenn es unter "Projekte & Next" stand.
        case project(Project, topic: String?)
        /// `of`: Kennung seines Todos oder Projekts.
        case step(Step, of: String)
        case topic(Topic)
    }

    /// Warum es gerade nicht zurückkann. Auch beim Zurückholen gelten die Grenzen.
    public enum Obstacle: Equatable, Sendable { case todosFull, topicsFull, stepsFull, ownerMissing }

    public let id: String
    public let content: Content
    /// Der Platz, an dem es stand.
    public let index: Int
    /// Der Tag, an dem es gelöscht wurde.
    public let day: String

    public init(id: String = UUID().uuidString, content: Content, index: Int, day: String) {
        self.id = id
        self.content = content
        self.index = index
        self.day = day
    }

    /// Die Kennung, wenn es ein ganzes Thema ist.
    public var topic: String? { if case .topic(let topic) = content { topic.id } else { nil } }

    /// Hält fest, was gleich gelöscht wird. `nil`, wenn es das nicht gibt oder nichts darin steht.
    public init?(_ id: String, plan: DayPlan, projects: Projects, topics: Topics) {
        func find(_ list: Projects, topic: String?) -> (Content, Int)? {
            if let i = list.items.firstIndex(where: { $0.id == id }) { return (.project(list.items[i], topic: topic), i) }
            for project in list.items {
                if let i = project.steps.firstIndex(where: { $0.id == id }) { return (.step(project.steps[i], of: project.id), i) }
            }
            return nil
        }
        var found = find(projects, topic: nil)
        if found == nil, let i = topics.items.firstIndex(where: { $0.id == id }) {
            guard !topics.items[i].isEmpty else { return nil }
            found = (.topic(topics.items[i]), i)
        }
        for topic in topics.items where found == nil { found = find(topic.projects, topic: topic.id) }
        if found == nil, let i = plan.todos.firstIndex(where: { $0.id == id }) { found = (.todo(plan.todos[i]), i) }
        for todo in plan.todos where found == nil {
            if let i = todo.steps.firstIndex(where: { $0.id == id }) { found = (.step(todo.steps[i], of: todo.id), i) }
        }
        guard let found else { return nil }
        self.init(content: found.0, index: found.1, day: plan.day)
    }

    /// `nil`: Es lässt sich zurückholen.
    public func obstacle(plan: DayPlan, projects: Projects, topics: Topics) -> Obstacle? {
        switch content {
        case .todo(let todo): return plan.canRestore(todo, from: day) ? nil : .todosFull
        case .project: return nil
        case .topic: return topics.canAdd ? nil : .topicsFull
        case .step(_, let owner):
            let steps = plan.todos.first { $0.id == owner }?.steps ?? projects.items.first { $0.id == owner }?.steps
                ?? topics.items.lazy.flatMap(\.projects.items).first { $0.id == owner }?.steps
            guard let steps else { return .ownerMissing }
            return steps.count < DayPlan.limit ? nil : .stepsFull
        }
    }

    /// Stellt es an seinen alten Platz zurück. Gibt es das Thema eines Projekts nicht mehr, kommt es zu "Projekte & Next".
    @discardableResult
    public func restore(plan: inout DayPlan, projects: inout Projects, topics: inout Topics) -> Bool {
        guard obstacle(plan: plan, projects: projects, topics: topics) == nil else { return false }
        switch content {
        case .todo(let todo): plan.restore(todo, at: index, from: day)
        case .topic(let topic): topics.restore(topic, at: index)
        case .project(let project, let topic):
            if topic.map({ topics.restore(project, at: index, in: $0) }) != true { projects.restore(project, at: index) }
        case .step(let step, let owner):
            if !plan.restore(step, at: index, of: owner), !projects.restore(step, at: index, of: owner) {
                topics.change(project: owner) { $0.restore(step, at: index, of: owner) }
            }
        }
        return true
    }
}

/// Was zuletzt gelöscht wurde, das Neueste zuerst.
public struct Trash: Codable, Equatable, Sendable {
    /// So viele Tage lässt sich Gelöschtes zurückholen.
    public static let days = 30

    public private(set) var items: [Deleted] = []

    public init() {}

    public mutating func add(_ deleted: Deleted) { items.insert(deleted, at: 0) }
    public mutating func remove(id: String) { items.removeAll { $0.id == id } }

    /// Entfernt, was zu lange her ist, und gibt es zurück.
    public mutating func prune(today: String) -> [Deleted] {
        let old = items.filter { Days.count(from: $0.day, to: today) > Self.days }
        items.removeAll { old.contains($0) }
        return old
    }
}
