import Foundation

public typealias TopicsFile = JSONFile<Topics>

/// Ein Thema mit eigenem Widget auf dem Schreibtisch: eine Überschrift, darunter Projekte wie in "Projekte & Next".
public struct Topic: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public internal(set) var title: String
    public internal(set) var projects: Projects

    public init(id: String = UUID().uuidString, title: String = "", projects: Projects = Projects()) {
        self.id = id
        self.title = title
        self.projects = projects
    }

    /// Gerade angelegt und noch ohne jeden Inhalt.
    public var isEmpty: Bool { title.isEmpty && projects.items.isEmpty }
}

/// Alle Themen. Ihre Projekte bleiben unter sich: Markierte stehen dort oben, werden aber nicht als Todo vorgeschlagen.
public struct Topics: Codable, Equatable, Sendable {
    /// So viele Themen-Widgets gibt es höchstens. Die beiden anderen Widgets zählen nicht dazu.
    public static let limit = 3

    public private(set) var items: [Topic]

    /// Ob noch Platz für ein neues ist. Auch ausgeblendete belegen einen.
    public var canAdd: Bool { items.count < Self.limit }

    /// Die Themen, deren Widgets zu sehen sind. Wer aus einer älteren Fassung mehr als drei hat, behält alle, sieht aber nur drei.
    public func shown(hiding hidden: Set<String>) -> Topics { Topics(Array(items.filter { !hidden.contains($0.id) }.prefix(Self.limit))) }

    public init(_ items: [Topic] = []) { self.items = items }

    public func contains(_ id: String) -> Bool { items.contains { $0.id == id } }

    /// Das Thema, zu dem dieses Projekt oder Untertodo gehört.
    public func owner(of project: String) -> String? { items.first { $0.projects.contains(project) }?.id }

    /// Legt ein leeres Thema an und gibt seine Kennung zurück. `nil`, wenn es schon drei gibt.
    public mutating func add() -> String? {
        guard canAdd else { return nil }
        let topic = Topic()
        items.append(topic)
        return topic.id
    }

    /// Gibt einem Thema oder einem seiner Projekte einen neuen Text.
    @discardableResult
    public mutating func rename(id: String, to title: String) -> Bool {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return change(project: id) { $0.rename(id: id, to: title) } }
        guard let title = DayPlan.clean(title) else { return false }
        items[i].title = title
        return true
    }

    @discardableResult
    public mutating func addProject(_ title: String, to topic: String, on day: String? = nil) -> Bool {
        guard let i = items.firstIndex(where: { $0.id == topic }) else { return false }
        return items[i].projects.add(title, on: day)
    }

    /// Entfernt ein Thema samt Projekten oder ein einzelnes Projekt.
    @discardableResult
    public mutating func remove(id: String) -> Bool {
        guard contains(id) else {
            return change(project: id) {
                $0.remove(id: id)
                return true
            }
        }
        items.removeAll { $0.id == id }
        return true
    }

    /// Holt ein gelöschtes Thema samt Projekten zurück.
    mutating func restore(_ topic: Topic, at index: Int) {
        guard canAdd, !contains(topic.id) else { return }
        items.insert(topic, at: min(max(index, 0), items.count))
    }

    mutating func restore(_ project: Project, at index: Int, in topic: String) -> Bool {
        guard let i = items.firstIndex(where: { $0.id == topic }) else { return false }
        items[i].projects.restore(project, at: index)
        return true
    }

    /// Ändert die Liste, in der dieses Projekt oder Untertodo steht. `false`, wenn es keine gibt oder sich nichts geändert hat.
    @discardableResult
    public mutating func change(project id: String, _ body: (inout Projects) -> Bool) -> Bool {
        guard let i = items.firstIndex(where: { $0.projects.contains(id) }) else { return false }
        return body(&items[i].projects)
    }

    /// Bringt in jedem Thema die markierten nach oben. Gibt zurück, ob sich etwas geändert hat.
    public mutating func groupMarked() -> Bool {
        var changed = false
        for i in items.indices where items[i].projects.groupMarked() { changed = true }
        return changed
    }

    /// Dieselben Themen ohne Markierungen, für die Anzeige bei ausgeschalteter Funktion.
    public var unmarked: Topics { Topics(items.map { Topic(id: $0.id, title: $0.title, projects: $0.projects.unmarked) }) }

    /// Für die Anzeige, wenn Untertodos ausgeschaltet sind. Gespeichert bleiben sie.
    public var withoutSteps: Topics { Topics(items.map { Topic(id: $0.id, title: $0.title, projects: $0.projects.withoutSteps) }) }

    /// Ohne angefangene Themen, in die nie etwas eingetragen wurde.
    public var withoutEmpty: Topics { Topics(items.filter { !$0.isEmpty }) }
}
