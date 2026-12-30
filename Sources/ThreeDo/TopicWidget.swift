import AppKit
import ThreeDoCore

/// Ein Thema auf dem Schreibtisch: oben die Überschrift, darunter seine Projekte wie in "Projekte & Next".
final class TopicView: NSView, DraggableTile {
    static let width: CGFloat = 340

    let list = TodoListView(rowHeight: 30)
    let toolMenu = ToolMenu()
    /// Die Größe hat sich geändert. `true`: Das Fenster darf weich dorthin wachsen oder schrumpfen.
    var onLayout: ((Bool) -> Void)?
    var onMoved: (() -> Void)?
    /// Das Thema soll weg. Gibt es darin schon Projekte, hat der Nutzer das bestätigt.
    var onRemove: (() -> Void)?

    /// Die Maus und die linke obere Ecke des Fensters beim Drücken. Die Höhe darf sich währenddessen ändern.
    private var dragStart: (mouse: NSPoint, corner: NSPoint)?
    private(set) var wasDragged = false
    var isMoving: Bool { dragStart != nil && wasDragged }
    /// Verdeckt wird nichts gezeichnet. Das erste Bild muss aber immer entstehen, vorher gilt das Fenster als unsichtbar.
    private var hasDrawn = false
    private var pending: (Topic, String)?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        addSubview(list)
        list.hidesLower = !IslandView.showsLowerForTesting
        list.onHeight = { [weak self] _ in self?.onLayout?(true) }
        list.onEditing = { [weak self] editing in
            // Erst im nächsten Durchlauf: Vielleicht geht es gleich mit der nächsten Eingabe weiter.
            if !editing {
                self?.perform(#selector(TopicView.dropIfEmpty), with: nil, afterDelay: 0)
                self?.closeUnlessInside()
            }
        }
        // War die Maus dabei schon weg, klappt das Widget danach zu.
        list.onDragEnd = { [weak self] in self?.closeUnlessInside() }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        list.onRemoveTopic = { [weak self] in self?.askRemove() }
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    var preferredSize: NSSize { NSSize(width: Self.width, height: 8 + list.preferredHeight + 12) }

    func show(_ topic: Topic, day: String) {
        guard !hasDrawn || ToolPanel.ignoresOcclusion || (window?.occlusionState.contains(.visible) ?? true) else {
            pending = (topic, day)
            return
        }
        pending = nil
        // Der Tag bestimmt das Alter der Projekte.
        if list.plan.day != day { list.plan = DayPlan(day: day) }
        list.topic = topic
        onLayout?(false)
    }

    func becameVisible() {
        if let (topic, day) = pending { show(topic, day: day) }
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        placeList()
    }

    /// Auch ohne neue Fenstergröße nötig: Die Liste kann höher werden, während das Fenster noch wächst.
    func placeList() { list.frame = NSRect(x: 8, y: 8, width: Self.width - 16, height: list.preferredHeight) }

    override func draw(_ dirtyRect: NSRect) {
        hasDrawn = true
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 22, yRadius: 22)
        Theme.surface.setFill()
        shape.fill()
        Theme.border.setStroke()
        shape.lineWidth = 1
        shape.stroke()
    }

    // MARK: Entfernen

    /// Ein angelegtes Thema, in das nichts eingetragen wurde, verschwindet wieder.
    @objc private func dropIfEmpty() {
        if list.editing == nil, list.topic?.isEmpty == true { onRemove?() }
    }

    /// Mit Projekten darin fragt ein kleines Menü nach, damit kein Klick daneben das ganze Thema wegräumt.
    private func askRemove() {
        guard let topic = list.topic else { return }
        guard !topic.projects.items.isEmpty else { onRemove?(); return }
        confirmation(topic).popUp(positioning: nil, at: NSPoint(x: bounds.maxX - 40, y: 40), in: self)
    }

    private func confirmation(_ topic: Topic) -> NSMenu {
        let count = topic.projects.items.count, menu = NSMenu()
        let remove = NSMenuItem(title: L("Delete topic with \(count) \(count == 1 ? "project" : "projects")", "Thema mit \(count) \(count == 1 ? "Projekt" : "Projekten") löschen"),
                                action: #selector(removeClicked), keyEquivalent: "")
        remove.target = self
        menu.addItem(remove)
        menu.addItem(NSMenuItem(title: L("Cancel", "Abbrechen"), action: nil, keyEquivalent: ""))
        menu.items.last?.target = self
        menu.items.last?.action = #selector(cancelClicked)
        return menu
    }

    @objc private func removeClicked() { onRemove?() }
    @objc private func cancelClicked() {}

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        if let topic = list.topic {
            let item = NSMenuItem(title: L("Delete topic", "Thema löschen"), action: #selector(removeClicked), keyEquivalent: "")
            item.target = self
            if !topic.projects.items.isEmpty { item.submenu = confirmation(topic) }
            menu.addItem(item)
            menu.addItem(.separator())
        }
        toolMenu.append(to: menu)
        return menu
    }

    // MARK: Maus

    // Mehr als fünf Projekte sind nur zu sehen, solange die Maus auf dem Widget steht.
    override func mouseEntered(with event: NSEvent) { list.pointer(inside: true) }
    override func mouseExited(with event: NSEvent) { closeUnlessInside() }
    private func closeUnlessInside() { if !mouseIsOver { list.pointer(inside: false) } }

    override func mouseDown(with event: NSEvent) {
        wasDragged = false
        dragStart = window.map { (NSEvent.mouseLocation, NSPoint(x: $0.frame.minX, y: $0.frame.maxY)) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let dragStart, let window else { return }
        let now = NSEvent.mouseLocation, dx = now.x - dragStart.mouse.x, dy = now.y - dragStart.mouse.y
        if !wasDragged, hypot(dx, dy) < 4 { return }
        wasDragged = true
        window.setFrameTopLeftPoint(NSPoint(x: dragStart.corner.x + dx, y: dragStart.corner.y + dy))
    }

    override func mouseUp(with event: NSEvent) {
        dragStart = nil
        if wasDragged {
            onMoved?()
        } else if !list.frame.contains(convert(event.locationInWindow, from: nil)) {
            // Klicks in der Liste wertet sie selbst aus.
            list.finishEditing(commit: true)
        }
    }

    /// Das Fenster wird abgebaut.
    func shutDown() {
        NSObject.cancelPreviousPerformRequests(withTarget: self)
        (onLayout, onMoved, onRemove) = (nil, nil, nil)
    }
}

/// Das Fenster eines Themas.
@MainActor
final class TopicTile: NSObject {
    let id: String
    let view = TopicView()
    private let panel = ToolPanel(level: TopicTile.desktop, behavior: TopicTile.onDesktop)
    private let motion = TileMotion()
    /// Nur für Prüfungen und Bilder abschaltbar.
    var animated = true
    /// Sucht einen freien Platz, wenn es keinen gemerkten gibt.
    var freePlace: () -> NSPoint = { .zero }
    private var substitute: NSPoint?
    private var clickMonitors: [Any] = []

    private static let desktop = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    private static let onDesktop: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

    var frame: NSRect { panel.frame }
    var isRaised: Bool { !clickMonitors.isEmpty }

    init(id: String) {
        self.id = id
        super.init()
        if CommandLine.arguments.contains("--widget-oben") { panel.level = .floating }
        panel.contentView = view
        view.onLayout = { [weak self] animated in self?.layout(animated: animated) }
        // Aufgeklappt liegt es über den Widgets darunter.
        view.list.onExpand = { [weak self] open in if open { self?.panel.orderFrontRegardless() } }
        view.onMoved = { [weak self] in
            guard let self else { return }
            Prefs.shared.setTopicTopLeft(self.id, NSPoint(x: self.frame.minX, y: self.frame.maxY))
            self.layout()
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(occlusionChanged), name: NSWindow.didChangeOcclusionStateNotification, object: panel)
    }

    @objc private func occlusionChanged() {
        if panel.occlusionState.contains(.visible) { view.becameVisible() }
    }

    func appear() { panel.orderFrontRegardless() }

    /// Der Bildschirm hat sich geändert: Ein Ersatzplatz wird neu gesucht.
    func screensChanged() {
        substitute = nil
        layout()
    }

    /// Die linke obere Ecke bleibt fest, das Widget wächst nach unten.
    func layout(animated: Bool = false) {
        let size = view.preferredSize
        func frame(_ p: NSPoint) -> NSRect { NSRect(x: p.x, y: p.y - size.height, width: size.width, height: size.height) }
        func free() -> NSPoint {
            let place = substitute ?? freePlace()
            substitute = place
            return place
        }
        // Wird es gerade verschoben, gilt die Stelle, an der es jetzt ist.
        let moving = view.isMoving ? NSPoint(x: panel.frame.minX, y: panel.frame.maxY) : nil
        var target = frame(moving ?? Prefs.shared.topicTopLeft(id) ?? free())
        // Liegt die gemerkte Stelle auf keinem Bildschirm mehr, kommt es vorerst woanders hin.
        if moving == nil, !NSScreen.screens.contains(where: { $0.frame.intersects(target) }) { target = frame(free()) }
        view.placeList()
        motion.move(panel, to: target, smooth: animated && self.animated && moving == nil, duration: 0.24 * view.list.slowdown) { [weak self] in
            // Zwischendurch verschoben oder abgelöst: zum Schluss stimmt die Größe auf jeden Fall.
            if let self, !self.view.isMoving { self.layout() }
        }
    }

    /// Gerade angelegt, liegt es über allen Fenstern, sonst wäre es hinter ihnen nicht zu sehen. Der erste Klick woanders
    /// legt es auf den Schreibtisch zu den anderen Widgets.
    func raise() {
        guard !isRaised else { return }
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        // Nach dem Verhalten setzen, das die Ebene zurückstellen kann.
        panel.level = .floating
        panel.orderFrontRegardless()
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: { [weak self] _ in self?.lower() }) { clickMonitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: clicks, handler: { [weak self] event in
            if let self, event.window !== self.panel { self.lower() }
            return event
        }) { clickMonitors.append(m) }
    }

    func lower() {
        guard isRaised else { return }
        clickMonitors.forEach(NSEvent.removeMonitor)
        clickMonitors = []
        panel.collectionBehavior = Self.onDesktop
        panel.level = CommandLine.arguments.contains("--widget-oben") ? .floating : Self.desktop
        panel.orderFrontRegardless()
    }

    func close(commit: Bool) {
        view.list.finishEditing(commit: commit)
        view.shutDown()
        clickMonitors.forEach(NSEvent.removeMonitor)
        clickMonitors = []
        NotificationCenter.default.removeObserver(self)
        motion.stop()
        panel.orderOut(nil)
        // Erst im nächsten Durchlauf abbauen, denn der Klick kann aus diesem Fenster kommen.
        let panel = panel
        DispatchQueue.main.async { MainActor.assumeIsolated { panel.contentView = nil } }
    }
}

/// Alle Themen-Widgets.
@MainActor
final class TopicsController {
    weak var actions: TodoActions?
    private var tiles: [String: TopicTile] = [:]
    /// Plätze der übrigen Widgets. Ein neues Themen-Widget soll sie nicht verdecken.
    var otherFrames: () -> [NSRect] = { [] }
    /// Nur für Prüfungen und Bilder abschaltbar.
    var animated = true { didSet { tiles.values.forEach { $0.animated = animated } } }

    var topics = Topics() { didSet { if topics != oldValue { sync() } } }
    var day = "" { didSet { if day != oldValue { sync() } } }
    var enabled = false { didSet { if enabled != oldValue { sync() } } }

    /// Ein Hinweis erscheint nur in dem Widget, das er betrifft.
    func show(hint: String?, in id: String? = nil) {
        for (key, tile) in tiles { tile.view.list.topicHint = key == id ? hint : nil }
    }

    /// Beim Schließen kann eine Eingabe übernommen werden, die wieder hierher führt. Deshalb zählt immer der aktuelle Stand.
    private func sync() {
        for id in Array(tiles.keys) where !enabled || !topics.contains(id) {
            tiles.removeValue(forKey: id)?.close(commit: topics.contains(id))
        }
        guard enabled else { return }
        for topic in topics.items {
            if let tile = tiles[topic.id] { tile.view.show(topic, day: day) } else { open(topic) }
        }
    }

    private func open(_ topic: Topic) {
        let tile = TopicTile(id: topic.id), view = tile.view, id = topic.id
        tile.animated = animated
        tile.freePlace = { [weak self] in self?.place(near: nil, except: id) ?? .zero }
        view.list.actions = actions
        view.toolMenu.actions = actions
        view.onRemove = { [weak self] in self?.actions?.remove(id: id) }
        view.toolMenu.onTopic = { [weak self, weak tile] in if let tile { self?.actions?.addTopic(near: tile.frame) } }
        view.toolMenu.onHistory = { [weak self, weak tile] in if let tile { self?.actions?.openHistory(near: tile.frame) } }
        view.toolMenu.onSettings = { [weak self, weak tile] in if let tile { self?.actions?.openSettings(below: tile.frame) } }
        view.toolMenu.onQuit = { [weak self] in self?.actions?.quit() }
        tiles[id] = tile
        view.show(topic, day: day)
        tile.appear()
    }

    /// Merkt sich für ein neues Thema einen freien Platz in der Nähe von `frame`.
    func reservePlace(for id: String, near frame: NSRect) {
        Prefs.shared.setTopicTopLeft(id, place(near: frame, except: id))
    }

    /// Das neue Widget kommt nach vorn, mit dem Cursor in der Überschrift.
    func beginNew(_ id: String) {
        guard let tile = tiles[id] else { return }
        tile.raise()
        tile.view.list.beginEditing(.title)
    }

    private func place(near frame: NSRect?, except id: String) -> NSPoint {
        let others = otherFrames(), near = frame ?? others.first
        let screen = near.flatMap { near in NSScreen.screens.first { $0.frame.intersects(near) } } ?? NSScreen.screens.first ?? NSScreen.main
        let area = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        // So hoch wie ein Thema mit fünf Projekten, damit es noch etwas wachsen kann.
        return TilePlacement.topLeft(size: NSSize(width: TopicView.width, height: 230), near: near ?? NSRect(x: area.minX, y: area.maxY, width: 0, height: 0), area: area,
                                     taken: others + tiles.filter { $0.key != id }.map(\.value.frame))
    }

    func screensChanged() { tiles.values.forEach { $0.screensChanged() } }

    /// Nur für Prüfungen.
    func tileForTesting(_ id: String) -> TopicTile? { tiles[id] }
    var countForTesting: Int { tiles.count }
}
