/// Was in der Liste untereinander steht.
public enum ListItem: Equatable, Sendable {
    case todo(Todo)
    /// Untertodo, eingerückt unter seinem Todo oder Projekt.
    case step(Step, of: String)
    /// Zeile zum Hinzufügen eines Untertodos zu dem Todo oder Projekt mit dieser Kennung.
    case addStep(String)
    /// Zeile zum Hinzufügen. Es gibt sie nur, wenn die Regel ein neues Todo erlaubt.
    case add
    /// Freier Platz, auf dem ein markiertes Projekt halb durchsichtig zu einem Todo einlädt.
    case suggestion(Project)
    /// Noch freier Platz unter den drei Todos des Tages.
    case free
    /// Überschrift über den Zusätzen.
    case heading(String)
    /// Kleiner Pfeil unter den Todos: Fährt die Maus dorthin, erscheint der untere Teil.
    case peek
    /// Überschrift zum Auf- und Zuklappen.
    case section(Section, count: Int, open: Bool)
    /// `top`: eines der ersten fünf.
    case project(Project, top: Bool)
    /// Trennung unter den ersten fünf Projekten.
    case line
    /// Knopf: alle Projekte auf einmal zeigen oder wieder nur den Ausschnitt.
    case all(count: Int, shown: Bool)
    /// Zeile zum Hinzufügen eines Projekts. Bei einer langen Liste mit der Zahl der Projekte über und unter dem Ausschnitt.
    case addProject(above: Int, below: Int)

    /// Überschrift eines Themas, darüber für einen Moment ein Hinweis. Ein Klick bearbeitet sie.
    case title(String, hint: String?)

    /// Trennlinie mit der Kalenderwoche.
    case week(String)
    case past(PastTodo)
    /// Wie viele Todos der Vortage über und unter dem Ausschnitt liegen.
    case more(above: Int, below: Int)

    /// Die aufklappbaren Teile. Offen ist immer höchstens einer, damit die Liste auf den Bildschirm passt.
    public enum Section: Sendable {
        case projects, past

        public var title: String { self == .projects ? L("Projects & Next", "Projekte & Next") : L("Previous days", "Vortage") }
    }

    /// So viele Zeilen der Vortage sind auf einmal zu sehen, Trennlinien mitgezählt.
    public static let visiblePast = 9

    private static func rows(_ past: [PastTodo], today: String) -> [ListItem] {
        var rows: [ListItem] = [], monday = "", day = ""
        for p in past {
            if p.day != day, Days.monday(of: p.day) != monday {
                monday = Days.monday(of: p.day)
                rows.append(.week(Days.weekTitle(p.day, today: today)))
            }
            day = p.day
            rows.append(.past(p))
        }
        return rows
    }

    public static func lastOffset(_ past: [PastTodo], today: String) -> Int { max(0, rows(past, today: today).count - visiblePast) }

    public static func items(for past: [PastTodo], today: String, open: Bool, offset: Int) -> [ListItem] {
        let heading = ListItem.section(.past, count: past.count { !$0.todo.done }, open: open)
        guard open else { return [heading] }
        guard !past.isEmpty else { return [heading, .heading(L("Nothing left open", "Nichts offen geblieben"))] }
        let rows = rows(past, today: today)
        guard rows.count > visiblePast else { return [heading] + rows }
        let first = min(max(offset, 0), rows.count - visiblePast), shown = rows.dropFirst(first).prefix(visiblePast)
        func todos(_ part: ArraySlice<ListItem>) -> Int { part.count { if case .past = $0 { true } else { false } } }
        return [heading] + shown + [.more(above: todos(rows[..<shown.startIndex]), below: todos(rows[shown.endIndex...]))]
    }

    /// So viele Projekte sind auf einmal zu sehen, der Rest lässt sich hineinrollen.
    public static let visibleProjects = 10
    public static let topProjects = 5

    /// `all`: So viele passen auf den Bildschirm, wenn alle gezeigt werden sollen. Ohne Angabe gilt der übliche Ausschnitt.
    public static func lastOffset(_ projects: Projects, all: Int? = nil) -> Int { max(0, projects.items.count - (all ?? visibleProjects)) }

    /// `steps`: Von diesen Projekten sind die Untertodos zu sehen. `addsTo`: Für dieses wird gerade eines eingegeben.
    public static func items(for projects: Projects, open: Bool, offset: Int, all fitting: Int? = nil, steps: Set<String> = [], addsTo: String? = nil) -> [ListItem] {
        let all = projects.items, heading = ListItem.section(.projects, count: all.count, open: open)
        guard open else { return [heading] }
        let first = min(max(offset, 0), lastOffset(projects, all: fitting)), shown = all.dropFirst(first).prefix(fitting ?? visibleProjects)
        var rows = shown.indices.map { ListItem.project(all[$0], top: $0 < topProjects) }
        // Die Trennung rollt mit und steht nur da, wenn darunter noch etwas kommt.
        if all.count > topProjects, first < topProjects { rows.insert(.line, at: topProjects - first) }
        rows.append(.addProject(above: first, below: all.count - first - shown.count))
        if all.count > visibleProjects { rows.append(.all(count: all.count, shown: fitting != nil)) }
        return [heading] + rows.flatMap { row -> [ListItem] in
            guard case .project(let project, _) = row, steps.contains(project.id) else { return [row] }
            let adds = projects.canAddStep(to: project.id) && (!project.steps.isEmpty || addsTo == project.id)
            return [row] + project.steps.map { .step($0, of: project.id) } + (adds ? [.addStep(project.id)] : [])
        }
    }

    /// Ein Thema: seine Überschrift, darunter die Projekte wie in "Projekte & Next". Mehr als zehn zeigt es nie auf einmal,
    /// damit das Widget klein bleibt. `short`: Nur die ersten fünf stehen da, der Rest kommt mit der Maus.
    public static func items(for topic: Topic, hint: String? = nil, short: Bool = false, offset: Int, all fitting: Int? = nil, steps: Set<String> = [], addsTo: String? = nil) -> [ListItem] {
        let title = ListItem.title(topic.title, hint: hint), cut = short && topic.projects.items.count > topProjects
        let rows = items(for: topic.projects, open: true, offset: cut ? 0 : offset, all: fitting ?? visibleProjects, steps: steps, addsTo: addsTo).dropFirst()
        guard !cut else { return [title] + rows.prefix { $0 != .line } + [.peek] }
        return [title] + rows.filter { if case .all = $0 { false } else { true } }
    }

    /// Mehr Zusätze zeigt die Liste nicht auf einmal, damit sie auch an langen Tagen kurz bleibt.
    public static let visibleExtras = 5

    /// Wie `items(for:suggestions:keepsAdd:)`, dazu die Untertodos der Todos in `open`. `addsTo`: Für dieses Todo wird gerade
    /// ein Untertodo eingegeben. Sonst steht die Zeile dafür nur da, wo es schon welche gibt.
    public static func items(for plan: DayPlan, suggestions: [Project] = [], keepsAdd: Bool = false, open: Set<String>, addsTo: String? = nil) -> [ListItem] {
        items(for: plan, suggestions: suggestions, keepsAdd: keepsAdd).flatMap { item -> [ListItem] in
            guard case .todo(let todo) = item, open.contains(todo.id) else { return [item] }
            let adds = plan.canAddStep(to: todo.id) && (!todo.steps.isEmpty || addsTo == todo.id)
            return [item] + todo.steps.map { .step($0, of: todo.id) } + (adds ? [.addStep(todo.id)] : [])
        }
    }

    /// `suggestions` stehen auf den freien Plätzen vor der Zeile zum Hinzufügen. `keepsAdd`: Diese Zeile bleibt in jedem Fall.
    public static func items(for plan: DayPlan, suggestions: [Project] = [], keepsAdd: Bool = false) -> [ListItem] {
        var items = plan.base.map(ListItem.todo)
        if !plan.nextIsExtra {
            items += suggestions.prefix(DayPlan.limit - items.count - (keepsAdd ? 1 : 0)).map(ListItem.suggestion)
            if items.count < DayPlan.limit { items.append(.add) }
            while items.count < DayPlan.limit { items.append(.free) }
        }
        // Es gibt immer nur eine Zeile zum Hinzufügen: oben, solange dort ein Platz frei ist, sonst bei den Zusätzen.
        let addsExtra = plan.nextIsExtra && plan.canAdd
        let extras = plan.extras
        guard !extras.isEmpty || addsExtra else { return items }
        // Offene Zusätze sind immer zu sehen. Ist die Liste zu lang, fallen die ältesten erledigten weg.
        var surplus = max(0, extras.count - visibleExtras)
        var hidden = 0
        let shown = extras.filter { todo in
            guard surplus > 0, todo.done else { return true }
            surplus -= 1
            hidden += 1
            return false
        }
        items.append(.heading(hidden > 0 ? L("Extra · \(hidden) more done", "Zusatz · \(hidden) \(hidden == 1 ? "weiterer" : "weitere") erledigt") : L("Extra", "Zusatz")))
        items += shown.map(ListItem.todo)
        if addsExtra { items.append(.add) }
        return items
    }
}

/// Die Plätze der Anzeige neben der Aussparung, von links nach rechts.
public enum Slot: Equatable, Sendable {
    case free, open, done
    /// Offen und im Fokus.
    case focus
    /// Geschaffte Zusätze, drei zu einer Fläche mit Haken verbunden, so breit wie drei Plätze.
    case trio

    /// Zuerst die drei Todos des Tages in ihrer Reihenfolge, wie in den oberen Zeilen der Liste. Dahinter die Zusätze.
    /// Je drei geschaffte Zusätze gehen in einer gemeinsamen Fläche auf, sonst würde die Anzeige über den Tag immer länger.
    /// Einzeln bleiben höchstens zwei geschaffte und drei offene.
    public static func slots(for plan: DayPlan) -> [Slot] {
        func slot(_ todo: Todo) -> Slot { todo.done ? .done : todo.mark > 0 ? .focus : .open }
        let slots = plan.base.prefix(DayPlan.limit).map(slot)
        return slots + Array(repeating: .free, count: DayPlan.limit - slots.count) + extras(for: plan)
    }

    private static func extras(for plan: DayPlan) -> [Slot] {
        let done = plan.extras.count(where: \.done)
        var joined = done - done % 3
        let single = plan.extras.filter { todo in
            guard todo.done, joined > 0 else { return true }
            joined -= 1
            return false
        }
        return (done >= 3 ? [.trio] : []) + single.map { $0.done ? .done : $0.mark > 0 ? .focus : .open }
    }

    /// Die drei Seiten im Dreieck eines offenen Todos mit Untertodos. Ohne Untertodos oder
    /// abgehakt ist es ein ganzes: dann leer. `focus`: Auch zeigen, welche im Fokus sind.
    public static func steps(of todo: Todo, focus: Bool = true) -> [Slot] {
        todo.done ? [] : sides(of: todo.steps, focus: focus)
    }

    /// Dasselbe Dreieck für Untertodos eines Projekts.
    public static func sides(of steps: [Step], focus: Bool = true) -> [Slot] {
        guard !steps.isEmpty else { return [] }
        let slots = steps.prefix(DayPlan.limit).map { $0.done ? Slot.done : focus && $0.mark > 0 ? .focus : .open }
        return slots + Array(repeating: .free, count: DayPlan.limit - slots.count)
    }

    /// So viele kleine Dreiecke ist der Platz breit.
    public var width: Int { self == .trio ? 3 : 1 }
    public static func extraWidth(for plan: DayPlan) -> Int { extras(for: plan).reduce(0) { $0 + $1.width } }
}
