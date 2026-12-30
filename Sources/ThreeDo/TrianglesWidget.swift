import AppKit
import ThreeDoCore

/// Kleine Kachel auf dem Schreibtisch: die Todos eines Zeitraums als Dreiecke. Ein Klick darauf öffnet den Rückblick.
final class TrianglesView: NSView {
    static let size = NSSize(width: 170, height: 170)

    let choice = ChoiceView(labels: ["7", "W", "M", "Q", L("Y", "J")], gap: 0)
    let mosaic = MosaicView(frame: NSRect(x: 14, y: 50, width: 142, height: 78))
    let toolMenu = ToolMenu()
    var period = Period.week { didSet { if period != oldValue { onPeriod?(period) } } }
    var onPeriod: ((Period) -> Void)?
    var onOpen: (() -> Void)?
    var onMoved: (() -> Void)?

    private var tally = Tally([])
    private var dragStart: (mouse: NSPoint, origin: NSPoint)?
    private var wasDragged = false
    /// Verdeckt wird nichts gezeichnet. Das erste Bild muss aber immer entstehen, vorher gilt das Fenster als unsichtbar.
    private var hasDrawn = false
    private var pending: [DayPlan]?

    init() {
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        wantsLayer = true
        choice.frame = NSRect(x: 14, y: 134, width: 142, height: 24)
        choice.onPick = { [weak self] in self?.period = Period(rawValue: $0) ?? .week }
        choice.toolTip = L("7 days, week, month, quarter, year", "7 Tage, Woche, Monat, Quartal, Jahr")
        mosaic.maxSide = 26
        mosaic.emptyText = L("Still empty", "Noch leer")
        mosaic.isPassive = true
        mosaic.showsSides = true
        mosaic.onHover = { [weak self] _ in self?.needsDisplay = true }
        addSubview(mosaic)
        addSubview(choice)
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func show(_ days: [DayPlan]) {
        guard !hasDrawn || ToolPanel.ignoresOcclusion || (window?.occlusionState.contains(.visible) ?? true) else {
            pending = days
            return
        }
        pending = nil
        tally = Tally(days)
        choice.selected = period.rawValue
        mosaic.items = MosaicView.items(days)
        needsDisplay = true
    }

    func becameVisible() {
        if let pending { show(pending) }
    }

    override func draw(_ dirtyRect: NSRect) {
        hasDrawn = true
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 22, yRadius: 22)
        Theme.surface.setFill()
        shape.fill()
        Theme.border.setStroke()
        shape.lineWidth = 1
        shape.stroke()
        let line = NSRect(x: 16, y: 13, width: bounds.width - 32, height: 18)
        // Beim Überfahren steht oben das Todo und darunter das Untertodo der Seite, auf der die Maus steht. Sonst steht dort der Zeitraum mit der Zahl der erledigten.
        if let i = mosaic.hovered, mosaic.items.indices.contains(i) {
            let item = mosaic.items[i]
            Draw.text(item.todo.title, in: line, font: Theme.font(12, .semibold), color: Theme.textPrimary)
            if let (side, step) = mosaic.hoveredStep { return Draw.step(step, side: side, in: line.offsetBy(dx: 0, dy: 16)) }
            Draw.text(Days.short(item.day), in: line.offsetBy(dx: 0, dy: 15), font: Theme.font(10), color: Theme.textSecondary)
        } else {
            Draw.text(period.label, in: line, font: Theme.font(12, .semibold), color: Theme.textSecondary)
            Draw.text("\(tally.done)", in: line, font: NSFont.monospacedDigitSystemFont(ofSize: 15, weight: .semibold), color: Theme.textPrimary, alignment: .right)
            Draw.text(L("\(tally.done) of \(tally.total) done", "\(tally.done) von \(tally.total) erledigt"), in: line.offsetBy(dx: 0, dy: 15), font: Theme.font(10), color: Theme.textSecondary)
        }
    }

    // MARK: Maus

    override func mouseDown(with event: NSEvent) {
        wasDragged = false
        dragStart = window.map { (NSEvent.mouseLocation, $0.frame.origin) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let dragStart, let window else { return }
        let now = NSEvent.mouseLocation, dx = now.x - dragStart.mouse.x, dy = now.y - dragStart.mouse.y
        if !wasDragged, hypot(dx, dy) < 4 { return }
        wasDragged = true
        window.setFrameOrigin(NSPoint(x: dragStart.origin.x + dx, y: dragStart.origin.y + dy))
    }

    override func mouseUp(with event: NSEvent) {
        guard dragStart != nil else { return }
        dragStart = nil
        wasDragged ? onMoved?() : onOpen?()
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        toolMenu.append(to: menu)
        return menu
    }
}

@MainActor
final class TrianglesController: NSObject {
    private var panel: ToolPanel?
    private(set) var view: TrianglesView?
    weak var actions: TodoActions?
    /// Liefert den Verlauf und den laufenden Tag, wie beim Rückblick.
    var source: (() -> (History, DayPlan))?

    var enabled = false {
        didSet { if enabled != oldValue { enabled ? show() : hide() } }
    }

    var frame: NSRect? { panel?.frame }

    /// Im Speicher bleiben nur die Todos des gewählten Zeitraums.
    func refresh() {
        guard let view, let (saved, today) = source?() else { return }
        var history = saved
        history.record(today)
        view.show(history.days(in: view.period.range(today: today.day, offset: 0)))
    }

    private func show() {
        let panel = ToolPanel(level: NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1),
                              behavior: [.canJoinAllSpaces, .stationary, .ignoresCycle])
        let view = TrianglesView()
        view.period = Prefs.shared.trianglesPeriod
        view.onPeriod = { [weak self] in
            Prefs.shared.trianglesPeriod = $0
            self?.refresh()
        }
        view.onOpen = { [weak self, weak panel, weak view] in
            if let panel, let view { self?.actions?.openHistory(near: panel.frame, period: view.period) }
        }
        view.onMoved = { [weak panel] in
            if let f = panel?.frame { Prefs.shared.trianglesTopLeft = NSPoint(x: f.minX, y: f.maxY) }
        }
        view.toolMenu.actions = actions
        view.toolMenu.onHistory = view.onOpen
        view.toolMenu.onSettings = { [weak self, weak panel] in
            if let panel { self?.actions?.openSettings(below: panel.frame) }
        }
        view.toolMenu.onTopic = { [weak self, weak panel] in
            if let panel { self?.actions?.addTopic(near: panel.frame) }
        }
        view.toolMenu.onQuit = { [weak self] in self?.actions?.quit() }
        if CommandLine.arguments.contains("--widget-oben") { panel.level = .floating }
        panel.contentView = view
        self.panel = panel
        self.view = view
        NotificationCenter.default.addObserver(
            self, selector: #selector(occlusionChanged), name: NSWindow.didChangeOcclusionStateNotification, object: panel)
        layout()
        refresh()
        panel.orderFrontRegardless()
    }

    @objc private func occlusionChanged() {
        if panel?.occlusionState.contains(.visible) == true { view?.becameVisible() }
    }

    private func hide() {
        NotificationCenter.default.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: panel)
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        view = nil
    }

    func layout() {
        guard let panel else { return }
        let size = TrianglesView.size
        func frame(_ p: NSPoint) -> NSRect { NSRect(x: p.x, y: p.y - size.height, width: size.width, height: size.height) }
        let visible = (NSScreen.screens.first ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        // Rechts neben der Standardstelle des Todo-Widgets.
        let standard = frame(NSPoint(x: min(visible.minX + 756, visible.maxX - size.width - 16), y: visible.maxY - 40))
        var target = Prefs.shared.trianglesTopLeft.map(frame) ?? standard
        if !NSScreen.screens.contains(where: { $0.frame.intersects(target) }) { target = standard }
        panel.setFrame(target, display: true)
    }
}
