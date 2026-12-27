import AppKit
import ThreeDoCore

/// Runder Knopf mit Symbol, wie das Zahnrad in der Insel.
final class RoundButton: NSView {
    private let symbol: String
    private var hovered = false { didSet { if hovered != oldValue { needsDisplay = true } } }
    var isEnabled = true { didSet { if isEnabled != oldValue { needsDisplay = true } } }
    var onClick: (() -> Void)?

    init(symbol: String, label: String) {
        self.symbol = symbol
        super.init(frame: NSRect(x: 0, y: 0, width: 26, height: 26))
        toolTip = label
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(label)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    /// Hier endet der Klick: Sonst zöge er das Fenster.
    override func mouseDown(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if isEnabled, bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
    }
    override func accessibilityPerformPress() -> Bool {
        guard isEnabled else { return false }
        onClick?()
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        Draw.roundedFill(bounds, radius: bounds.height / 2, color: Theme.raised)
        if hovered, isEnabled { Draw.roundedFill(bounds, radius: bounds.height / 2, color: Theme.hover) }
        Draw.symbol(symbol, in: bounds, pointSize: 10, color: !isEnabled ? Theme.faint : hovered ? Theme.textPrimary : Theme.textSecondary)
    }
}

/// Eine Reihe von Feldern, von denen genau eines gewählt ist. Mit `values` steht über der Beschriftung eine große Zahl.
final class ChoiceView: NSView {
    let labels: [String]
    var values: [String]? { didSet { if values != oldValue { needsDisplay = true } } }
    var selected = 0 { didSet { if selected != oldValue { needsDisplay = true } } }
    var onPick: ((Int) -> Void)?
    private let gap: CGFloat

    init(labels: [String], gap: CGFloat) {
        self.labels = labels
        self.gap = gap
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.radioGroup)
        setAccessibilityLabel(labels.joined(separator: ", "))
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if let i = labels.indices.first(where: { rect($0).contains(p) }) { onPick?(i) }
    }

    func rect(_ i: Int) -> NSRect {
        let w = (bounds.width - gap * CGFloat(labels.count - 1)) / CGFloat(labels.count)
        return NSRect(x: CGFloat(i) * (w + gap), y: 0, width: w, height: bounds.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        if gap == 0 { Draw.roundedFill(bounds, radius: 8, color: Theme.raised) }
        for (i, label) in labels.enumerated() {
            let r = rect(i), on = i == selected
            guard let values else {
                if on { Draw.roundedFill(r.insetBy(dx: 2, dy: 2), radius: 6, color: Theme.faint) }
                Draw.text(label, in: r, font: Theme.font(12, .medium), color: on ? Theme.textPrimary : Theme.textSecondary, alignment: .center)
                continue
            }
            Draw.roundedFill(r, radius: 10, color: on ? Theme.raised : Theme.raised.withAlphaComponent(0.45))
            if on {
                Theme.faint.setStroke()
                NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10).stroke()
            }
            Draw.text(values[i], in: NSRect(x: r.minX, y: 8, width: r.width, height: 24), font: NSFont.monospacedDigitSystemFont(ofSize: 19, weight: .semibold),
                      color: on ? Theme.textPrimary : Theme.textSecondary, alignment: .center)
            Draw.text(label, in: NSRect(x: r.minX, y: 33, width: r.width, height: 16), font: Theme.font(11), color: Theme.textSecondary, alignment: .center)
        }
    }
}

/// Die Tage untereinander, der neueste oben. Vor jeder Woche steht eine Überschrift mit Trennlinie.
final class DaysView: NSView {
    private struct Line {
        let todo: Todo
        let rect: NSRect
    }
    private struct Block {
        let day: String
        let rect: NSRect
        let lines: [Line]
    }

    private var blocks: [Block] = []
    private var headings: [(text: String, y: CGFloat)] = []
    private var today = ""
    private var hovered: String? { didSet { if hovered != oldValue { needsDisplay = true } } }
    var onToggle: ((String, String) -> Void)?

    private static let titleX: CGFloat = 152
    private static let textFont = Theme.font(13)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Legt alles an und passt die eigene Höhe an.
    func show(_ days: [DayPlan], in range: ClosedRange<String>, today: String, minHeight: CGFloat) {
        self.today = today
        blocks = []
        headings = []
        let width = frame.width
        var y: CGFloat = 4, key = min(range.upperBound, today), week = ""
        while key >= range.lowerBound {
            let monday = Days.monday(of: key)
            if monday != week {
                week = monday
                if !headings.isEmpty { y += 14 }
                headings.append((Days.weekTitle(key, today: today), y))
                y += 34
            }
            let plan = days.first { $0.day == key }
            var lines: [Line] = [], lineY = y + 4
            for todo in (plan?.base ?? []) + (plan?.extras ?? []) {
                let w = width - Self.titleX - (todo.extra ? 62 : 14)
                let h = max(18, ceil((todo.title as NSString).boundingRect(
                    with: NSSize(width: w, height: 1000), options: [.usesLineFragmentOrigin], attributes: [.font: Self.textFont]).height))
                lines.append(Line(todo: todo, rect: NSRect(x: Self.titleX, y: lineY, width: w, height: h)))
                lineY += h + 7
            }
            let height = lines.isEmpty ? 26 : max(42, lineY - y)
            blocks.append(Block(day: key, rect: NSRect(x: 0, y: y, width: width, height: height), lines: lines))
            y += height + 4
            key = Days.adding(-1, to: key)
        }
        setFrameSize(NSSize(width: width, height: max(y + 8, minHeight)))
        needsDisplay = true
    }

    private func mark(_ line: Line) -> CGPoint { CGPoint(x: line.rect.minX - 18, y: line.rect.minY + 9) }

    private func line(at p: NSPoint) -> (day: String, todo: Todo)? {
        for b in blocks where b.rect.contains(p) {
            for l in b.lines where hypot(mark(l).x - p.x, mark(l).y - p.y) <= 13 && (b.day == today || !l.todo.done || l.todo.late) { return (b.day, l.todo) }
        }
        return nil
    }

    override func mouseMoved(with event: NSEvent) { hovered = line(at: convert(event.locationInWindow, from: nil))?.todo.id }
    override func mouseExited(with event: NSEvent) { hovered = nil }
    override func mouseUp(with event: NSEvent) {
        if let hit = line(at: convert(event.locationInWindow, from: nil)) { onToggle?(hit.day, hit.todo.id) }
    }

    override func draw(_ dirtyRect: NSRect) {
        for (i, h) in headings.enumerated() {
            if i > 0 {
                Theme.border.setFill()
                NSRect(x: 0, y: h.y - 4, width: bounds.width, height: 1).fill()
            }
            Draw.text(h.text, in: NSRect(x: 0, y: h.y + 6, width: bounds.width, height: 18), font: Theme.font(11, .semibold), color: Theme.textSecondary)
        }
        for b in blocks {
            let empty = b.lines.isEmpty
            let name = b.day == today ? L("Today", "Heute") : Days.weekday(b.day)
            let nameRect = NSRect(x: 0, y: b.rect.minY + 4, width: 120, height: 18)
            Draw.text(name, in: nameRect, font: Theme.font(13, .medium), color: empty ? Theme.textSecondary : Theme.textPrimary)
            guard !empty else {
                Draw.text(L("No to-dos", "Keine Todos"), in: NSRect(x: Self.titleX - 25, y: nameRect.minY, width: 200, height: 18), font: Self.textFont, color: Theme.faint)
                continue
            }
            Draw.text(Days.short(b.day), in: nameRect.offsetBy(dx: 0, dy: 17), font: Theme.font(11), color: Theme.textSecondary)
            for l in b.lines {
                if hovered == l.todo.id { Draw.disc(center: mark(l), diameter: 25, color: Theme.border) }
                Draw.todoMark(center: mark(l), done: l.todo.done, color: l.todo.late ? Theme.late : Theme.done)
                (l.todo.title as NSString).draw(with: l.rect, options: [.usesLineFragmentOrigin], attributes: [
                    .font: Self.textFont, .foregroundColor: l.todo.done ? Theme.textSecondary : Theme.textPrimary])
                if l.todo.extra {
                    Draw.text(L("Extra", "Zusatz"), in: NSRect(x: bounds.width - 58, y: l.rect.minY, width: 44, height: 18), font: Theme.font(11), color: Theme.faint, alignment: .right)
                }
            }
        }
    }

    /// Nur für Prüfungen: Mitte des Kreises eines Todos in Fensterkoordinaten.
    func markForTesting(_ id: String) -> NSPoint? {
        blocks.flatMap(\.lines).first { $0.todo.id == id }.map { convert(mark($0), to: nil) }
    }
    var headingsForTesting: [String] { headings.map(\.text) }
}

/// Jedes Todo des Zeitraums ein Dreieck, das älteste links oben: erledigt gefüllt, offen nur ein Rahmen. Beim Überfahren treten die anderen Tage zurück.
final class MosaicView: NSView {
    struct Item: Equatable {
        let day: String
        let todo: Todo
    }

    var items: [Item] = [] {
        didSet {
            guard items != oldValue else { return }
            if let h = hovered, h >= items.count { hovered = nil }
            needsDisplay = true
            onHover?(hovered.map { items[$0] })
        }
    }
    private(set) var hovered: Int? {
        didSet {
            guard hovered != oldValue else { return }
            needsDisplay = true
            onHover?(hovered.map { items[$0] })
        }
    }
    /// Die Seite des Dreiecks, der die Maus am nächsten ist, in der Reihenfolge der Untertodos: links, rechts, Grundseite.
    private var side: Int? {
        didSet {
            guard side != oldValue, showsSides else { return }
            needsDisplay = true
            onHover?(hovered.map { items[$0] })
        }
    }
    /// Zeigt beim Überfahren das Untertodo der Seite statt nur das Todo.
    var showsSides = false
    /// Das Untertodo, auf dessen Seite die Maus steht.
    var hoveredStep: (side: Int, step: Step)? {
        guard showsSides, let hovered, let side, items[hovered].todo.steps.indices.contains(side) else { return nil }
        return (side, items[hovered].todo.steps[side])
    }
    var onHover: ((Item?) -> Void)?
    var onToggle: ((String, String) -> Void)?
    var maxSide: CGFloat = 52
    var emptyText = L("No to-dos in this period yet", "Noch keine Todos in diesem Zeitraum")
    /// Zeigt nur an: Klicks und Ziehen gehen an die umgebende Ansicht.
    var isPassive = false
    var mosaic: Mosaic { Mosaic(count: items.count, in: bounds.size, maxSide: maxSide) }

    static func items(_ days: [DayPlan]) -> [Item] {
        // Ausgeschaltet bleiben Untertodos auch hier weg.
        (Prefs.shared.showSteps ? days : days.map(\.withoutSteps)).flatMap { day in (day.base + day.extras).map { Item(day: day.day, todo: $0) } }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { isPassive ? nil : super.hitTest(point) }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseMoved(with event: NSEvent) { hover(at: convert(event.locationInWindow, from: nil)) }
    override func mouseExited(with event: NSEvent) { hover(at: nil) }

    private func hover(at p: CGPoint?) {
        let i = p.flatMap { mosaic.index(at: $0) }
        hovered = i
        guard let p, let i else { return side = nil }
        let c = mosaic.corners(i)
        func distance(_ k: Int) -> CGFloat {
            let a = c[k], b = c[(k + 1) % 3]
            return abs((b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x))
        }
        side = (0..<3).min { distance($0) < distance($1) }
    }

    override func mouseDown(with event: NSEvent) {
        // Zwischen den Dreiecken lässt sich das Fenster ziehen.
        if mosaic.index(at: convert(event.locationInWindow, from: nil)) == nil { super.mouseDown(with: event) }
    }
    override func mouseUp(with event: NSEvent) {
        if let i = mosaic.index(at: convert(event.locationInWindow, from: nil)) { onToggle?(items[i].day, items[i].todo.id) }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !items.isEmpty else {
            Draw.text(emptyText, in: bounds, font: Theme.font(13), color: Theme.textSecondary, alignment: .center)
            return
        }
        let m = mosaic, day = hovered.map { items[$0].day }
        for (i, item) in items.enumerated() {
            let color = !item.todo.done ? Theme.open : item.todo.late ? Theme.late : Theme.done
            let corners = item.todo.extra ? m.smallCorners(i) : m.corners(i), shade = color.withAlphaComponent(day == nil || day == item.day ? 1 : 0.28)
            if item.todo.done {
                Draw.shape(corners, shade, line: m.line)
            } else {
                // Dünner als die Linie der gefüllten, aber außen gleich groß: Die Ecken rücken um den Unterschied nach außen.
                let thin = max(0.7, m.line * 0.5), c = CGPoint(x: (corners[0].x + corners[1].x + corners[2].x) / 3, y: (corners[0].y + corners[1].y + corners[2].y) / 3)
                let grow = 1 + (m.line - thin) / 2 / (abs(corners[2].x - corners[0].x) * 0.2887)
                // Lila heißt hier nachgetragen, deshalb zeigt der Rückblick keinen Fokus.
                let steps = Slot.steps(of: item.todo, focus: false), outer = corners.map { CGPoint(x: c.x + ($0.x - c.x) * grow, y: c.y + ($0.y - c.y) * grow) }
                if !steps.isEmpty { Draw.frame(steps, outer, free: shade, line: thin, alpha: shade.alphaComponent) }
                // Der blaue Rahmen bleibt auch, wenn alle Untertodos erledigt sind: Gezählt wird das Todo erst, wenn es abgehakt ist.
                if steps.isEmpty || Draw.allDone(steps) { Draw.shape(outer, shade, filled: false, line: thin) }
            }
        }
        if let h = hovered, let (side, _) = hoveredStep {
            // Nur die Seite des Untertodos tritt hervor, die Farben der anderen bleiben zu sehen.
            Draw.edge(side, of: m.corners(h), Theme.textPrimary, line: max(2.5, m.line * 1.5))
        } else if let h = hovered { Draw.shape(items[h].todo.extra ? m.smallCorners(h) : m.corners(h), Theme.textPrimary, filled: false, line: max(1.5, m.line)) }
    }

    /// Nur für Prüfungen: Mitte eines Dreiecks in Fensterkoordinaten.
    func centerForTesting(_ i: Int) -> NSPoint {
        let c = mosaic.corners(i)
        return convert(NSPoint(x: (c[0].x + c[1].x + c[2].x) / 3, y: (c[0].y + c[1].y + c[2].y) / 3), to: nil)
    }
    /// Die Maus steht innen kurz vor der Mitte einer Seite.
    func hoverForTesting(_ i: Int, side k: Int) {
        let c = mosaic.corners(i), a = c[k], b = c[(k + 1) % 3], o = c[(k + 2) % 3]
        hover(at: CGPoint(x: (a.x + b.x) / 2 * 0.9 + o.x * 0.1, y: (a.y + b.y) / 2 * 0.9 + o.y * 0.1))
    }
    func hoverForTesting(_ i: Int?) { hovered = i.map { min($0, items.count - 1) } }
}

/// Unter den Dreiecken: das Todo unter der Maus, sonst die Bedeutung der Farben.
private final class DetailView: PieceView {
    var item: MosaicView.Item? { didSet { if item != oldValue { needsDisplay = true } } }
    var today = ""

    override func draw(_ dirtyRect: NSRect) {
        let top = NSRect(x: 0, y: 0, width: bounds.width, height: 20), bottom = NSRect(x: 0, y: 20, width: bounds.width, height: 17)
        guard let item else {
            var x: CGFloat = 0
            for (text, color) in [(L("Done", "Erledigt"), Theme.done), (L("Marked later", "Nachgetragen"), Theme.late), (L("Open", "Offen"), Theme.open)] {
                Draw.shape([CGPoint(x: x + 1, y: 14.5), CGPoint(x: x + 6, y: 6), CGPoint(x: x + 11, y: 14.5)], color, filled: color != Theme.open, line: 1.2)
                Draw.text(text, in: NSRect(x: x + 18, y: 0, width: 100, height: 20), font: Theme.font(12), color: Theme.textSecondary)
                x += 18 + Draw.width(text, font: Theme.font(12)) + 20
            }
            // Von der Farbe unabhängig: Kleine Dreiecke sind Zusätze.
            Draw.shape([CGPoint(x: x + 3, y: 12.5), CGPoint(x: x + 6, y: 7.3), CGPoint(x: x + 9, y: 12.5)], Theme.textSecondary, line: 0.8)
            Draw.text(L("Small: extra", "Klein: Zusatz"), in: NSRect(x: x + 18, y: 0, width: 120, height: 20), font: Theme.font(12), color: Theme.textSecondary)
            Draw.text(L("Hover over a triangle to see its to-do", "Maus auf ein Dreieck zeigt das Todo"), in: bottom, font: Theme.font(11), color: Theme.faint)
            return
        }
        let todo = item.todo, isToday = item.day == today
        Draw.text(todo.title, in: top, font: Theme.font(13, .medium), color: Theme.textPrimary)
        let state = switch (todo.done, todo.late) {
        case (false, _): isToday ? L("open, click to check it off", "offen, Klick hakt ab") : L("left open, click to mark it done", "offen geblieben, Klick trägt es nach")
        case (true, true): L("marked done later, click to undo", "nachgetragen, Klick nimmt es zurück")
        case (true, false): L("done", "erledigt")
        }
        Draw.text((isToday ? L("Today", "Heute") : "\(Days.weekday(item.day)), \(Days.short(item.day))") + (todo.extra ? L(" · Extra", " · Zusatz") : "") + " · " + state, in: bottom, font: Theme.font(11), color: Theme.textSecondary)
    }
}

/// Der Rückblick: links die Tage zum Lesen, rechts dieselben Todos als Dreiecke.
final class HistoryView: SettingsBackground {
    enum Mode: Int { case days, triangles }

    static let size = NSSize(width: 600, height: 540)
    private static let pad: CGFloat = 18

    private(set) var mode = Mode.days
    private(set) var period = Period.days
    private(set) var offset = 0
    private var days: [DayPlan] = []
    private var today = ""
    var onToggle: ((String, String) -> Void)?

    private let title = TextStripView(frame: .zero)
    private let heading = TextStripView(frame: .zero)
    let modes = ChoiceView(labels: [L("Days", "Tage"), L("Triangles", "Dreiecke")], gap: 0)
    let tiles = ChoiceView(labels: Period.allCases.map(\.label), gap: 8)
    let back = RoundButton(symbol: "chevron.left", label: L("Back", "Zurück"))
    let forward = RoundButton(symbol: "chevron.right", label: L("Forward", "Vor"))
    let closeButton = RoundButton(symbol: "xmark", label: L("Close", "Schließen"))
    private let scroll = NSScrollView(frame: .zero)
    let list: DaysView
    let mosaic = MosaicView(frame: .zero)
    private let detail = DetailView(frame: .zero)

    init() {
        let pad = Self.pad, inner = Self.size.width - 2 * pad
        list = DaysView(frame: NSRect(x: 0, y: 0, width: inner, height: 10))
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        title.frame = NSRect(x: pad, y: 17, width: 200, height: 20)
        title.left = .init(text: L("Look back", "Rückblick"), weight: .semibold, color: Theme.textPrimary)
        closeButton.setFrameOrigin(NSPoint(x: Self.size.width - pad - 26, y: 14))
        modes.frame = NSRect(x: (Self.size.width - 200) / 2, y: 13, width: 200, height: 28)
        back.setFrameOrigin(NSPoint(x: pad, y: 56))
        forward.setFrameOrigin(NSPoint(x: pad + 32, y: 56))
        heading.frame = NSRect(x: pad + 72, y: 59, width: inner - 72, height: 20)
        dividers = [NSRect(x: 16, y: 94, width: Self.size.width - 32, height: 1)]
        scroll.frame = NSRect(x: pad, y: 95, width: inner, height: Self.size.height - 95 - 12)
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.borderType = .noBorder
        scroll.documentView = list
        tiles.frame = NSRect(x: pad, y: 108, width: inner, height: 56)
        mosaic.frame = NSRect(x: pad, y: 178, width: inner, height: Self.size.height - 178 - 64)
        detail.frame = NSRect(x: pad, y: Self.size.height - 52, width: inner, height: 38)
        for v in [title, modes, closeButton, back, forward, heading, scroll, tiles, mosaic, detail] { addSubview(v) }

        modes.onPick = { [weak self] in self?.select(mode: Mode(rawValue: $0) ?? .days) }
        tiles.onPick = { [weak self] in self?.select(period: Period(rawValue: $0) ?? .days) }
        back.onClick = { [weak self] in self?.step(-1) }
        forward.onClick = { [weak self] in self?.step(1) }
        list.onToggle = { [weak self] in self?.onToggle?($0, $1) }
        mosaic.onToggle = { [weak self] in self?.onToggle?($0, $1) }
        mosaic.onHover = { [weak self] in self?.detail.item = $0 }
    }

    required init?(coder: NSCoder) { nil }

    func show(_ history: History, today plan: DayPlan) {
        var merged = history
        merged.record(plan)
        days = merged.days
        today = plan.day
        detail.today = today
        sync()
    }

    func select(mode: Mode) {
        guard mode != self.mode else { return }
        self.mode = mode
        offset = 0
        sync(fade: true)
        scrollToTop()
    }

    func select(period: Period) {
        self.period = period
        offset = 0
        sync(fade: true)
    }

    func step(_ direction: Int) {
        guard direction < 0 ? back.isEnabled : forward.isEnabled else { return }
        offset += direction
        sync(fade: true)
        scrollToTop()
    }

    /// In der Tagesansicht stehen zuerst die letzten sieben Tage, davor ganze Wochen von Montag bis Sonntag.
    private var shownPeriod: Period { mode == .triangles ? period : offset == 0 ? .days : .week }

    private func inRange(_ range: ClosedRange<String>) -> [DayPlan] { days.filter { range.contains($0.day) } }

    private func sync(fade: Bool = false) {
        let range = shownPeriod.range(today: today, offset: offset), shown = inRange(range)
        heading.left = .init(text: shownPeriod.title(today: today, offset: offset), weight: .semibold, color: Theme.textPrimary)
        heading.right = .init(text: Tally(shown).text, color: Theme.textSecondary)
        // Zurück geht es, solange dort noch Todos liegen.
        back.isEnabled = days.first.map { $0.day < range.lowerBound } ?? false
        forward.isEnabled = offset < 0
        modes.selected = mode.rawValue
        tiles.selected = period.rawValue
        tiles.values = Period.allCases.map { "\(Tally(inRange($0.range(today: today, offset: 0))).done)" }
        scroll.isHidden = mode != .days
        for v in [tiles, mosaic, detail] { v.isHidden = mode != .triangles }
        if mode == .days {
            list.show(shown, in: range, today: today, minHeight: scroll.contentSize.height)
        } else {
            if fade { mosaic.fadeNextChange(duration: 0.25) }
            mosaic.items = MosaicView.items(shown)
        }
    }

    private func scrollToTop() {
        scroll.contentView.scroll(to: .zero)
        scroll.reflectScrolledClipView(scroll.contentView)
    }
}

/// Fenster des Rückblicks. Esc schließt es, die Pfeiltasten blättern.
final class HistoryPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { close() }
    override func keyDown(with event: NSEvent) {
        let view = contentView as? HistoryView
        switch event.keyCode {
        case 53: close()
        case 123: view?.step(-1)
        case 124: view?.step(1)
        default: super.keyDown(with: event)
        }
    }
}

@MainActor
final class HistoryController: NSObject, NSWindowDelegate {
    private var panel: HistoryPanel?
    /// Liefert den Verlauf und den laufenden Tag. Gelesen wird die Datei nur, solange das Fenster offen ist.
    var source: (() -> (History, DayPlan))?
    var onToggle: ((String, String) -> Void)?

    var isOpen: Bool { panel?.isVisible ?? false }

    /// Ein zweiter Klick schließt das Fenster. Liegt es hinter anderen, kommt es erst einmal nach vorn.
    func toggle(near tool: NSRect) {
        if isOpen, panel?.isKeyWindow == true { panel?.close() } else { open(near: tool) }
    }

    /// `makeKey: false` ist nur für Prüfungen da: Das Fenster nimmt dann niemandem die Tastatur weg.
    /// Mit `period` öffnet sich gleich die Ansicht mit den Dreiecken.
    func open(near tool: NSRect, period: Period? = nil, makeKey: Bool = true) {
        if panel == nil { build(near: tool) }
        refresh()
        if let period {
            viewForTesting?.select(mode: .triangles)
            viewForTesting?.select(period: period)
        }
        if makeKey { panel?.makeKeyAndOrderFront(nil) }
        panel?.orderFrontRegardless()
    }

    func refresh() {
        guard let view = viewForTesting, let (history, today) = source?() else { return }
        view.show(history, today: today)
    }

    func close() { panel?.close() }

    private func build(near tool: NSRect) {
        let size = HistoryView.size
        let area = (NSScreen.screens.first { $0.frame.intersects(tool) } ?? NSScreen.main)?.visibleFrame ?? NSRect(origin: tool.origin, size: size)
        let origin = NSPoint(x: round(area.midX - size.width / 2), y: round(area.midY - size.height / 2 + area.height * 0.06))
        let panel = HistoryPanel(contentRect: NSRect(origin: origin, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isFloatingPanel = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.managed, .fullScreenAuxiliary]
        panel.appearance = NSAppearance(named: .darkAqua)
        // Ein gewöhnliches Fenster: Klickst du in eine andere App, rückt es nach hinten.
        panel.level = .normal
        panel.delegate = self
        let view = HistoryView()
        view.onToggle = { [weak self] in self?.onToggle?($0, $1) }
        view.closeButton.onClick = { [weak self] in self?.close() }
        panel.contentView = view
        self.panel = panel
    }

    /// Wie bei den Einstellungen: Geschlossen wird das Fenster ganz abgebaut, damit es keinen Speicher belegt.
    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? HistoryPanel else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard self.panel === closing, !closing.isVisible else { return }
                closing.delegate = nil
                closing.contentView = nil
                self.panel = nil
            }
        }
    }

    /// Nur für Prüfungen.
    var viewForTesting: HistoryView? { panel?.contentView as? HistoryView }
}
