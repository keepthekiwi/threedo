import AppKit
import ThreeDoCore

/// Was Insel und Widget mit dem Plan tun können. Die Regel selbst steckt in `DayPlan`.
@MainActor
protocol TodoActions: AnyObject {
    func toggle(id: String)
    /// Rechtsklick auf den Kreis eines Todos oder das Dreieck eines Untertodos: Fokus weiterschalten.
    func cycleMark(id: String)
    /// `project`: Kennung des markierten Projekts, für das es entsteht.
    func add(_ title: String, project: String?)
    /// Neues Untertodo zu dem Todo oder Projekt mit dieser Kennung.
    func addStep(_ title: String, to id: String)
    func toggleStep(id: String)
    /// Todo, Untertodo, Projekt oder Thema, ebenso beim Entfernen.
    func rename(id: String, to title: String)
    func remove(id: String)
    func move(id: String, onto target: String)
    /// Höchstens drei Themen-Widgets, und auch die lassen sich abschalten.
    var canAddTopic: Bool { get }
    /// Gelöschtes, das Neueste zuerst, und warum es gerade nicht zurückkann.
    var deleted: [(item: Deleted, obstacle: Deleted.Obstacle?)] { get }
    func restore(deleted id: String)
    func emptyTrash()
    /// `topic`: Kennung des Themas, sonst kommt es zu "Projekte & Next".
    func addProject(_ title: String, topic: String?)
    /// Ein neues Themen-Widget, in der Nähe dieser Stelle.
    func addTopic(near frame: NSRect)
    /// Rechtsklick auf ein Projekt: markieren oder das zurücknehmen.
    func markProject(id: String)
    /// Ein Todo eines vergangenen Tages nachtragen oder das zurücknehmen.
    func toggle(day: String, id: String)
    /// "Vortage" geht auf: Nachgetragenes fällt jetzt aus der Liste.
    func refreshPast()
    func openSettings(below frame: NSRect)
    func openHistory(near frame: NSRect)
    func openHistory(near frame: NSRect, period: Period)
    /// Klick auf "Fokus?".
    func answerFocus()
    /// Die leere Liste geht auf: eine andere Frage zeigen.
    func nextQuestion()
    func quit()
}

/// Ein Widget, das sich verschieben lässt.
@MainActor
protocol DraggableTile {
    /// Es wurde seit dem Drücken der Maustaste verschoben: Das Loslassen ist dann kein Klick.
    var wasDragged: Bool { get }
}

/// Die Liste der Todos samt Eingabefeld. Insel und Widget zeigen dieselbe Liste. Mit `topic` zeigt sie stattdessen ein Thema.
final class TodoListView: NSView, NSTextFieldDelegate {
    /// Die Liste, in der gerade oder zuletzt getippt wurde.
    private(set) static weak var typing: TodoListView?

    enum Target: Equatable {
        case new
        /// Ein neues Todo für das markierte Projekt mit dieser Kennung.
        case suggestion(String)
        case newProject
        /// Die Überschrift des Themas.
        case title
        /// Ein neues Untertodo zu dem Todo mit dieser Kennung.
        case newStep(String)
        /// Ein Todo, ein Untertodo oder ein Projekt.
        case existing(String)
    }

    var plan = DayPlan(day: "") {
        didSet {
            guard plan != oldValue else { return }
            // Ändert sich die Liste mitten im Ziehen, wird es abgebrochen.
            drag = nil
            dropLostEditing()
            sync()
        }
    }
    var projects = Projects() {
        didSet {
            guard projects != oldValue else { return }
            drag = nil
            let remarked = Set(projects.marked.map(\.id)) != Set(oldValue.marked.map(\.id))
            // Ein neues Projekt kommt ans Ende, dorthin rollt der Ausschnitt mit. Ein markiertes rückt nach oben.
            if projectsOpen { offset = projects.items.count > oldValue.items.count ? lastOffset : remarked ? 0 : min(offset, lastOffset) }
            dropLostEditing()
            if remarked { syncGliding() } else { sync() }
            if projectsOpen, projects.items.map(\.steps.count) != oldValue.items.map(\.steps.count) { heightChanged() }
        }
    }
    /// Das Thema, wenn die Liste zu einem Themen-Widget gehört. Dann gibt es darin weder Todos noch Vortage.
    var topic: Topic? {
        didSet {
            guard let topic, topic != oldValue else { return }
            projects = topic.projects
            openSection = .projects
            sync()
        }
    }
    /// Kurzer Hinweis neben der Überschrift des Themas.
    var topicHint: String? { didSet { if topicHint != oldValue { sync() } } }
    /// Klick auf das (x) in der Überschrift des Themas.
    var onRemoveTopic: (() -> Void)?

    /// Das Todo oder Projekt, das gerade bearbeitet wird, gibt es nicht mehr, oder der Platz für den Vorschlag ist weg.
    private func dropLostEditing() {
        switch editing {
        case .existing(let id)? where title(of: id) == nil: finishEditing(commit: false)
        case .suggestion? where !items.contains(where: isEdited), .newStep? where !items.contains(where: isEdited): finishEditing(commit: false)
        default: break
        }
    }

    /// Bringt die Zeilen auf den Stand, Projekte gleiten dabei von ihrem alten an ihren neuen Platz. `all`: alle Zeilen,
    /// und neue Untertodos blenden ein.
    private func syncGliding(all: Bool = false) {
        func key(_ item: ListItem?) -> String? {
            switch item {
            case .project(let project, _)?: project.id
            case let item? where all: entry(item)?.id ?? Self.fixedKey(item)
            default: nil
            }
        }
        var before: [String: NSRect] = [:]
        for v in views { if let key = key(v.item) { before[key] = v.frame } }
        let panel = topPanel.isHidden ? nil : topPanel.frame
        sync()
        func glide(_ v: NSView, from old: NSRect) {
            guard old != v.frame else { return }
            let place = v.frame
            v.frame = old
            v.glide(to: place, duration: 0.3)
        }
        var new: [NSView] = []
        for v in views {
            if let old = key(v.item).flatMap({ before[$0] }) { glide(v, from: old) } else if all, isStep(v.item) { new.append(v) }
        }
        if all, let panel, !topPanel.isHidden { glide(topPanel, from: panel) }
        if !new.isEmpty { fade(new, to: 1) }
    }

    /// Zeilen ohne eigene Kennung, die es höchstens einmal gibt.
    private static func fixedKey(_ item: ListItem) -> String? {
        switch item {
        case .add: "neu"
        case .suggestion(let project): "vorschlag \(project.id)"
        case .addStep(let id): "schritt \(id)"
        case .heading(let text): "titel \(text)"
        case .peek: "pfeil"
        case .section(let section, _, _): "teil \(section)"
        case .addProject: "projekt"
        case .title: "thema"
        case .all: "alle"
        case .past(let past): past.todo.id
        case .week(let text): "woche \(text)"
        case .todo, .step, .project, .free, .line, .more: nil
        }
    }

    // MARK: Untertodos

    /// Todos und Projekte, deren Untertodos gerade zu sehen sind. Das gilt nur für diese Liste und wird nicht gespeichert.
    var openSteps: Set<String> = [] {
        didSet { if openSteps != oldValue, !changesSteps { sync() } }
    }
    private var changesSteps = false
    /// Das Todo oder Projekt, auf dessen Bereich die Maus steht: seine Zeile oder die seiner Untertodos.
    private var hoveredTodo: String?

    private func isStep(_ item: ListItem?) -> Bool {
        switch item {
        case .step?, .addStep?: true
        default: false
        }
    }

    private func stepSide(_ item: ListItem) -> Int? {
        guard case .step(let step, let id) = item else { return nil }
        return steps(of: id).firstIndex { $0.id == step.id }
    }

    private func steps(of id: String) -> [Step] {
        plan.todos.first { $0.id == id }?.steps ?? projects.items.first { $0.id == id }?.steps ?? []
    }

    private func canAddStep(to id: String) -> Bool { plan.canAddStep(to: id) || projects.canAddStep(to: id) }

    private func owner(_ item: ListItem) -> String? {
        switch item {
        case .todo(let todo): todo.id
        case .project(let project, _): project.id
        case .step(_, let id), .addStep(let id): id
        default: nil
        }
    }

    /// Steht die Maus einen Moment auf einem Todo, erscheinen seine Untertodos.
    private func trackSteps() {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(closeSteps), object: nil)
        let items = items
        let now = pointer.flatMap { p in rects().firstIndex { $0.minY <= p.y && p.y < $0.maxY } }.flatMap { owner(items[$0]) }
        guard now != hoveredTodo else { return }
        hoveredTodo = now
        cancelStepsOpening()
        if now != nil { perform(#selector(openHoveredSteps), with: nil, afterDelay: 0.2) }
    }

    private func cancelStepsOpening() {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(openHoveredSteps), object: nil)
    }

    /// Alles darunter geht zu. Was darüber offen ist, bleibt, bis die Maus die Liste verlässt: Sonst rückte das Todo
    /// unter der Maus weg, und der nächste Klick träfe ein anderes.
    @objc private func openHoveredSteps() {
        // Erst kommt die Seite an, dann rücken die Zeilen.
        if Celebration.isStepRunning(in: self) { return perform(#selector(openHoveredSteps), with: nil, afterDelay: 0.2) }
        guard let id = hoveredTodo, editing == nil, drag == nil, pressed == nil else { return }
        let above = (plan.base.map(\.id) + projects.items.map(\.id)).prefix { $0 != id }, opens = !steps(of: id).isEmpty
        // Es sind nie mehr als drei offen, sonst würde die Liste mit vielen Projekten zu hoch für den Bildschirm.
        let open = above.filter(openSteps.contains), kept = open.suffix(opens ? (showsAll ? 0 : 2) : 3)
        // Rückt deshalb doch etwas unter der Maus weg, gilt für einen Moment kein Klick.
        if kept.count < open.count { ignoresClicksUntil = Date().addingTimeInterval(0.5) }
        show(steps: Set(kept).union(opens ? [id] : []))
    }

    private func celebrate(step id: String, before: [ListItem]) {
        func row(_ item: ListItem) -> Bool { if case .step(let s, _) = item { s.id == id } else { false } }
        guard let old = before.first(where: row), let line = views.first(where: { $0.item.map(row) == true }), let side = line.stepSide,
              let id = owner(old), case let steps = steps(of: id), steps.indices.contains(side), steps[side].done else { return }
        func main(_ item: ListItem) -> Bool { !isStep(item) && owner(item) == id }
        guard let oldMain = before.first(where: main), let parent = views.first(where: { $0.item.map(main) == true }) else { return }
        Celebration.playStep(side: side, of: steps, line: line, parent: parent, before: (old, oldMain), view: self)
        stepRows = [line.frame, parent.frame]
        stepViews = [line, parent]
    }

    /// Die beiden Zeilen, zwischen denen gerade eine Seite fliegt, und wo sie stehen. Rückt eine weg, endet die Bewegung sofort.
    private var stepRows: [NSRect] = []
    private var stepViews: [ItemView] = []

    private func checkStepRows() {
        guard !stepViews.isEmpty else { return }
        if Celebration.isStepRunning(in: self) {
            guard stepViews.map(\.frame) != stepRows || !stepViews.allSatisfy({ $0.superview === self }) else { return }
            Celebration.stop(in: self)
        }
        stepViews = []
    }

    private func show(steps: Set<String>) {
        guard steps != openSteps else { return }
        changesSteps = true
        openSteps = steps
        changesSteps = false
        hovered = nil
        syncGliding(all: true)
        hovered = pointer.flatMap(index).flatMap { isEdited(items[$0]) ? nil : $0 }
        heightChanged(shrink: true)
    }

    /// Die Maus hat die Liste verlassen, oder die Eingabe ist zu Ende.
    func leaveSteps() {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(closeSteps), object: nil)
        if !openSteps.isEmpty { perform(#selector(closeSteps), with: nil, afterDelay: 0.4) }
    }

    @objc private func closeSteps() {
        if Celebration.isStepRunning(in: self) { return perform(#selector(closeSteps), with: nil, afterDelay: 0.2) }
        guard editing == nil, drag == nil else { return }
        // In der Liste oder darunter, etwa bei den Knöpfen, bleibt alles stehen. Sonst rückte es unter der Maus weg.
        if let window, NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0) == window.windowNumber,
           convert(window.mouseLocationOutsideOfEventStream, from: nil).y >= 0 { return }
        pointer = nil
        hoveredTodo = nil
        show(steps: [])
    }

    /// Offen gebliebene Todos vergangener Tage.
    var past: [PastTodo] = [] {
        didSet {
            guard past != oldValue else { return }
            if openSection == .past { offset = min(offset, lastOffset) }
            sync()
            if openSection == .past, past.count != oldValue.count { heightChanged() }
        }
    }
    /// Der aufgeklappte Teil. Das gilt nur für diese Liste und wird nicht gespeichert.
    var openSection: ListItem.Section? {
        didSet {
            guard openSection != oldValue else { return }
            minHeight = keptHeight
            keptHeight = 0
            offset = 0
            scrolled = 0
            showsAll = false
            sync()
            heightChanged(shrink: true)
        }
    }
    var projectsOpen: Bool { openSection == .projects }
    /// So hoch bleibt die Liste mindestens, bis der offene Teil wechselt.
    private var minHeight: CGFloat = 0
    private var keptHeight: CGFloat = 0

    /// Wo die Maus steht, und die Überschrift darunter.
    private var pointer: NSPoint?
    private var hoveredSection: ListItem.Section?
    /// Bis dahin gelten Klicks nicht: Wer beim Drüberfahren auch klickt, will nicht gleich wieder zuklappen.
    private var ignoresClicksUntil = Date.distantPast

    /// Steht die Maus einen Moment auf einer zugeklappten Überschrift, geht sie auf. Nach einem Klick zum Zuklappen
    /// bleibt sie zu, bis die Maus einmal weg war. Erscheint sie erst unter der ruhenden Maus, zählt das noch nicht:
    /// Sonst ginge sie auf, sobald die Maus zum Pfeil kommt, und die Knöpfe rückten weg.
    private func trackSection() {
        var now: ListItem.Section?
        if let i = pointer.flatMap(index), case .section(let section, _, _) = items[i] { now = section }
        guard now != hoveredSection else { return }
        hoveredSection = now
        cancelHoverOpen()
        if now != nil { perform(#selector(openHovered), with: nil, afterDelay: 0.25) }
    }

    private func cancelHoverOpen() {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(openHovered), object: nil)
    }

    @objc private func openHovered() {
        guard let section = hoveredSection, section != openSection, showsLower, editing == nil, drag == nil, pressed == nil else { return }
        // Gehen darüber die Projekte zu, stünde die Maus sonst unter der kürzeren Liste, und alles klappte zu.
        if openSection == .projects { keptHeight = preferredHeight }
        ignoresClicksUntil = Date().addingTimeInterval(0.5)
        open(section)
        hovered = pointer.flatMap(index)
    }

    private func open(_ section: ListItem.Section) {
        if section == .past { actions?.refreshPast() }
        openSection = section
    }

    /// Der untere Teil ("Projekte & Next", "Vortage") erscheint erst, wenn die Maus dorthin kommt.
    var hidesLower = false { didSet { if hidesLower != oldValue { sync() } } }
    private var lowerShown = false
    /// Was als Nächstes gelten soll. Bis dahin vergeht ein Moment, damit beim Vorbeifahren nichts zuckt.
    private var lowerWanted = false
    var showsLower: Bool { !hidesLower || lowerShown || (openSection != nil && topic == nil) }
    /// Ein Thema klappt auf, egal wo die Maus darauf steht.
    private var lowerTop: CGFloat { topic != nil ? -.infinity : rects()[todoItems.count].minY }
    /// So viele Zeilen bleiben beim Auf- und Zuklappen stehen.
    private var keptRows: Int { topic == nil ? todoItems.count : items.firstIndex { $0 == .line || $0 == .peek } ?? items.count }

    /// Die Maus kommt auf das Themen-Widget oder verlässt es, auch über den Rand neben der Liste.
    func pointer(inside: Bool) { wantLower(inside) }
    /// Nur für Prüfungen: verlangsamt das Überblenden.
    var slowdown = 1.0

    private func wantLower(_ on: Bool) {
        guard hidesLower, on != lowerWanted else { return }
        lowerWanted = on
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(applyLower), object: nil)
        perform(#selector(applyLower), with: nil, afterDelay: on ? 0.12 : 0.5)
    }

    @objc private func applyLower() {
        // Eine Eingabe oder das Ziehen hält ein Thema offen. Danach fragt es noch einmal nach.
        if !lowerWanted, topic != nil, editing != nil || drag != nil { return lowerWanted = true }
        // Ändert das Fenster unter der ruhenden Maus seine Größe, meldet macOS manchmal ein Verlassen, das keines ist.
        if !lowerWanted, (topic == nil ? self : superview)?.mouseIsOver == true, let window, convert(window.mouseLocationOutsideOfEventStream, from: nil).y >= lowerTop {
            lowerWanted = true
            return
        }
        setLower(lowerWanted)
    }

    func setLower(_ on: Bool) {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(applyLower), object: nil)
        lowerWanted = on
        guard on != lowerShown else { return }
        // Während des Ziehens bleibt die Liste, wie sie ist.
        guard drag == nil else { return lowerWanted = lowerShown }
        let before = showsLower
        lowerShown = on
        guard showsLower != before else { return }
        if topic != nil {
            (offset, scrolled) = (0, 0)
            guard projects.items.count > ListItem.topProjects else { return }
            onExpand?(on)
        }
        // Die alten Zeilen blenden aus, während die neuen schon dastehen und einblenden.
        let kept = keptRows, old = Array(views.dropFirst(kept))
        views.removeLast(old.count)
        hovered = nil
        sync()
        fade(old, to: 0) { old.forEach { $0.removeFromSuperview() } }
        fade(Array(views.dropFirst(kept)), to: 1)
        // Darüber rückt nichts, die Zeile unter der Maus bleibt also hervorgehoben.
        if topic != nil { hovered = pointer.flatMap(index).flatMap { isEdited(items[$0]) ? nil : $0 } }
        heightChanged(shrink: true)
    }
    /// Ein Thema mit mehr als fünf Projekten klappt auf oder zu.
    var onExpand: ((Bool) -> Void)?

    private func fade(_ views: [NSView], to alpha: CGFloat, then done: @escaping @MainActor () -> Void = {}) {
        for v in views { v.alphaValue = 1 - alpha }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.22 * slowdown
            for v in views { v.animator().alphaValue = alpha }
        }, completionHandler: { MainActor.assumeIsolated(done) })
    }
    /// Alle Projekte stehen auf einmal da statt nur zehn.
    private var showsAll = false
    /// Wie viele Projekte dafür auf den Bildschirm passen. Fenster und Liste wachsen nach unten.
    private var fitting: Int? {
        if topic != nil {
            // Ein Thema zeigt höchstens zehn und weniger, wenn es weit unten auf dem Bildschirm steht. Der Rest rollt.
            guard let window, let screen = window.screen else { return ListItem.visibleProjects }
            return min(ListItem.visibleProjects, max(ListItem.topProjects, Int((window.frame.maxY - screen.visibleFrame.minY - 93) / 30)))
        }
        guard showsAll else { return nil }
        guard let window, let screen = window.screen ?? NSScreen.main else { return ListItem.visibleProjects }
        // Kopf, Fußzeile, beide Überschriften, Trennung, Eingabe und Knopf.
        let rest = todoItems.reduce(questionHeight + 250) { $0 + height(of: $1) + Self.gap }
        return max(ListItem.visibleProjects, Int((window.frame.maxY - screen.visibleFrame.minY - rest) / 30))
    }
    /// Erste sichtbare Zeile im aufgeklappten Teil.
    private var offset = 0
    private var lastOffset: Int {
        switch openSection {
        case .projects: ListItem.lastOffset(projects, all: fitting)
        case .past: ListItem.lastOffset(past, today: plan.day)
        case nil: 0
        }
    }
    private var scrolled: CGFloat = 0
    /// Steht über der leeren Liste und bleibt, bis die erste Eingabe zu Ende ist, damit beim Tippen nichts springt.
    var question: String? {
        didSet {
            guard question != oldValue else { return }
            questionView.text = question ?? ""
            sync()
            heightChanged()
        }
    }
    /// Die Höhe hat sich geändert, ohne dass sich der Plan geändert hat. `true`: Die Insel darf gleich kleiner werden.
    var onHeight: ((Bool) -> Void)?
    private func heightChanged(shrink: Bool = false) { onHeight?(shrink || (openSection == nil && editing == nil)) }
    private var keepsQuestion = false
    private let questionView = QuestionView(frame: .zero)
    private let topPanel = TopPanelView(frame: .zero)
    var showsQuestion: Bool { question != nil && (plan.todos.isEmpty || keepsQuestion) }
    private var questionHeight: CGFloat { showsQuestion ? questionView.height + 10 : 0 }

    let rowHeight: CGFloat
    /// So viel Platz bleibt zugeklappt rechts in der letzten Zeile ("Vortage") frei. Dort stehen in der Insel die Knöpfe.
    var cornerRoom: CGFloat = 0 { didSet { if cornerRoom != oldValue { sync() } } }
    weak var actions: TodoActions?
    /// Beginn und Ende der Eingabe. Die Insel bleibt so lange offen.
    var onEditing: ((Bool) -> Void)?
    /// Der Text im Eingabefeld hat sich geändert.
    var onTyping: (() -> Void)?
    /// Klick außerhalb des Fensters während der Eingabe. Der Text ist da schon übernommen.
    var onClickOutside: (() -> Void)?

    /// Eine Zeile wurde losgelassen.
    var onDragEnd: (() -> Void)?
    /// Eine Zeile wird gerade an eine andere Stelle gezogen.
    private struct Drag {
        let id: String
        /// Zeilen, deren Plätze sie einnehmen darf: die drei des Tages, die Zusätze, die Projekte oder die Untertodos desselben
        /// Todos. Die Trennung gehört nicht dazu.
        let group: [Int]
        /// Bisheriger und neuer Platz in `group`.
        let start: Int
        var target: Int
    }
    private var drag: Drag?
    private var pressedTodo: String?
    var isDragging: Bool { drag != nil }

    private(set) var editing: Target?
    private(set) var field: NSTextField?
    /// Text zu Beginn der Eingabe.
    private var startText = ""
    /// Beobachter für Klicks außerhalb, nur während der Eingabe angemeldet. Für Mausklicks braucht das keine Freigabe.
    private var clickMonitors: [Any] = []
    private var views: [ItemView] = []
    private var hovered: Int? {
        didSet { if hovered != oldValue { for (i, v) in views.enumerated() { v.hovered = hovered == i }; syncClose() } }
    }
    /// Die Maus steht in der überfahrenen Zeile auf dem Dreieck für das erste Untertodo.
    private var stepHot = false {
        didSet { if stepHot != oldValue { syncClose() } }
    }
    /// Die Maus steht in der überfahrenen Zeile auf dem (x).
    private var closeHot = false {
        didSet { if closeHot != oldValue { syncClose() } }
    }
    private var pressed: ListItem?
    private var pressPoint = NSPoint.zero
    /// Dieselbe Stelle in der Liste. Anders als im Fenster gilt sie auch noch, wenn das Fenster dabei höher wird.
    private var pressStart = NSPoint.zero
    /// Gedrückt wurde auf der Liste selbst. Das Textfeld reicht sein Loslassen und Ziehen hierher weiter, das ist kein Klick auf die Liste.
    private var pressedHere = false
    private var tracking: NSTrackingArea?
    private var toolTipState: [String] = []

    private static let gap: CGFloat = 2
    private static let headingHeight: CGFloat = 24

    init(rowHeight: CGFloat) {
        self.rowHeight = rowHeight
        super.init(frame: .zero)
        topPanel.isHidden = true
        addSubview(topPanel)
        addSubview(questionView)
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: Aufbau

    var items: [ListItem] {
        if let topic { return ListItem.items(for: topic, hint: topicHint, short: !showsLower, offset: offset, all: fitting, steps: openSteps, addsTo: stepsTarget) }
        guard showsLower else { return todoItems + [.peek] }
        return todoItems + ListItem.items(for: projects, open: projectsOpen, offset: offset, all: fitting, steps: openSteps, addsTo: stepsTarget)
            + ListItem.items(for: past, today: plan.day, open: openSection == .past, offset: offset)
    }
    /// Der obere Teil ohne die aufklappbaren.
    var todoItems: [ListItem] { topic != nil ? [] : ListItem.items(for: plan, suggestions: projects.suggestions(for: plan), keepsAdd: editing == .new, open: openSteps, addsTo: stepsTarget) }
    private var stepsTarget: String? { if case .newStep(let id)? = editing { id } else { nil } }

    private func title(of id: String) -> String? {
        plan.todos.first { $0.id == id }?.title ?? plan.step(id)?.title ?? projects.items.first { $0.id == id }?.title ?? projects.step(id)?.title
    }

    /// Zeilen, die sich untereinander umsortieren lassen. Untertodos bleiben bei ihrem Todo oder Projekt.
    private enum Group: Equatable {
        case base, extras, projects, marked
        case steps(of: String)
    }
    /// Kennung und Text einer Zeile, die sich bearbeiten, ziehen und löschen lässt.
    private func entry(_ item: ListItem) -> (id: String, title: String, group: Group)? {
        switch item {
        case .todo(let todo): (todo.id, todo.title, todo.extra ? .extras : .base)
        case .project(let project, _): (project.id, project.title, project.marked ? .marked : .projects)
        case .step(let step, let id): (step.id, step.title, .steps(of: id))
        default: nil
        }
    }

    /// Was rechts neben dem Text noch steht: der Tag oder das Alter.
    private func extraWidth(_ item: ListItem) -> CGFloat {
        switch item {
        case .past: ItemView.dayWidth
        case .project(let project, _): Draw.width(project.age(today: plan.day), font: Theme.font(11)) + 10 + (project.steps.isEmpty ? 0 : ItemView.stepsWidth)
        default: 0
        }
    }

    private func text(of item: ListItem) -> String? {
        if case .past(let past) = item { return past.todo.title }
        if case .suggestion(let project) = item { return project.title }
        if case .title(let text, _) = item { return text }
        return entry(item)?.title
    }

    private func height(of item: ListItem) -> CGFloat {
        switch item {
        case .heading: Self.headingHeight
        case .section: Self.headingHeight + 6
        case .title: 30
        case .project, .addProject, .past, .week: 28
        case .all: 24
        case .more: 18
        case .line: 9
        case .peek: 16
        case .step, .addStep: 26
        case .todo, .add, .suggestion, .free: rowHeight
        }
    }

    var preferredHeight: CGFloat {
        max(minHeight, items.reduce(questionHeight - Self.gap) { $0 + height(of: $1) + Self.gap })
    }

    func rects() -> [NSRect] {
        var y = questionHeight
        var rects = items.map { item in
            let h = height(of: item)
            defer { y += h + Self.gap }
            let inset = isStep(item) ? ItemView.stepInset : 0
            return NSRect(x: inset, y: y, width: bounds.width - inset, height: h)
        }
        if openSection == nil, showsLower, let last = rects.indices.last { rects[last].size.width -= cornerRoom }
        return rects
    }

    /// Nicht `resizeSubviews`: Das ruft macOS nicht auf, solange die Liste noch keine einzige Zeile hat.
    override func setFrameSize(_ newSize: NSSize) {
        let changed = newSize != frame.size
        super.setFrameSize(newSize)
        if changed { sync() }
    }

    /// Nur für Prüfungen: die Zeilen, die wirklich zu sehen sind.
    var shownForTesting: [ListItem] { views.filter { !$0.isHidden && $0.frame.height > 1 }.compactMap(\.item) }

    /// Nur für Prüfungen: Die Fläche liegt hinter allen Zeilen und umfasst genau die sichtbaren der ersten fünf Projekte.
    var topPanelFitsForTesting: Bool {
        let top = views.filter { if case .project(_, top: true)? = $0.item { true } else { false } }
        guard items.contains(.line) || (topic != nil && items.contains(.peek)) else { return topPanel.isHidden }
        guard let place = subviews.firstIndex(of: topPanel), let first = top.first else { return false }
        return !topPanel.isHidden && topPanel.frame == top.reduce(first.frame) { $0.union($1.frame) }
            && views.allSatisfy { v in subviews.firstIndex(of: v).map { $0 > place } == true }
    }

    /// Bringt die Zeilen auf den aktuellen Stand. Gezeichnet wird nur, was sich geändert hat.
    private func sync() {
        guard bounds.width > 1 else { return }
        let items = items, rects = rects()
        questionView.isHidden = !showsQuestion
        questionView.frame = NSRect(x: 8, y: 2, width: bounds.width - 16, height: questionView.height)
        while views.count < items.count {
            let v = ItemView(frame: .zero)
            // Über der Fläche, unter dem Eingabefeld.
            addSubview(v, positioned: .above, relativeTo: topPanel)
            views.append(v)
        }
        while views.count > items.count { views.removeLast().removeFromSuperview() }
        syncTopPanel(items, rects)
        // Nach dem Löschen kann unter der Maus eine Zeile liegen, die sich nicht anklicken lässt.
        if let h = hovered, !isClickable(h, in: items) { hovered = nil }
        for (i, v) in views.enumerated() {
            v.frame = rects[i]
            v.today = plan.day
            v.stepSide = stepSide(items[i])
            v.onPanel = !topPanel.isHidden && topPanel.frame.contains(rects[i])
            v.item = items[i]
            v.lifted = false
            v.editing = isEdited(items[i])
            if v.editing { field?.frame = fieldFrame(rects[i], items[i]) }
        }
        syncToolTips(items, rects)
        checkStepRows()
    }

    /// Legt die Fläche hinter die sichtbaren der ersten fünf Projekte. Kommt darunter nichts mehr, braucht es keine Trennung.
    private func syncTopPanel(_ items: [ListItem], _ rects: [NSRect]) {
        var inTop = false
        // Offene Untertodos gehören zur Fläche ihres Projekts.
        let top = zip(items, rects).filter { item, _ in
            if case .project(_, let isTop) = item { inTop = isTop } else if !isStep(item) { inTop = false }
            return inTop
        }.map { NSRect(x: 0, y: $0.1.minY, width: $0.1.maxX, height: $0.1.height) }
        topPanel.isHidden = top.isEmpty || !(items.contains(.line) || (topic != nil && items.contains(.peek)))
        if !topPanel.isHidden, let first = top.first { topPanel.frame = top.reduce(first) { $0.union($1) } }
    }

    /// Gekürzte Texte zeigt macOS beim Verweilen ganz. Besitzer ist die Ansicht selbst, denn macOS hält ihn nicht fest.
    private func syncToolTips(_ items: [ListItem], _ rects: [NSRect]) {
        var state: [String] = [], areas: [NSRect] = []
        for (item, rect) in zip(items, rects) {
            let title = text(of: item).flatMap { Draw.width($0, font: ItemView.font(item)) > rect.width - ItemView.titleX(item) - 12 - extraWidth(item) ? $0 : nil }
            guard title != nil || ItemView.offersStep(item) else { continue }
            state.append("\(rect)\(title ?? "")")
            areas.append(rect)
        }
        guard state != toolTipState else { return }
        toolTipState = state
        removeAllToolTips()
        for area in areas { addToolTip(area, owner: self, userData: nil) }
    }

    private func isEdited(_ item: ListItem) -> Bool {
        switch (editing, item) {
        case (.new?, .add): true
        case (.suggestion(let id)?, .suggestion(let project)): project.id == id
        case (.newProject?, .addProject), (.title?, .title): true
        case (.newStep(let id)?, .addStep(let owner)): id == owner
        case (.existing(let id)?, _): entry(item)?.id == id
        default: false
        }
    }

    private func index(at p: NSPoint) -> Int? {
        let items = items
        return rects().firstIndex { $0.contains(p) }.flatMap { isClickable($0, in: items) ? $0 : nil }
    }

    private func isClickable(_ i: Int, in items: [ListItem]) -> Bool {
        guard items.indices.contains(i) else { return false }
        return switch items[i] {
        case .todo, .add, .suggestion, .section, .project, .addProject, .past, .all, .peek, .step, .addStep, .title: true
        case .free, .heading, .week, .more, .line: false
        }
    }

    private func isOnClose(_ p: NSPoint) -> Bool { p.x >= bounds.width - ItemView.closeWidth }

    private func isOnStep(_ p: NSPoint) -> Bool { !isOnClose(p) && p.x >= bounds.width - ItemView.closeWidth - ItemView.stepWidth }

    private func syncClose() {
        for (i, v) in views.enumerated() {
            v.closeHot = closeHot && hovered == i
            v.stepHot = stepHot && hovered == i
        }
    }

    // MARK: Eingabe

    private func fieldFrame(_ row: NSRect, _ item: ListItem) -> NSRect {
        let h = Draw.lineHeight(ItemView.font(item)) + 2, titleX = ItemView.titleX(item)
        // Das Feld rückt seinen Text selbst um zwei Punkte ein.
        return NSRect(x: row.minX + titleX - 2, y: row.midY - h / 2, width: row.width - titleX - 8, height: h)
    }

    /// Es steht angefangener Text im Feld, den ein Schließen mitten im Satz abschneiden würde.
    var hasUnfinishedText: Bool {
        guard let field else { return false }
        let text = field.currentEditor()?.string ?? field.stringValue
        return text != startText && DayPlan.clean(text) != nil
    }

    func controlTextDidChange(_ obj: Notification) { onTyping?() }

    private func watchClicks(_ on: Bool) {
        clickMonitors.forEach(NSEvent.removeMonitor)
        clickMonitors = []
        guard on else { return }
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        // Klicks in anderen Apps ...
        if let m = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: { [weak self] _ in self?.clickedOutside() }) { clickMonitors.append(m) }
        // ... und in den übrigen Fenstern von ThreeDo.
        if let m = NSEvent.addLocalMonitorForEvents(matching: clicks, handler: { [weak self] event in
            if let self, let other = event.window, other !== self.window { self.clickedOutside() }
            return event
        }) { clickMonitors.append(m) }
    }

    func clickedOutside() {
        finishEditing(commit: true)
        onClickOutside?()
    }

    func beginEditing(_ target: Target) {
        // Geht es gleich mit der nächsten Eingabe weiter, bleibt die Tastatur hier. Sonst verschwände das Fenster kurz.
        finishEditing(commit: true, keepKeyboard: true)
        defer { releaseKeyboard() }
        guard let window = window as? ToolPanel else { return }
        if topic != nil { setLower(true) }
        var text = "", hint = L("What needs doing?", "Was steht an?")
        switch target {
        case .new:
            guard plan.canAdd else { return }
        case .suggestion(let id):
            guard plan.canAdd, let title = title(of: id) else { return }
            hint = L("To-do for “\(title)”", "Todo für „\(title)“")
        case .existing(let id):
            guard let title = title(of: id) else { return }
            text = title
        case .newStep(let id):
            guard canAddStep(to: id), Prefs.shared.showSteps else { return }
            hint = L("Which small step?", "Welcher kleine Schritt?")
        case .newProject:
            offset = lastOffset
            hint = L("What comes next?", "Was kommt als Nächstes?")
        case .title:
            guard let topic else { return }
            text = topic.title
            hint = L("What is the topic?", "Wie heißt das Thema?")
        }
        let isSmall = if case .existing(let id) = target { plan.step(id) != nil || projects.step(id) != nil } else if case .newStep = target { true } else { false }
        let field = NSTextField(string: text)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = target == .title ? Theme.font(14, .semibold) : isSmall ? Theme.font(12) : Theme.font(13, .medium)
        field.textColor = Theme.textPrimary
        field.placeholderString = hint
        (field.cell as? NSTextFieldCell)?.lineBreakMode = .byTruncatingTail
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.delegate = self
        self.field = field
        Self.typing = self
        startText = text
        editing = target
        if showsQuestion { keepsQuestion = true }
        hovered = nil
        addSubview(field)
        if case .newStep(let id) = target {
            changesSteps = true
            openSteps.insert(id)
            changesSteps = false
            syncGliding(all: true)
            heightChanged()
        } else { sync() }
        onEditing?(true)
        window.acceptsTyping = true
        window.makeKey()
        window.makeFirstResponder(field)
        // Cursor ans Ende. Sonst wäre alles markiert, und der erste Buchstabe würde den Text ersetzen.
        field.currentEditor()?.selectedRange = NSRange(location: (text as NSString).length, length: 0)
        watchClicks(true)
    }

    /// Beendet die Eingabe. Geht der Fokus verloren, wird der Text übernommen, damit nichts verschwindet.
    func finishEditing(commit: Bool, keepKeyboard: Bool = false, continues: Bool = false) {
        guard let target = editing, let field else { return }
        let text = field.stringValue
        watchClicks(false)
        // Erst abmelden: Das Entfernen des Feldes meldet selbst noch einmal ein Ende der Eingabe.
        editing = nil
        self.field = nil
        field.delegate = nil
        field.removeFromSuperview()
        (window as? ToolPanel)?.acceptsTyping = false
        if commit, DayPlan.clean(text) != nil {
            switch target {
            case .new: actions?.add(text, project: nil)
            case .suggestion(let id): actions?.add(text, project: id)
            case .newProject: actions?.addProject(text, topic: topic?.id)
            case .title: if let topic { actions?.rename(id: topic.id, to: text) }
            case .newStep(let id): actions?.addStep(text, to: id)
            case .existing(let id): actions?.rename(id: id, to: text)
            }
        }
        if !continues { dropQuestion() }
        // Ohne Eingabe verschwindet die Zeile für das erste Untertodo wieder.
        if case .newStep = target, !continues {
            syncGliding(all: true)
            heightChanged(shrink: true)
        } else { sync() }
        if !continues { leaveSteps() }
        onEditing?(false)
        if !keepKeyboard { releaseKeyboard() }
    }

    /// Die Tastatur gehört wieder der App, in der du gerade arbeitest. macOS gibt sie nur zurück, wenn das Fenster
    /// kurz abgemeldet wird; zu sehen ist davon nichts.
    private func releaseKeyboard() {
        if editing == nil, let window, window.isKeyWindow {
            window.orderOut(nil)
            window.orderFrontRegardless()
        }
    }

    /// Return: übernehmen. Sind die drei des Tages noch nicht voll, geht es gleich mit dem nächsten weiter.
    func submit() {
        let wasSuggestion = if case .suggestion? = editing { true } else { false }
        let wasNew = editing == .new || wasSuggestion, wasProject = editing == .newProject, wasTitle = editing == .title, owner = stepsTarget
        let empty = DayPlan.clean(field?.stringValue ?? "") == nil
        finishEditing(commit: true, keepKeyboard: true, continues: (wasNew || owner != nil) && !empty)
        if wasNew, !empty, plan.canAdd, !plan.nextIsExtra { beginEditing(nextTarget(afterSuggestion: wasSuggestion)) } else { dropQuestion() }
        // Ein neues Thema geht nach der Überschrift gleich mit dem ersten Projekt weiter.
        if wasProject || (wasTitle && projects.items.isEmpty), !empty { beginEditing(.newProject) }
        // Auch bei Untertodos geht es weiter, bis es drei sind.
        if let owner, !empty { if canAddStep(to: owner) { beginEditing(.newStep(owner)) } else { leaveSteps() } }
        releaseKeyboard()
    }

    /// Nach einem Vorschlag kommt der nächste Vorschlag, nach einem freien Todo die freie Zeile, solange es sie gibt.
    private func nextTarget(afterSuggestion: Bool) -> Target {
        let items = todoItems
        guard afterSuggestion || !items.contains(.add) else { return .new }
        for case .suggestion(let project) in items { return .suggestion(project.id) }
        return .new
    }

    private func dropQuestion() {
        guard keepsQuestion else { return }
        keepsQuestion = false
        sync()
        heightChanged()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)):
            submit()
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            finishEditing(commit: false)
            return true
        default:
            return false
        }
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        finishEditing(commit: true)
    }

    // MARK: Maus

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        hovered = index(at: p).flatMap { isEdited(items[$0]) ? nil : $0 }
        closeHot = isOnClose(p)
        stepHot = isOnStep(p)
        pointer = p
        trackSection()
        trackSteps()
        wantLower(p.y >= lowerTop)
    }

    override func mouseExited(with event: NSEvent) {
        hovered = nil
        // Auch hier zählt ein Verlassen nicht, das keines ist: Gerade Zugeklapptes ginge sonst gleich wieder auf.
        if !mouseIsOver {
            pointer = nil
            trackSection()
            trackSteps()
            leaveSteps()
        }
        wantLower(false)
    }

    // Auf einem Todo beginnt das Umsortieren. Sonst gehen die Ereignisse zusätzlich an die umgebende Ansicht,
    // damit sich das Widget auch dort verschieben lässt.
    override func mouseDown(with event: NSEvent) {
        cancelHoverOpen()
        cancelStepsOpening()
        if isOnText(event) { return select(at: event) }
        pressedHere = true
        pressPoint = event.locationInWindow
        pressStart = convert(pressPoint, from: nil)
        pressed = Date() < ignoresClicksUntil ? nil : index(at: convert(pressPoint, from: nil)).map { items[$0] }
        drag = nil
        pressedTodo = pressed.flatMap { entry($0)?.id }
        superview?.mouseDown(with: event)
    }

    /// Das Textfeld ist flacher als seine Zeile. Auch knapp über und unter dem Text gilt ein Klick dem Text.
    private func isOnText(_ event: NSEvent) -> Bool {
        let p = convert(event.locationInWindow, from: nil)
        guard let i = index(at: p) else { return false }
        return isEdited(items[i]) && !isOnMark(p, i)
    }

    /// Links vom Text, beim Kreis oder Dreieck.
    private func isOnMark(_ p: NSPoint, _ i: Int) -> Bool { p.x < rects()[i].minX + ItemView.titleX(items[i]) }

    /// Klick auf den Text in der Eingabe: einmal setzt den Cursor, zweimal markiert das Wort, dreimal alles.
    private func select(at event: NSEvent) {
        guard let window, let editor = field?.currentEditor() as? NSTextView else { return }
        let p = NSPoint(x: editor.convert(event.locationInWindow, from: nil).x, y: editor.bounds.midY)
        let gap = editor.characterIndexForInsertion(at: p)
        switch event.clickCount {
        case ..<2: editor.setSelectedRange(NSRange(location: gap, length: 0))
        case 2:
            // Für das Wort zählt der Buchstabe unter der Maus, nicht die nächste Lücke. Hinter dem Text gibt es keinen.
            let letter = editor.characterIndex(for: window.convertPoint(toScreen: editor.convert(p, to: nil)))
            let place = NSRange(location: letter < (editor.string as NSString).length ? letter : gap, length: 0)
            editor.setSelectedRange(editor.selectionRange(forProposedRange: place, granularity: .selectByWord))
        default: editor.selectAll(nil)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard pressedHere else { return }
        if let id = pressedTodo {
            let now = convert(event.locationInWindow, from: nil)
            if drag == nil {
                guard hypot(now.x - pressStart.x, now.y - pressStart.y) >= 4 else { return }
                pressed = nil
                beginDrag(id)
            }
            continueDrag(offset: now.y - pressStart.y)
            return
        }
        // Beim Verschieben des Fensters bleibt die Maus im Fenster an derselben Stelle. Danach gilt das Loslassen nicht als Klick.
        if hypot(event.deltaX, event.deltaY) >= 4 || hypot(event.locationInWindow.x - pressPoint.x, event.locationInWindow.y - pressPoint.y) >= 4 {
            pressed = nil
        }
        superview?.mouseDragged(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        guard pressedHere else {
            // Der erste Klick eines Doppelklicks hat die Eingabe erst geöffnet: Das Textfeld kennt ihn nicht und markiert nichts.
            if event.clickCount == 2, field?.currentEditor()?.selectedRange.length == 0, isOnText(event) { select(at: event) }
            return
        }
        pressedHere = false
        superview?.mouseUp(with: event)
        let target = pressed
        pressed = nil
        pressedTodo = nil
        if drag != nil {
            endDrag()
            return
        }
        guard (superview as? DraggableTile)?.wasDragged != true else { return }
        guard let target else { return finishEditing(commit: true) }
        // In der bearbeiteten Zeile beendet nur der Kreis die Eingabe. Der zweite Klick eines Doppelklicks, der sie gerade geöffnet hat, nicht.
        if isEdited(target) {
            if event.clickCount < 2, let i = items.firstIndex(of: target), isOnMark(convert(pressPoint, from: nil), i) { finishEditing(commit: true) }
            return
        }
        // Rückt zwischen Drücken und Loslassen eine andere Zeile unter die Maus, gilt der Klick nicht.
        guard let i = index(at: convert(event.locationInWindow, from: nil)), items[i] == target else { return }
        if case .section(let section, _, let isOpen) = target {
            finishEditing(commit: true)
            // Beim Zuklappen steht die Maus noch hier, der untere Teil bleibt also da.
            lowerShown = true
            lowerWanted = true
            hoveredSection = section
            if isOpen { openSection = nil } else { open(section) }
            return
        }
        // Links der Kreis hakt ab, rechts das (x) löscht, der Rest der Zeile öffnet den Text. Maßgeblich ist, wo gedrückt wurde.
        let start = convert(pressPoint, from: nil)
        let onMark = isOnMark(start, i)
        switch target {
        case .todo(let todo) where isOnClose(start):
            // Nach dem Löschen rückt das nächste Todo unter die Maus. Ein Doppelklick darf es nicht mitlöschen.
            guard event.clickCount < 2, isOnClose(convert(event.locationInWindow, from: nil)) else { return }
            finishEditing(commit: true)
            actions?.remove(id: todo.id)
        case .todo(let todo) where isOnStep(start) && ItemView.offersStep(target):
            beginEditing(.newStep(todo.id))
        case .project(let project, _) where isOnStep(start) && ItemView.offersStep(target):
            beginEditing(.newStep(project.id))
        case .step(let step, _) where isOnClose(start):
            guard event.clickCount < 2, isOnClose(convert(event.locationInWindow, from: nil)) else { return }
            finishEditing(commit: true)
            actions?.remove(id: step.id)
        case .step(let step, _) where onMark:
            finishEditing(commit: true)
            Celebration.stop(in: self)
            let before = self.items
            actions?.toggleStep(id: step.id)
            if !step.done { celebrate(step: step.id, before: before) }
        case .step(let step, _): beginEditing(.existing(step.id))
        case .addStep(let id): beginEditing(.newStep(id))
        case .todo(let todo) where onMark:
            finishEditing(commit: true)
            Celebration.stop(in: self)
            actions?.toggle(id: todo.id)
            if !todo.done, plan.todos.contains(where: { $0.id == todo.id && $0.done }) {
                // Mit dem Ende der Eingabe oder dem Haken kann eine Zeile für Untertodos verschwunden sein.
                let items = items, all = rects(), main = zip(items, all).filter { if case .todo(let t) = $0.0 { !t.extra } else { false } }.map(\.1)
                guard let row = zip(items, all).first(where: { entry($0.0)?.id == todo.id })?.1 else { return }
                // Das Finale nutzt auch den Platz der Zusätze, mehr aber nicht.
                Celebration.play(for: todo.id, in: plan, view: self, mark: CGPoint(x: row.minX + 18, y: row.midY), row: row,
                                 marks: main.map { CGPoint(x: $0.minX + 18, y: $0.midY) }, area: all.prefix(min(todoItems.count, DayPlan.limit + 2)).reduce(NSRect.null) { $0.union($1) })
            }
        case .project(let project, _) where isOnClose(start):
            guard event.clickCount < 2, isOnClose(convert(event.locationInWindow, from: nil)) else { return }
            // Nach dem Anlegen ist schon das nächste Feld offen. Es bleibt samt Text stehen, während ein anderes Projekt geht.
            if editing != .newProject { finishEditing(commit: true) }
            actions?.remove(id: project.id)
        case .todo(let todo): beginEditing(.existing(todo.id))
        case .project(let project, _): beginEditing(.existing(project.id))
        case .add: beginEditing(.new)
        case .suggestion(let project): beginEditing(.suggestion(project.id))
        case .addProject: beginEditing(.newProject)
        case .title where isOnClose(start):
            guard event.clickCount < 2, isOnClose(convert(event.locationInWindow, from: nil)) else { return }
            finishEditing(commit: true)
            onRemoveTopic?()
        case .title: beginEditing(.title)
        case .peek:
            finishEditing(commit: true)
            setLower(true)
        case .past(let past) where onMark:
            finishEditing(commit: true)
            actions?.toggle(day: past.day, id: past.todo.id)
        case .all:
            finishEditing(commit: true)
            toggleAll()
        // Ein Klick daneben beendet nur die Eingabe.
        case .free, .heading, .section, .past, .week, .more, .line: finishEditing(commit: true)
        }
    }

    /// "Alle zeigen" und "Weniger zeigen".
    func toggleAll() {
        showsAll.toggle()
        offset = 0
        sync()
        heightChanged(shrink: true)
    }

    /// Ist der aufgeklappte Teil zu lang, rollt sein Ausschnitt.
    override func scrollWheel(with event: NSEvent) {
        let last = lastOffset
        guard last > 0, editing == nil, drag == nil, topic == nil || showsLower else { return super.scrollWheel(with: event) }
        if event.phase == .began { scrolled = 0 }
        scrolled -= event.hasPreciseScrollingDeltas ? event.scrollingDeltaY / 24 : event.scrollingDeltaY
        let steps = Int(scrolled)
        guard steps != 0 else { return }
        scrolled -= CGFloat(steps)
        let next = min(max(offset + steps, 0), last)
        guard next != offset else { return }
        offset = next
        sync()
    }

    // MARK: Umsortieren

    private func beginDrag(_ id: String) {
        func top() -> CGFloat? { zip(self.items, rects()).first { entry($0.0)?.id == id }?.1.minY }
        let before = top()
        // Das Fenster darf sich nicht abmelden, solange die Maustaste gedrückt ist. Die Tastatur geht beim Loslassen zurück.
        finishEditing(commit: true, keepKeyboard: true)
        // Beim Sortieren stehen nur die Todos da. Die gezogene Zeile bleibt dabei unter der Maus, das Fenster wird erst danach kleiner.
        // Wird ein Untertodo gezogen, bleibt alles offen. Nur eine Seite, die gerade noch fliegt, kommt sofort an.
        if items.contains(where: { isStep($0) && entry($0)?.id == id }) { Celebration.stop(in: self) } else { openSteps = [] }
        if let before, let after = top() { pressStart.y += after - before }
        let items = items
        guard let i = items.firstIndex(where: { entry($0)?.id == id }) else { return }
        let group = items.indices.filter { entry(items[$0])?.group == entry(items[i])?.group }
        guard let start = group.firstIndex(of: i) else { return }
        hovered = nil
        drag = Drag(id: id, group: group, start: start, target: start)
        views[i].lifted = true
    }

    /// Die gezogene Zeile folgt der Maus, die übrigen gleiten zur Seite.
    private func continueDrag(offset: CGFloat) {
        guard var d = drag, let last = d.group.last else { return }
        let rects = rects()
        // Bei einem Bildschirmwechsel mitten im Ziehen kann die Liste kürzer geworden sein.
        guard last < rects.count, last < views.count else { return cancelDrag() }
        var floating = rects[d.group[d.start]]
        floating.origin.y = min(max(floating.minY + offset, rects[d.group[0]].minY), rects[last].minY)
        views[d.group[d.start]].frame = floating
        d.target = d.group.indices.min { abs(rects[d.group[$0]].minY - floating.minY) < abs(rects[d.group[$1]].minY - floating.minY) } ?? d.start
        guard d.target != drag?.target else { return }
        drag = d
        for i in d.group.indices where i != d.start {
            // Zwischen altem und neuem Platz rückt jede Zeile um eins auf.
            let slot = i > d.start && i <= d.target ? i - 1 : i < d.start && i >= d.target ? i + 1 : i
            let view = views[d.group[i]], place = rects[d.group[slot]]
            if view.frame != place { view.glide(to: place) }
        }
    }

    private func cancelDrag() {
        drag = nil
        sync()
        heightChanged()
        releaseKeyboard()
        // Beim Ziehen zählt es nicht, wenn die Maus die Liste verlässt.
        leaveSteps()
        onDragEnd?()
    }

    private func endDrag() {
        guard let d = drag else { return }
        guard let last = d.group.last, last < items.count, last < views.count else { return cancelDrag() }
        drag = nil
        let view = views[d.group[d.start]], from = view.frame
        if d.target != d.start, let target = entry(items[d.group[d.target]]) {
            // Jede Zeile behält ihre Ansicht, damit beim Loslassen nichts umspringt.
            var moved = d.group.map { views[$0] }
            moved.insert(moved.remove(at: d.start), at: d.target)
            for (i, v) in zip(d.group, moved) { views[i] = v }
            actions?.move(id: d.id, onto: target.id)
        }
        sync()
        let slot = view.frame
        view.frame = from
        view.glide(to: slot)
        heightChanged()
        releaseKeyboard()
        // Beim Ziehen zählt es nicht, wenn die Maus die Liste verlässt.
        leaveSteps()
        onDragEnd?()
    }

    /// Nur für Bildschirmfotos: zeigt die erste Zeile so, als würde sie gerade nach unten gezogen.
    func holdDragForTesting() {
        guard case .todo(let todo)? = items.first else { return }
        beginDrag(todo.id)
        continueDrag(offset: rowHeight * 0.8)
    }

    /// Nur für Bildschirmfotos: Die Maus steht in Zeile `i`, wahlweise auf dem (x).
    func hoverForTesting(_ i: Int?, onClose: Bool = false) {
        hovered = i
        closeHot = onClose
    }

    /// Nur für Prüfungen: Jede Zeile steht an ihrem Platz und keine ist angehoben.
    var settledForTesting: Bool { zip(views, rects()).allSatisfy { $0.frame == $1 && !$0.lifted } && views.compactMap(\.item) == items }

    /// Rechtsklick auf den Kreis eines offenen Todos oder das Dreieck eines offenen Untertodos schaltet den Fokus weiter, auf ein Projekt markiert er es. Sonst kommt das Menü.
    override func rightMouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil), row = index(at: p)
        switch row.map({ items[$0] }) {
        // Fokus gibt es nur für heute, also nicht bei Projekten.
        case .step(let step, _)? where row.map { isOnMark(p, $0) } == true && !step.done && plan.step(step.id) != nil:
            finishEditing(commit: true)
            Celebration.stop(in: self)
            actions?.cycleMark(id: step.id)
        case .todo(let todo)? where p.x < ItemView.titleX && !todo.done:
            finishEditing(commit: true)
            actions?.cycleMark(id: todo.id)
        case .project(let project, _)? where Prefs.shared.markProjects, .suggestion(let project)?:
            finishEditing(commit: true)
            actions?.markProject(id: project.id)
        default: super.rightMouseDown(with: event)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let i = index(at: convert(event.locationInWindow, from: nil)), let entry = entry(items[i]) else {
            return superview?.menu(for: event)
        }
        return rowMenu(for: entry.id)
    }

    func rowMenu(for id: String) -> NSMenu {
        let menu = NSMenu()
        for (title, action) in [(L("Edit", "Bearbeiten"), #selector(editClicked(_:))), (L("Remove", "Entfernen"), #selector(removeClicked(_:)))] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.representedObject = id
            menu.addItem(item)
        }
        return menu
    }

    @objc private func editClicked(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { beginEditing(.existing(id)) }
    }

    @objc private func removeClicked(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { actions?.remove(id: id) }
    }
}

extension TodoListView: NSViewToolTipOwner {
    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
        guard let i = index(at: point) else { return "" }
        if isOnStep(point), ItemView.offersStep(items[i]) { return L("Add a sub-to-do", "Untertodo hinzufügen") }
        // Die Fläche gehört auch zum Dreieck: Ein Text, der ganz zu lesen ist, braucht keinen Hinweis.
        let text = text(of: items[i]) ?? ""
        return Draw.width(text, font: ItemView.font(items[i])) > rects()[i].width - ItemView.titleX(items[i]) - 12 - extraWidth(items[i]) ? text : ""
    }
}

/// Das allgemeine Menü beim Rechtsklick neben die Todos.
@MainActor
final class ToolMenu: NSObject {
    var onHistory: (() -> Void)?
    var onSettings: (() -> Void)?
    var onTopic: (() -> Void)?
    var onQuit: (() -> Void)?
    weak var actions: TodoActions? { didSet { trash.actions = actions } }
    private let trash = TrashMenu()

    func append(to menu: NSMenu) {
        defer { trash.append(to: menu, at: menu.items.count - 2) }
        let topic = actions?.canAddTopic == true ? [(L("New topic widget", "Neues Themen-Widget"), #selector(topicClicked))] : []
        for (title, action) in topic + [(L("Look back…", "Rückblick …"), #selector(historyClicked)), (L("Settings…", "Einstellungen …"), #selector(settingsClicked)), (L("Quit ThreeDo", "ThreeDo beenden"), #selector(quitClicked))] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
    }

    @objc private func topicClicked() { onTopic?() }
    @objc private func historyClicked() { onHistory?() }
    @objc private func settingsClicked() { onSettings?() }
    @objc private func quitClicked() { onQuit?() }
}
