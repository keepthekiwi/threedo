import Foundation

/// Ein Todo.
public struct Todo: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public var title: String
    public var done: Bool
    /// Kam als Zusatz dazu, nachdem die drei Todos des Tages schon standen. Steht in der Liste darunter.
    public var extra: Bool
    /// Erst nach dem Tag abgehakt, im Rückblick.
    public var late: Bool
    /// Fokus: 0 keiner, 1 lila, 2 lila und dauerhaft unter den Dreiecken zu lesen.
    public var mark = 0
    /// Kennung des markierten Projekts, für das es entstanden ist.
    public var project: String?

    public init(id: String = UUID().uuidString, title: String, done: Bool = false, extra: Bool = false, late: Bool = false, project: String? = nil) {
        self.project = project
        self.id = id
        self.title = title
        self.done = done
        self.extra = extra
        self.late = late
    }

    /// Ältere Dateien kennen `late` noch nicht.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        done = try c.decode(Bool.self, forKey: .done)
        extra = try c.decode(Bool.self, forKey: .extra)
        late = try c.decodeIfPresent(Bool.self, forKey: .late) ?? false
        let mark = try c.decodeIfPresent(Int.self, forKey: .mark) ?? 0
        self.mark = (0...2).contains(mark) ? mark : 0
        project = try c.decodeIfPresent(String.self, forKey: .project)
    }
}

/// Der Plan eines Tages mit der harten Regel: drei Todos. Erst wenn eines abgehakt ist, ist wieder Platz für genau ein
/// neues. Es zählt dann als Zusatz. Mehr als drei sind nur offen, wenn ein Todo des Tages ersetzt oder sein Haken
/// zurückgenommen wurde, während noch Zusätze offen waren.
public struct DayPlan: Codable, Equatable, Sendable {
    /// Die harte Regel. Absichtlich keine Einstellung.
    public static let limit = 3
    public static let maxTitleLength = 200

    /// Kalendertag, zum Beispiel "2026-12-23".
    public private(set) var day: String
    public private(set) var todos: [Todo]

    public init(day: String, todos: [Todo] = []) {
        self.day = day
        self.todos = todos
    }

    public var base: [Todo] { todos.filter { !$0.extra } }
    public var extras: [Todo] { todos.filter(\.extra) }
    public var openCount: Int { todos.count { !$0.done } }
    public var openExtraCount: Int { todos.count { $0.extra && !$0.done } }

    /// Die drei Todos des Tages sind geschafft, auch wenn noch Zusätze offen sind. Bei weniger als drei geplanten gilt
    /// das, sobald gar nichts mehr offen ist.
    public var isMainDone: Bool { !todos.isEmpty && (openCount == 0 || (base.count >= Self.limit && base.allSatisfy(\.done))) }

    /// Drei oder mehr sind offen: kein neuer Zusatz, und bei Zusätzen lässt sich kein Haken zurücknehmen.
    public var isFull: Bool { openCount >= Self.limit }

    /// Ob gerade Platz für ein neues Todo ist. Ein freier Platz bei den drei Todos des Tages lässt sich immer füllen,
    /// auch wenn mit offenen Zusätzen schon drei offen sind.
    public var canAdd: Bool { !nextIsExtra || !isFull }

    /// Das nächste neue Todo wäre ein Zusatz: Die drei des Tages stehen schon. Wird eines davon entfernt, ist sein Platz
    /// wieder frei, und das nächste neue kommt dorthin, auch wenn es schon Zusätze gibt.
    public var nextIsExtra: Bool { base.count >= Self.limit }

    /// Fügt ein Todo hinzu. `false`, wenn die Regel es verbietet oder der Text leer ist.
    @discardableResult
    public mutating func add(_ title: String, project: String? = nil) -> Bool {
        guard canAdd, let title = Self.clean(title) else { return false }
        todos.append(Todo(title: title, extra: nextIsExtra, project: project))
        return true
    }

    /// Hakt ab oder nimmt den Haken zurück. Bei den drei Todos des Tages geht das immer. `false` bei einem Zusatz, wenn schon drei offen sind: Sein Platz ist dann neu vergeben.
    @discardableResult
    public mutating func toggle(id: String) -> Bool {
        guard let i = todos.firstIndex(where: { $0.id == id }) else { return false }
        if todos[i].done, todos[i].extra, isFull { return false }
        todos[i].done.toggle()
        todos[i].late = false
        todos[i].mark = 0
        return true
    }

    /// Schaltet den Fokus eines offenen Todos weiter: keiner, lila, angeheftet, keiner. Angeheftet ist höchstens eines,
    /// ein bisher angeheftetes bleibt lila.
    @discardableResult
    public mutating func cycleMark(id: String) -> Bool {
        guard let i = todos.firstIndex(where: { $0.id == id }), !todos[i].done else { return false }
        let next = (todos[i].mark + 1) % 3
        if next == 2 { for j in todos.indices where todos[j].mark == 2 { todos[j].mark = 1 } }
        todos[i].mark = next
        return true
    }

    /// Das Todo, das unter den Dreiecken steht.
    public var pinned: Todo? { todos.first { $0.mark == 2 && !$0.done } }

    /// Für vergangene Tage: hakt ein offenes Todo nachträglich ab oder nimmt das zurück. Was am Tag selbst erledigt
    /// wurde, bleibt unverändert.
    @discardableResult
    public mutating func toggleLate(id: String) -> Bool {
        guard let i = todos.firstIndex(where: { $0.id == id }), !todos[i].done || todos[i].late else { return false }
        todos[i].done.toggle()
        todos[i].late = todos[i].done
        return true
    }

    /// Ändert den Text. Ein leerer Text ändert nichts.
    @discardableResult
    public mutating func rename(id: String, to title: String) -> Bool {
        guard let i = todos.firstIndex(where: { $0.id == id }), let title = Self.clean(title) else { return false }
        todos[i].title = title
        return true
    }

    /// Verschiebt ein Todo an den Platz eines anderen, die dazwischen rücken auf. Die drei des Tages und die Zusätze
    /// bleiben getrennt: Ein Zusatz wird durch Ziehen nicht zu einem der ursprünglichen drei.
    @discardableResult
    public mutating func move(id: String, onto target: String) -> Bool {
        guard id != target, let from = todos.firstIndex(where: { $0.id == id }), let to = todos.firstIndex(where: { $0.id == target }),
              todos[from].extra == todos[to].extra else { return false }
        todos.insert(todos.remove(at: from), at: to)
        return true
    }

    public mutating func remove(id: String) {
        todos.removeAll { $0.id == id }
    }

    /// Neuer Tag: Er beginnt leer, auch Offenes kommt nicht mit.
    @discardableResult
    public mutating func roll(to newDay: String) -> Bool {
        guard newDay != day else { return false }
        day = newDay
        todos.removeAll()
        return true
    }

    /// Eine Zeile Text ohne Leerraum am Rand. `nil`, wenn nichts übrig bleibt.
    public static func clean(_ raw: String) -> String? {
        let line = raw.prefix(10_000).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return line.isEmpty ? nil : String(line.prefix(maxTitleLength))
    }

    /// Kalendertag eines Zeitpunkts in der Zeitzone des Mac.
    public static func dayKey(_ date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
