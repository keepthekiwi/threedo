import Foundation

/// Ein Untertodo: ein kleiner Schritt eines der drei Todos des Tages.
public struct Step: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public var title: String
    public var done: Bool
    /// Fokus wie bei einem Todo: 0 keiner, 1 lila, 2 lila und dauerhaft unter den Dreiecken zu lesen.
    public var mark = 0

    public init(id: String = UUID().uuidString, title: String, done: Bool = false) {
        self.id = id
        self.title = title
        self.done = done
    }

    /// Ältere Dateien kennen `mark` noch nicht.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        done = try c.decode(Bool.self, forKey: .done)
        let mark = try c.decodeIfPresent(Int.self, forKey: .mark) ?? 0
        self.mark = (0...2).contains(mark) ? mark : 0
    }
}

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
    /// Untertodos, höchstens drei.
    public var steps: [Step] = []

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
        steps = Array(try c.decodeIfPresent([Step].self, forKey: .steps)?.prefix(DayPlan.limit) ?? [])
    }

    /// Offen und im Fokus, es selbst oder eines seiner offenen Untertodos. Dann bleibt es auch am nächsten Tag stehen.
    public var isFocused: Bool { focus(atLeast: 1) }
    fileprivate var isPinned: Bool { focus(atLeast: 2) }
    private func focus(atLeast level: Int) -> Bool { !done && (mark >= level || steps.contains { !$0.done && $0.mark >= level }) }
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

    /// Die drei Todos des Tages sind geschafft, auch wenn noch Zusätze offen sind. Bei weniger als drei geplanten gilt
    /// das, sobald gar nichts mehr offen ist.
    public var isMainDone: Bool { !todos.isEmpty && (openCount == 0 || (base.count >= Self.limit && base.allSatisfy(\.done))) }

    /// Mit diesem Todo sind alle drei des Tages geschafft. Weniger als drei oder ein Zusatz zählen nicht.
    public func completesThree(_ id: String) -> Bool {
        base.count >= Self.limit && base.allSatisfy(\.done) && base.contains { $0.id == id }
    }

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
        for j in todos[i].steps.indices { todos[i].steps[j].mark = 0 }
        return true
    }

    /// Schaltet den Fokus eines offenen Todos oder Untertodos weiter: keiner, lila, angeheftet, keiner. Angeheftet ist höchstens eines,
    /// ein bisher angeheftetes bleibt lila.
    @discardableResult
    public mutating func cycleMark(id: String) -> Bool {
        if let i = todos.firstIndex(where: { $0.id == id }), !todos[i].done {
            let next = (todos[i].mark + 1) % 3
            if next == 2 { unpin() }
            todos[i].mark = next
        } else if let (i, j) = place(ofStep: id), !todos[i].done, !todos[i].steps[j].done {
            let next = (todos[i].steps[j].mark + 1) % 3
            if next == 2 { unpin() }
            todos[i].steps[j].mark = next
        } else { return false }
        return true
    }

    private mutating func unpin() {
        for i in todos.indices {
            if todos[i].mark == 2 { todos[i].mark = 1 }
            for j in todos[i].steps.indices where todos[i].steps[j].mark == 2 { todos[i].steps[j].mark = 1 }
        }
    }

    /// Das Todo oder Untertodo, das unter den Dreiecken steht.
    public var pinned: (id: String, title: String)? {
        for todo in todos where !todo.done {
            if todo.mark == 2 { return (todo.id, todo.title) }
            if let step = todo.steps.first(where: { $0.mark == 2 && !$0.done }) { return (step.id, step.title) }
        }
        return nil
    }

    /// Für vergangene Tage: hakt ein offenes Todo nachträglich ab oder nimmt das zurück. Was am Tag selbst erledigt
    /// wurde, bleibt unverändert.
    @discardableResult
    public mutating func toggleLate(id: String) -> Bool {
        guard let i = todos.firstIndex(where: { $0.id == id }), !todos[i].done || todos[i].late else { return false }
        todos[i].done.toggle()
        todos[i].late = todos[i].done
        return true
    }

    /// Untertodos gibt es nur bei den drei Todos des Tages, je höchstens drei. Ein abgehaktes bekommt keine neuen mehr.
    public func canAddStep(to id: String) -> Bool {
        todos.contains { $0.id == id && !$0.extra && !$0.done && $0.steps.count < Self.limit }
    }

    @discardableResult
    public mutating func addStep(_ title: String, to id: String) -> Bool {
        guard canAddStep(to: id), let title = Self.clean(title), let i = todos.firstIndex(where: { $0.id == id }) else { return false }
        todos[i].steps.append(Step(title: title))
        return true
    }

    /// Hakt ein Untertodo ab oder nimmt den Haken zurück. Das Todo darüber bleibt, wie es ist.
    @discardableResult
    public mutating func toggleStep(id: String) -> Bool {
        guard let (i, j) = place(ofStep: id) else { return false }
        todos[i].steps[j].done.toggle()
        todos[i].steps[j].mark = 0
        return true
    }

    public func step(_ id: String) -> Step? { place(ofStep: id).map { todos[$0.0].steps[$0.1] } }

    private func place(ofStep id: String) -> (Int, Int)? {
        for (i, todo) in todos.enumerated() {
            if let j = todo.steps.firstIndex(where: { $0.id == id }) { return (i, j) }
        }
        return nil
    }

    /// Für die Anzeige, wenn Untertodos ausgeschaltet sind. Gespeichert bleiben sie.
    public var withoutSteps: DayPlan {
        var plan = self
        for i in plan.todos.indices { plan.todos[i].steps = [] }
        return plan
    }

    /// Ändert den Text eines Todos oder Untertodos. Ein leerer Text ändert nichts.
    @discardableResult
    public mutating func rename(id: String, to title: String) -> Bool {
        guard let title = Self.clean(title) else { return false }
        if let i = todos.firstIndex(where: { $0.id == id }) {
            todos[i].title = title
        } else if let (i, j) = place(ofStep: id) {
            todos[i].steps[j].title = title
        } else { return false }
        return true
    }

    /// Verschiebt ein Todo an den Platz eines anderen, die dazwischen rücken auf. Die drei des Tages und die Zusätze
    /// bleiben getrennt: Ein Zusatz wird durch Ziehen nicht zu einem der ursprünglichen drei. Untertodos bleiben bei ihrem Todo.
    @discardableResult
    public mutating func move(id: String, onto target: String) -> Bool {
        if let (i, from) = place(ofStep: id) {
            guard id != target, let (owner, to) = place(ofStep: target), owner == i else { return false }
            todos[i].steps.insert(todos[i].steps.remove(at: from), at: to)
            return true
        }
        guard id != target, let from = todos.firstIndex(where: { $0.id == id }), let to = todos.firstIndex(where: { $0.id == target }),
              todos[from].extra == todos[to].extra else { return false }
        todos.insert(todos.remove(at: from), at: to)
        return true
    }

    public mutating func remove(id: String) {
        if let (i, j) = place(ofStep: id) { todos[i].steps.remove(at: j) } else { todos.removeAll { $0.id == id } }
    }

    // MARK: Zurückholen

    /// Ein gelöschtes Todo braucht wieder einen Platz. Ist es am selben Tag schon erledigt gewesen, belegt es keinen offenen.
    func canRestore(_ todo: Todo, from day: String) -> Bool {
        !todos.contains { $0.id == todo.id } && (canAdd || (todo.done && day == self.day))
    }

    /// `day`: der Tag, an dem es gelöscht wurde. Von einem früheren Tag kommt es als offenes Todo von heute zurück.
    mutating func restore(_ todo: Todo, at index: Int, from day: String) {
        guard canRestore(todo, from: day) else { return }
        var todo = todo
        todo.extra = nextIsExtra
        if day != self.day {
            (todo.done, todo.late, todo.mark) = (false, false, 0)
            for i in todo.steps.indices { todo.steps[i].mark = 0 }
        }
        // Angeheftet bleibt höchstens eines.
        if pinned != nil {
            todo.mark = min(todo.mark, 1)
            for i in todo.steps.indices { todo.steps[i].mark = min(todo.steps[i].mark, 1) }
        }
        todos.insert(todo, at: min(max(index, 0), todos.count))
    }

    mutating func restore(_ step: Step, at index: Int, of id: String) -> Bool {
        guard let i = todos.firstIndex(where: { $0.id == id }), todos[i].steps.count < Self.limit else { return false }
        var step = step
        if pinned != nil { step.mark = min(step.mark, 1) }
        todos[i].steps.insert(step, at: min(max(index, 0), todos[i].steps.count))
        return true
    }

    /// Neuer Tag: Nur was offen und im Fokus ist, kommt mit, samt offenen Untertodos und derselben Kennung. Alles andere bleibt zurück,
    /// auch erledigte Untertodos: Ihr Platz ist am neuen Tag wieder frei.
    /// Mehr als drei sind es nie. Ein Zusatz rückt dabei zu den drei des Tages auf.
    @discardableResult
    public mutating func roll(to newDay: String) -> Bool {
        guard newDay != day else { return false }
        day = newDay
        var kept = (base + extras).filter(\.isFocused)
        // Das angeheftete ist in jedem Fall dabei.
        while kept.count > Self.limit, let i = kept.lastIndex(where: { !$0.isPinned }) { kept.remove(at: i) }
        for i in kept.indices {
            kept[i].extra = false
            kept[i].steps.removeAll(where: \.done)
        }
        todos = kept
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
