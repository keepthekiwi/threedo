import Foundation

/// Ein kommendes Projekt. Bewusst kein Todo: Es wird nicht abgehakt und zählt nirgends mit. Abhaken lassen sich nur seine Untertodos.
public struct Project: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public var title: String
    /// Der Tag, an dem es eingetragen wurde. Leer nur bei Einträgen aus einer älteren Fassung.
    public internal(set) var since: String?
    /// Markiert: steht lila ganz oben und wird an jedem Tag auf einem freien Todo-Platz vorgeschlagen.
    public internal(set) var marked = false
    /// Untertodos, höchstens drei wie bei einem Todo.
    public internal(set) var steps: [Step] = []

    public init(id: String = UUID().uuidString, title: String, since: String? = nil) {
        self.id = id
        self.title = title
        self.since = since
    }

    /// Ältere Dateien kennen `marked` und `steps` noch nicht.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        since = try c.decodeIfPresent(String.self, forKey: .since)
        marked = try c.decodeIfPresent(Bool.self, forKey: .marked) ?? false
        steps = Array(try c.decodeIfPresent([Step].self, forKey: .steps)?.prefix(DayPlan.limit) ?? [])
    }

    /// Wie lange es das Projekt schon gibt: "today", "3 days", "2 weeks", "5 months", "1 year".
    public func age(today: String) -> String {
        guard let since else { return "" }
        func text(_ n: Int, _ one: String, _ many: String) -> String { "\(n) \(n == 1 ? one : many)" }
        let days = Days.count(from: since, to: today)
        return switch days {
        case ..<1: L("today", "heute")
        case ..<14: L(text(days, "day", "days"), text(days, "Tag", "Tage"))
        case ..<60: L(text(days / 7, "week", "weeks"), text(days / 7, "Woche", "Wochen"))
        case ..<365: L(text(days / 30, "month", "months"), text(days / 30, "Monat", "Monate"))
        default: L(text(days / 365, "year", "years"), text(days / 365, "Jahr", "Jahre"))
        }
    }
}

/// "Projekte & Next": eine Liste in eigener Reihenfolge. Anders als die Todos bleibt sie über den Tag hinaus stehen.
public struct Projects: Codable, Equatable, Sendable {
    /// So viele lassen sich markieren, passend zu den drei Todos.
    public static let maxMarked = 3

    public private(set) var items: [Project]

    public init(_ titles: [String] = [], since: String? = nil) { items = titles.map { Project(title: $0, since: since) } }

    /// Ein Projekt oder ein Untertodo eines Projekts.
    public func contains(_ id: String) -> Bool { items.contains { $0.id == id } || step(id) != nil }

    // MARK: Untertodos

    private func place(ofStep id: String) -> (Int, Int)? {
        for (i, project) in items.enumerated() {
            if let j = project.steps.firstIndex(where: { $0.id == id }) { return (i, j) }
        }
        return nil
    }

    public func step(_ id: String) -> Step? { place(ofStep: id).map { items[$0.0].steps[$0.1] } }

    public func canAddStep(to id: String) -> Bool { items.contains { $0.id == id && $0.steps.count < DayPlan.limit } }

    @discardableResult
    public mutating func addStep(_ title: String, to id: String) -> Bool {
        guard canAddStep(to: id), let title = DayPlan.clean(title), let i = items.firstIndex(where: { $0.id == id }) else { return false }
        items[i].steps.append(Step(title: title))
        return true
    }

    @discardableResult
    public mutating func toggleStep(id: String) -> Bool {
        guard let (i, j) = place(ofStep: id) else { return false }
        items[i].steps[j].done.toggle()
        return true
    }

    /// Für die Anzeige, wenn Untertodos ausgeschaltet sind. Gespeichert bleiben sie.
    public var withoutSteps: Projects {
        var plain = self
        for i in plain.items.indices { plain.items[i].steps = [] }
        return plain
    }

    // MARK: Projekte

    @discardableResult
    public mutating func add(_ title: String, on day: String? = nil) -> Bool {
        guard let title = DayPlan.clean(title) else { return false }
        items.append(Project(title: title, since: day))
        return true
    }

    /// Einträge ohne Datum zählen ab `day`. Gibt zurück, ob es welche gab.
    public mutating func fillDates(_ day: String) -> Bool {
        let missing = items.indices.filter { items[$0].since == nil }
        for i in missing { items[i].since = day }
        return !missing.isEmpty
    }

    @discardableResult
    public mutating func rename(id: String, to title: String) -> Bool {
        guard let title = DayPlan.clean(title) else { return false }
        if let i = items.firstIndex(where: { $0.id == id }) {
            items[i].title = title
        } else if let (i, j) = place(ofStep: id) {
            items[i].steps[j].title = title
        } else { return false }
        return true
    }

    /// Verschiebt ein Projekt an den Platz eines anderen. Mit `grouped` bleiben die markierten oben unter sich.
    /// Untertodos bleiben bei ihrem Projekt.
    @discardableResult
    public mutating func move(id: String, onto target: String, grouped: Bool = true) -> Bool {
        if let (i, from) = place(ofStep: id) {
            guard id != target, let (owner, to) = place(ofStep: target), owner == i else { return false }
            items[i].steps.insert(items[i].steps.remove(at: from), at: to)
            return true
        }
        guard id != target, let from = items.firstIndex(where: { $0.id == id }), let to = items.firstIndex(where: { $0.id == target }),
              !grouped || items[from].marked == items[to].marked else { return false }
        items.insert(items.remove(at: from), at: to)
        return true
    }

    public var marked: [Project] { items.filter(\.marked) }

    /// Markiert ein Projekt oder nimmt das zurück. Ein neu markiertes rückt unter die schon markierten, ein anderes an die
    /// Spitze der übrigen. `false`, wenn schon drei markiert sind.
    @discardableResult
    public mutating func toggleMark(id: String) -> Bool {
        guard let i = items.firstIndex(where: { $0.id == id }), items[i].marked || marked.count < Self.maxMarked else { return false }
        var project = items.remove(at: i)
        project.marked.toggle()
        items.insert(project, at: marked.count)
        groupMarked()
        return true
    }

    /// Bringt die markierten nach oben, sonst bleibt die Reihenfolge. Gibt zurück, ob sich etwas geändert hat.
    @discardableResult
    public mutating func groupMarked() -> Bool {
        let sorted = marked + items.filter { !$0.marked }
        guard sorted != items else { return false }
        items = sorted
        return true
    }

    /// Dieselbe Liste ohne Markierungen, für die Anzeige bei ausgeschalteter Funktion.
    public var unmarked: Projects {
        var plain = self
        for i in plain.items.indices { plain.items[i].marked = false }
        return plain
    }

    /// Markierte Projekte, für die heute noch kein Todo entstanden ist.
    public func suggestions(for plan: DayPlan) -> [Project] {
        marked.filter { project in !plan.todos.contains { $0.project == project.id } }
    }

    /// Entfernt ein Projekt samt Untertodos oder ein einzelnes Untertodo.
    public mutating func remove(id: String) {
        if let (i, j) = place(ofStep: id) { items[i].steps.remove(at: j) } else { items.removeAll { $0.id == id } }
    }

    /// Holt ein gelöschtes zurück. Sind inzwischen drei andere markiert, kommt es ohne Markierung.
    mutating func restore(_ project: Project, at index: Int) {
        var project = project
        if marked.count >= Self.maxMarked { project.marked = false }
        items.insert(project, at: min(max(index, 0), items.count))
        groupMarked()
    }

    mutating func restore(_ step: Step, at index: Int, of id: String) -> Bool {
        guard canAddStep(to: id), let i = items.firstIndex(where: { $0.id == id }) else { return false }
        items[i].steps.insert(step, at: min(max(index, 0), items[i].steps.count))
        return true
    }
}
