import Foundation

/// Ein kommendes Projekt. Bewusst kein Todo: Es wird nicht abgehakt und zählt nirgends mit.
public struct Project: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public var title: String
    /// Der Tag, an dem es eingetragen wurde. Leer nur bei Einträgen aus einer älteren Fassung.
    public internal(set) var since: String?

    public init(id: String = UUID().uuidString, title: String, since: String? = nil) {
        self.id = id
        self.title = title
        self.since = since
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
    public private(set) var items: [Project]

    public init(_ titles: [String] = [], since: String? = nil) { items = titles.map { Project(title: $0, since: since) } }

    public func contains(_ id: String) -> Bool { items.contains { $0.id == id } }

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
        guard let i = items.firstIndex(where: { $0.id == id }), let title = DayPlan.clean(title) else { return false }
        items[i].title = title
        return true
    }

    @discardableResult
    public mutating func move(id: String, onto target: String) -> Bool {
        guard id != target, let from = items.firstIndex(where: { $0.id == id }), let to = items.firstIndex(where: { $0.id == target }) else { return false }
        items.insert(items.remove(at: from), at: to)
        return true
    }

    public mutating func remove(id: String) { items.removeAll { $0.id == id } }
}
