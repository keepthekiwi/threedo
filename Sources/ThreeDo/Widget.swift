import AppKit
import ThreeDoCore

/// Das Widget auf dem Schreibtisch: breit mit der ganzen Liste oder klein mit Kreisen und Zusammenfassung.
final class WidgetView: NSView {
    var plan = DayPlan(day: "") {
        didSet { if plan != oldValue { invalidate() } }
    }
    var wide = true {
        didSet {
            guard wide != oldValue else { return }
            list.finishEditing(commit: true)
            invalidate()
        }
    }
    var hint: String? {
        didSet { if hint != oldValue { invalidate() } }
    }
    /// "Fokus?" steht in der Kopfzeile, wenn es keine Insel gibt, die es zeigt. Jeder Klick auf das Widget beantwortet es.
    var asksFocus = false {
        didSet { if asksFocus != oldValue { invalidate() } }
    }
    let list = TodoListView(rowHeight: 30)
    let toolMenu = ToolMenu()
    var onLayout: (() -> Void)?
    var onMoved: (() -> Void)?
    var onSizeChoice: ((Bool) -> Void)?

    private let header = TextStripView(frame: .zero)
    private var dragStart: (mouse: NSPoint, origin: NSPoint)?
    /// Das Widget wurde seit dem Drücken der Maustaste verschoben: Das Loslassen ist dann kein Klick.
    private(set) var wasDragged = false
    /// Verdeckt wird nichts gezeichnet, sonst sammelt macOS Grafikspeicher an. Das wird nachgeholt.
    private var dirtyWhileHidden = false
    /// Ein Fenster, das noch nie gezeichnet hat, gilt für macOS als unsichtbar. Das erste Bild muss also immer entstehen.
    private var hasDrawn = false

    private static let smallSide: CGFloat = 170
    private static let wideWidth: CGFloat = 340
    private static let smallMarks = 8

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        addSubview(header)
        addSubview(list)
        list.onHeight = { [weak self] _ in self?.invalidate() }
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    var preferredSize: NSSize {
        wide ? NSSize(width: Self.wideWidth, height: 38 + list.preferredHeight + 12) : NSSize(width: Self.smallSide, height: Self.smallSide)
    }

    func invalidate() {
        guard !hasDrawn || (window?.occlusionState.contains(.visible) ?? true) else {
            dirtyWhileHidden = true
            return
        }
        dirtyWhileHidden = false
        list.plan = plan
        onLayout?()
        needsDisplay = true
        sync()
    }

    func becameVisible() {
        if dirtyWhileHidden { invalidate() }
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        sync()
    }

    private func sync() {
        header.isHidden = !wide
        list.isHidden = !wide
        guard wide, bounds.width > 1 else { return }
        header.frame = NSRect(x: 18, y: 12, width: bounds.width - 36, height: 20)
        header.left = .init(text: "ThreeDo", weight: .semibold, color: Theme.textSecondary)
        header.right = hint.map { .init(text: $0, weight: .medium, color: Theme.notice) }
            ?? (asksFocus ? .init(text: L("Focus?", "Fokus?"), weight: .semibold, color: Theme.late) : nil)
        list.frame = NSRect(x: 8, y: 38, width: bounds.width - 16, height: list.preferredHeight)
    }

    // MARK: Zeichnen

    /// Die Todos im kleinen Format: offene immer, erledigte, soweit Platz ist.
    private var smallTodos: [Todo] {
        let all = plan.base + plan.extras
        var surplus = max(0, all.count - Self.smallMarks)
        return all.filter { todo in
            guard surplus > 0, todo.done else { return true }
            surplus -= 1
            return false
        }
    }

    private func center(_ i: Int) -> CGPoint {
        CGPoint(x: 28 + CGFloat(i % 4) * 32, y: 58 + CGFloat(i / 4) * 32)
    }

    override func draw(_ dirtyRect: NSRect) {
        let b = bounds.insetBy(dx: 0.5, dy: 0.5)
        guard b.width > 1 else { return }
        hasDrawn = true
        let shape = NSBezierPath(roundedRect: b, xRadius: 22, yRadius: 22)
        Theme.surface.setFill()
        shape.fill()
        Theme.border.setStroke()
        shape.lineWidth = 1
        shape.stroke()
        guard !wide else { return }

        let line = NSRect(x: 16, y: 0, width: bounds.width - 32, height: 18)
        Draw.text("ThreeDo", in: line.offsetBy(dx: 0, dy: 13), font: Theme.font(12, .semibold), color: Theme.textSecondary)
        let todos = smallTodos
        for (i, todo) in todos.enumerated() { Draw.todoMark(center: center(i), done: todo.done, mark: todo.mark, scale: 1.5) }
        if !plan.nextIsExtra {
            for i in todos.count..<max(todos.count, DayPlan.limit) {
                Draw.ring(center: center(i), diameter: 21.75, lineWidth: 2.25, color: NSColor(white: 1, alpha: 0.12))
            }
        }
        if plan.todos.isEmpty, hint == nil, !asksFocus, let question = list.question {
            (question as NSString).draw(with: NSRect(x: 16, y: 84, width: bounds.width - 30, height: 70), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                        attributes: [.font: Theme.font(12, .semibold), .foregroundColor: Theme.textPrimary])
            return
        }
        let headline = plan.todos.isEmpty ? L("Nothing planned yet", "Noch nichts geplant") : plan.openCount == 0 ? L("All done", "Alles geschafft") : L("\(plan.openCount) open", "\(plan.openCount) offen")
        Draw.text(hint ?? (asksFocus ? L("Focus?", "Fokus?") : headline), in: line.offsetBy(dx: 0, dy: bounds.height - 34), font: Theme.font(hint == nil ? 13 : 11, .semibold),
                  color: hint != nil ? Theme.notice : asksFocus ? Theme.late : plan.todos.isEmpty ? Theme.textSecondary : Theme.textPrimary)
    }

    // MARK: Maus

    override func mouseDown(with event: NSEvent) {
        wasDragged = false
        dragStart = window.map { (NSEvent.mouseLocation, $0.frame.origin) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let dragStart, let window else { return }
        let now = NSEvent.mouseLocation
        let dx = now.x - dragStart.mouse.x, dy = now.y - dragStart.mouse.y
        if !wasDragged, hypot(dx, dy) < 4 { return }
        wasDragged = true
        window.setFrameOrigin(NSPoint(x: dragStart.origin.x + dx, y: dragStart.origin.y + dy))
    }

    override func mouseUp(with event: NSEvent) {
        dragStart = nil
        if !wasDragged, asksFocus { list.actions?.answerFocus() }
        if wasDragged {
            onMoved?()
        } else if !wide {
            let p = convert(event.locationInWindow, from: nil)
            let todos = smallTodos
            if let i = todos.indices.first(where: { hypot(center($0).x - p.x, center($0).y - p.y) <= 15 }) {
                Celebration.stop(in: self)
                list.actions?.toggle(id: todos[i].id)
                if !todos[i].done, plan.todos.contains(where: { $0.id == todos[i].id && $0.done }) {
                    let area = bounds.insetBy(dx: 8, dy: 8)
                    Celebration.play(for: todos[i].id, in: plan, view: self, mark: center(i), row: area, marks: (0..<DayPlan.limit).map(center), area: area, scale: 1.5)
                }
            }
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil), todos = smallTodos
        guard !wide, let i = todos.indices.first(where: { hypot(center($0).x - p.x, center($0).y - p.y) <= 15 }), !todos[i].done else {
            return super.rightMouseDown(with: event)
        }
        list.actions?.cycleMark(id: todos[i].id)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        for (title, action, on) in [(L("Small", "Klein"), #selector(smallClicked), !wide), (L("Wide", "Breit"), #selector(wideClicked), wide)] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.state = on ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        toolMenu.append(to: menu)
        return menu
    }

    @objc private func smallClicked() { onSizeChoice?(false) }
    @objc private func wideClicked() { onSizeChoice?(true) }
}

@MainActor
final class WidgetController: NSObject {
    private var panel: ToolPanel?
    private var view: WidgetView?
    weak var actions: TodoActions?

    var plan = DayPlan(day: "") {
        didSet { view?.plan = plan }
    }
    var hint: String? {
        didSet { view?.hint = hint }
    }
    var projects = Projects() {
        didSet { view?.list.projects = projects }
    }
    var past: [PastTodo] = [] {
        didSet { view?.list.past = past }
    }
    var question: String? {
        didSet { view?.list.question = question }
    }
    var asksFocus = false {
        didSet { view?.asksFocus = asksFocus }
    }
    var enabled = false {
        didSet { if enabled != oldValue { enabled ? show() : hide() } }
    }
    var settingsAnchor: NSRect? { panel?.frame }
    /// Nur für Prüfungen.
    var viewForTesting: WidgetView? { view }

    private func show() {
        // Auf dem Schreibtisch, also hinter allen normalen Fenstern.
        let panel = ToolPanel(level: NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1),
                              behavior: [.canJoinAllSpaces, .stationary, .ignoresCycle])
        let view = WidgetView(frame: .zero)
        view.wide = Prefs.shared.widgetWide
        view.plan = plan
        view.asksFocus = asksFocus
        view.list.question = question
        view.list.projects = projects
        view.list.past = past
        view.list.actions = actions
        view.toolMenu.onSettings = { [weak self, weak panel] in
            if let panel { self?.actions?.openSettings(below: panel.frame) }
        }
        view.toolMenu.onHistory = { [weak self, weak panel] in
            if let panel { self?.actions?.openHistory(near: panel.frame) }
        }
        view.toolMenu.onQuit = { [weak self] in self?.actions?.quit() }
        view.onSizeChoice = { [weak view] wide in
            Prefs.shared.widgetWide = wide
            view?.wide = wide
        }
        view.onMoved = { [weak panel, weak view] in
            if let f = panel?.frame { Prefs.shared.widgetTopLeft = NSPoint(x: f.minX, y: f.maxY) }
            // Wie viele Projekte hinpassen, hängt von der Höhe auf dem Bildschirm ab.
            view?.invalidate()
        }
        view.onLayout = { [weak self] in self?.layout() }
        // Nur für Prüfungen: Verdeckt zeichnet das Widget nicht und ließe sich nicht testen.
        if CommandLine.arguments.contains("--widget-oben") { panel.level = .floating }
        panel.contentView = view
        self.panel = panel
        self.view = view
        NotificationCenter.default.addObserver(
            self, selector: #selector(occlusionChanged), name: NSWindow.didChangeOcclusionStateNotification, object: panel)
        view.invalidate()
        panel.orderFrontRegardless()
    }

    @objc private func occlusionChanged() {
        if panel?.occlusionState.contains(.visible) == true { view?.becameVisible() }
    }

    private func hide() {
        view?.list.finishEditing(commit: true)
        NotificationCenter.default.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: panel)
        panel?.orderOut(nil)
        panel = nil
        view = nil
    }

    /// Die linke obere Ecke bleibt fest, das Widget wächst nach unten.
    func layout() {
        guard let panel, let view else { return }
        let size = view.preferredSize
        func frame(_ p: NSPoint) -> NSRect { NSRect(x: p.x, y: p.y - size.height, width: size.width, height: size.height) }
        var target = frame(Prefs.shared.widgetTopLeft ?? defaultTopLeft)
        // Liegt die gemerkte Stelle auf keinem Bildschirm mehr, zurück an die Standardstelle.
        if !NSScreen.screens.contains(where: { $0.frame.intersects(target) }) { target = frame(defaultTopLeft) }
        if panel.frame != target { panel.setFrame(target, display: true) }
    }

    /// Etwas eingerückt, damit links Platz für Ordner und andere Widgets bleibt.
    private var defaultTopLeft: NSPoint {
        let visible = (NSScreen.screens.first ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        return NSPoint(x: visible.minX + 400, y: visible.maxY - 40)
    }
}
