import AppKit
import ThreeDoCore

/// Oberer Bildschirmrand: mit Kamera-Aussparung (Notch) oder ohne.
struct ScreenGeometry: Equatable {
    /// Rechter Rand der Aussparung in Bildschirmkoordinaten.
    var notchMaxX: CGFloat?
    var barHeight: CGFloat

    @MainActor
    static func of(_ screen: NSScreen) -> ScreenGeometry {
        let top = screen.safeAreaInsets.top
        if top > 0, let right = screen.auxiliaryTopRightArea {
            return ScreenGeometry(notchMaxX: ceil(screen.frame.maxX - right.width), barHeight: ceil(top))
        }
        let bar = screen.frame.maxY - screen.visibleFrame.maxY
        return ScreenGeometry(notchMaxX: nil, barHeight: bar > 10 ? ceil(bar) : 24)
    }
}

/// Fläche für den Inhalt der aufgeklappten Liste. Klicks daneben gehen an die Insel.
private final class IslandContent: NSView {
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func menu(for event: NSEvent) -> NSMenu? { superview?.menu(for: event) }
}

/// Die drei Dreiecke in Ruhe.
private final class BadgeView: PieceView {
    var plan = DayPlan(day: "") {
        didSet {
            guard plan != oldValue else { return }
            fadeNextChange()
            needsDisplay = true
        }
    }
    var barHeight: CGFloat = 0
    /// Breite des Teils in der Menüleiste.
    var tabWidth: CGFloat = 0
    var asks = false {
        didSet {
            guard asks != oldValue else { return }
            fadeNextChange()
            needsDisplay = true
        }
    }
    static let font = Theme.font(12, .semibold)
    static let pinFont = Theme.font(12, .medium)
    static var textWidth: CGFloat { Draw.width(L("Focus?", "Fokus?"), font: font) }

    override func draw(_ dirtyRect: NSRect) {
        let bar = NSRect(x: 0, y: 0, width: tabWidth, height: barHeight)
        if asks {
            Draw.text(L("Focus?", "Fokus?"), in: bar, font: Self.font, color: Theme.textPrimary, alignment: .center)
        } else {
            Draw.badge(center: CGPoint(x: bar.midX, y: bar.midY), plan: plan)
        }
        if let pinned = plan.pinned {
            // Der Streifen beginnt 2 Punkte über dem Ende der Menüleiste. Der Text steht in seiner Mitte.
            Draw.text(pinned.title, in: NSRect(x: 15, y: barHeight - 2, width: bounds.width - 27, height: bounds.height - barHeight + 2), font: Self.pinFont,
                      color: Theme.textPrimary)
        }
    }
}

/// Knopf in der Fußzeile. Den Klick wertet die Insel aus.
private final class FooterIcon: PieceView {
    private let symbol: String
    init(symbol: String) {
        self.symbol = symbol
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { nil }
    override func draw(_ dirtyRect: NSRect) {
        Draw.roundedFill(bounds, radius: 14, color: Theme.raised)
        Draw.symbol(symbol, in: bounds, pointSize: 13, color: Theme.textSecondary)
    }
}

/// Die Insel: in Ruhe drei Dreiecke für die drei Plätze, beim Überfahren mit der Maus die Liste.
///
/// Beim Aufklappen wird das (durchsichtige) Fenster in einem Schritt groß. Die schwarze Fläche wächst dann aus den Dreiecken
/// heraus, beim Zuklappen umgekehrt. Diese Bewegung rechnet macOS, die App zeichnet dafür kein einziges Bild neu.
final class IslandView: NSView {
    var plan = DayPlan(day: "") {
        didSet {
            guard plan != oldValue else { return }
            badge.plan = plan
            list.plan = plan
            if expanded {
                refit()
            } else if !windowExpanded {
                settle()
            }
            sync()
        }
    }
    /// Statt der Dreiecke steht in Ruhe "Fokus?" auf lila Fläche da. Dann klappt erst ein Klick die Liste auf.
    var asksFocus = false {
        didSet {
            guard asksFocus != oldValue else { return }
            badge.asks = asksFocus
            fillLayer.fillColor = (asksFocus && !expanded ? Theme.late : Theme.island).cgColor
            guard !windowExpanded else { return }
            cancel(#selector(expandOnHover))
            settle()
        }
    }
    private var slack = NSSize.zero
    /// Die geschlossene Insel gleitet auf ihre neue Größe. Das Fenster ist dabei so groß, dass beide Zustände hineinpassen.
    private func settle() {
        // Mit angeheftetem Task kann sich auch nur der Teil in der Menüleiste ändern.
        guard slack != .zero || restRect.size != bounds.size || badge.tabWidth != tabWidth else { return }
        slack = bounds.size
        onLayout?()
        sync()
        move(to: restRect, duration: Self.openTime) { [weak self] in
            self?.slack = .zero
            self?.onLayout?()
            self?.sync()
        }
    }
    var onFocusAnswer: (() -> Void)?
    /// Kurzer Hinweis oben rechts, zum Beispiel wenn die Regel etwas nicht zulässt.
    var hint: String? {
        didSet { if hint != oldValue { sync() } }
    }
    let geometry: ScreenGeometry
    let list = TodoListView(rowHeight: 34)
    private(set) var expanded = false
    /// Das Fenster hat noch die Größe der Liste. Beim Zuklappen bleibt das so, bis die Bewegung zu Ende ist.
    private(set) var windowExpanded = false
    /// Abstand der Dreiecke vom linken Rand der Liste. Nur am rechten Bildschirmrand nicht null.
    var badgeX: CGFloat = 0
    var onLayout: (() -> Void)?
    var onSettings: (() -> Void)?
    var onHistory: (() -> Void)?
    var onTopic: (() -> Void)?
    /// Der (+)-Knopf für ein neues Themen-Widget steht links neben den anderen Knöpfen.
    var offersTopics = false {
        didSet {
            guard offersTopics != oldValue else { return }
            plus.isHidden = !offersTopics
            list.cornerRoom = offersTopics ? 118 : 82
            sync()
        }
    }
    let toolMenu = ToolMenu()
    /// Nur für Prüfungen ("--ohne-maus"): nicht aufklappen, wenn die Maus darübersteht.
    var ignoresHover = false
    /// Nur für Prüfungen: Die offene Liste klappt nicht nach einer Weile von selbst zu.
    var staysOpen = false
    /// Nur für Prüfungen: Der untere Teil steht immer da.
    static var showsLowerForTesting = false
    /// Nur für Prüfungen: ohne Bewegung oder verlangsamt.
    var animated = true
    var slowdown = 1.0

    private let content = IslandContent(frame: .zero)
    private let badge = BadgeView(frame: .zero)
    private let gear = FooterIcon(symbol: "gearshape")
    private let past = FooterIcon(symbol: "calendar")
    private let plus = FooterIcon(symbol: "plus")
    private let header = TextStripView(frame: .zero)
    private let fillLayer = CAShapeLayer()
    private let edgeLayer = CAShapeLayer()
    /// Beschneidet den Inhalt während der Bewegung auf die schwarze Fläche.
    private let maskLayer = CAShapeLayer()
    private var motion = 0
    private var tracking: [NSTrackingArea] = []
    private var trackedRects: [NSRect] = []
    private var mouseInside = false
    /// Solange die Liste offen ist, wird sie nur höher. So springt sie unter der Maus nicht.
    private var floor: CGFloat = 0
    /// Klappen die Projekte zu, bleibt das Fenster bis zum Ende der Bewegung so hoch wie vorher.
    private var hold: CGFloat = 0
    private var shownHeight: CGFloat = 0
    private var shownBelow = false

    /// Breite in Ruhe mit drei Dreiecken.
    static let baseWidth: CGFloat = 62
    /// Jeder Zusatz macht Platz für ein weiteres, kleineres Dreieck.
    /// Breite in der Menüleiste. Ein angehefteter Task macht sie nicht breiter, damit er dort keine Symbole verdeckt.
    private var tabWidth: CGFloat {
        asksFocus ? BadgeView.textWidth + 32 : Self.baseWidth + CGFloat(Slot.extraWidth(for: plan)) * Draw.extraStep
    }
    /// Breite des Streifens unter der Menüleiste, der den angehefteten Task zeigt. Ohne Task null.
    private var stripWidth: CGFloat {
        guard let pinned = plan.pinned else { return 0 }
        return min(Draw.width(pinned.title, font: BadgeView.pinFont) + 30, Self.maxStrip)
    }
    private static let maxStrip: CGFloat = 260
    var restWidth: CGFloat { max(tabWidth, stripWidth) }
    var restHeight: CGFloat { geometry.barHeight + (stripWidth > 0 ? 20 : 0) }
    static let width: CGFloat = 340
    private static let footerHeight: CGFloat = 30
    /// Sanfter Anlauf, langes Auslaufen, ohne Nachfedern.
    private static let curve = CAMediaTimingFunction(controlPoints: 0.32, 0.72, 0, 1)
    private static let openTime = 0.45
    private static let closeTime = 0.36

    init(geometry: ScreenGeometry) {
        self.geometry = geometry
        super.init(frame: .zero)
        wantsLayer = true
        content.wantsLayer = true
        fillLayer.fillColor = Theme.island.cgColor
        edgeLayer.fillColor = nil
        edgeLayer.strokeColor = Theme.islandBorder.cgColor
        edgeLayer.lineWidth = 1
        for l in [fillLayer, edgeLayer] {
            l.zPosition = -1
            layer?.addSublayer(l)
        }
        for v in [header, list, plus, past, gear] { content.addSubview(v) }
        list.cornerRoom = 82
        plus.isHidden = true
        list.hidesLower = !Self.showsLowerForTesting
        content.isHidden = true
        addSubview(content)
        addSubview(badge)
        setShape(restRect)
        list.onEditing = { [weak self] editing in
            // Ist die Maus schon weg: das neue Todo noch kurz zeigen, dann zuklappen. Bei leerem Eingabefeld bleibt
            // etwas mehr Zeit, um gleich das nächste zu tippen.
            self?.collapseUnlessInside(after: editing ? 4 : 0.8)
        }
        list.onHeight = { [weak self] shrink in
            if let self, self.windowExpanded { self.expanded ? self.refit(shrink: shrink) : self.sync() }
        }
        list.onTyping = { [weak self] in self?.collapseUnlessInside(after: 4) }
        list.onDragEnd = { [weak self] in
            // Losgelassen außerhalb der Liste: Beim Ziehen meldet macOS das Verlassen nicht.
            if let self, let window = self.window, !window.frame.contains(NSEvent.mouseLocation) { self.mouseInside = false }
            self?.collapseUnlessInside(after: 0.8)
        }
        list.onClickOutside = { [weak self] in self?.collapseNow() }
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        for l in [fillLayer, edgeLayer, maskLayer] { l.contentsScale = window?.backingScaleFactor ?? 2 }
    }

    // MARK: Maße

    private var contentHeight: CGFloat {
        geometry.barHeight + 2 + list.preferredHeight + (buttonsBelow ? 8 + Self.footerHeight + 10 : list.showsLower ? 12 : 6)
    }

    /// Ist "Projekte & Next" oder "Vortage" aufgeklappt, stehen die Knöpfe unter der Liste, sonst rechts neben "Vortage".
    private var buttonsBelow: Bool { list.openSection != nil }

    /// Höhe der offenen Liste. Das Fenster kann kurz höher sein.
    private var openHeight: CGFloat { max(contentHeight, floor) }

    var preferredSize: NSSize {
        guard !windowExpanded else { return NSSize(width: Self.width, height: max(openHeight, hold)) }
        return NSSize(width: max(restWidth, slack.width), height: max(restHeight, slack.height))
    }

    private var restRect: CGRect { CGRect(x: badgeX, y: 0, width: restWidth, height: restHeight) }
    private var openRect: CGRect { CGRect(x: 0, y: 0, width: Self.width, height: openHeight) }

    private var gearRect: NSRect {
        // Die Zeile "Vortage" ist 30 Punkte hoch und die letzte der Liste.
        let middle = buttonsBelow ? openHeight - 10 - Self.footerHeight / 2 : geometry.barHeight + 2 + list.preferredHeight - 15
        return NSRect(x: bounds.width - 10 - 10 - 28, y: middle - 14, width: 28, height: 28)
    }

    /// Links neben dem Zahnrad: der Rückblick.
    private var pastRect: NSRect { gearRect.offsetBy(dx: -36, dy: 0) }
    /// Links daneben: ein neues Themen-Widget.
    private var plusRect: NSRect { pastRect.offsetBy(dx: -36, dy: 0) }

    // MARK: Aufbau

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        sync()
    }

    private func sync() {
        badge.barHeight = geometry.barHeight
        badge.tabWidth = tabWidth
        if trackedRects != activeRects { updateTrackingAreas() }
        badge.frame = NSRect(x: windowExpanded ? badgeX : 0, y: 0, width: restWidth, height: restHeight)
        content.isHidden = !windowExpanded
        guard windowExpanded, bounds.width >= Self.width else { return }
        content.frame = bounds
        header.frame = NSRect(x: 18, y: 0, width: bounds.width - 36, height: geometry.barHeight)
        header.left = .init(text: "ThreeDo", weight: .semibold, color: Theme.textPrimary)
        list.frame = NSRect(x: 10, y: geometry.barHeight + 2, width: bounds.width - 20, height: list.preferredHeight + 12)
        let lower = list.showsLower
        if lower {
            gear.frame = gearRect
            past.frame = pastRect
            plus.frame = plusRect
        }
        // Die Knöpfe gehören zum unteren Teil und blenden mit ihm ein und aus.
        for button in [plus, past, gear] where button.alphaValue != (lower ? 1 : 0) {
            let from = button.layer?.presentation()?.opacity ?? Float(button.alphaValue)
            button.alphaValue = lower ? 1 : 0
            if let l = button.layer, expanded, animated { animate(l, "opacity", from: from, to: Float(lower ? 1 : 0), duration: 0.22 * slowdown, curve: CAMediaTimingFunction(name: .easeOut)) }
        }
        // Rechts bleibt es leer, nur ein Hinweis steht dort für einen Moment.
        header.right = hint.map { .init(text: $0, weight: .medium, color: Theme.notice) }
    }

    // MARK: Form und Bewegung

    /// Oben gerade am Bildschirmrand, unten rund. Oben bleibt der Linienzug offen, dort gibt es keine Kante.
    private func outline(_ rect: CGRect, inset: CGFloat = 0) -> CGPath {
        let open = rect.width >= Self.width
        let radius = min(open ? 24 : (geometry.notchMaxX != nil ? 16 : 14), rect.height / 2, rect.width / 2) - inset
        let left = rect.minX + inset, right = rect.maxX - inset, bottom = rect.maxY - inset
        // Mit angeheftetem Task ist der Teil in der Menüleiste schmaler als der Streifen darunter. Der Linienzug hat immer
        // gleich viele Punkte, nur so geht eine Form weich in die andere über.
        let tab = open ? right : min(rect.minX + tabWidth - inset, right), step = right - tab
        let shoulder = rect.minY + geometry.barHeight - 2 + (step > 0 ? inset : 0)
        let outer = min(10, step / 2), inner = min(8, step / 2)
        let path = CGMutablePath()
        /// Viertelkreis von der aktuellen Stelle über die Ecke `c` nach `p`.
        func corner(_ c: CGPoint, _ p: CGPoint) {
            let from = path.currentPoint, k: CGFloat = 0.5523
            path.addCurve(to: p, control1: CGPoint(x: from.x + (c.x - from.x) * k, y: from.y + (c.y - from.y) * k),
                          control2: CGPoint(x: p.x + (c.x - p.x) * k, y: p.y + (c.y - p.y) * k))
        }
        path.move(to: CGPoint(x: left, y: rect.minY))
        path.addLine(to: CGPoint(x: left, y: bottom - radius))
        corner(CGPoint(x: left, y: bottom), CGPoint(x: left + radius, y: bottom))
        path.addLine(to: CGPoint(x: right - radius, y: bottom))
        // Der Streifen ist flach: Oben und unten teilen sich seine Rundungen die Höhe.
        let low = step > 0 ? min(radius, bottom - shoulder - outer) : radius
        corner(CGPoint(x: right, y: bottom), CGPoint(x: right, y: bottom - low))
        path.addLine(to: CGPoint(x: right, y: min(shoulder + outer, bottom - low)))
        corner(CGPoint(x: right, y: shoulder), CGPoint(x: right - outer, y: min(shoulder, bottom - low)))
        path.addLine(to: CGPoint(x: tab + inner, y: min(shoulder, bottom - low)))
        corner(CGPoint(x: tab, y: shoulder), CGPoint(x: tab, y: min(shoulder, bottom - low) - inner))
        path.addLine(to: CGPoint(x: tab, y: rect.minY))
        return path
    }

    private func setShape(_ rect: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for l in [fillLayer, maskLayer] { l.path = outline(rect) }
        edgeLayer.path = outline(rect, inset: 0.5)
        CATransaction.commit()
    }

    /// Bewegt die Fläche weich nach `rect`, ausgehend von dem, was gerade zu sehen ist. So lässt sich die Bewegung
    /// jederzeit umkehren, ohne zu springen.
    private func move(to rect: CGRect, duration: Double, then done: @escaping @MainActor () -> Void = {}) {
        motion += 1
        let current = motion
        let opening = expanded
        func finish() {
            guard current == motion else { return }
            content.layer?.mask = nil
            done()
        }
        // "Bewegung reduzieren" in den Systemeinstellungen gilt auch hier.
        guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            for l in [fillLayer, edgeLayer, maskLayer] { l.removeAllAnimations() }
            setShape(rect)
            content.alphaValue = opening ? 1 : 0
            badge.alphaValue = opening ? 0 : 1
            finish()
            return
        }
        let time = duration * slowdown
        let shapes = [fillLayer, edgeLayer, maskLayer]
        let from = shapes.map { $0.presentation()?.path ?? $0.path }
        let contentFrom = content.layer?.presentation()?.opacity ?? Float(content.alphaValue)
        let badgeFrom = badge.layer?.presentation()?.opacity ?? Float(badge.alphaValue)

        CATransaction.begin()
        CATransaction.setCompletionBlock { MainActor.assumeIsolated { finish() } }
        content.layer?.mask = maskLayer
        setShape(rect)
        for (shape, start) in zip(shapes, from) {
            // Die Maske war bis eben nicht in Gebrauch: Sie beginnt dort, wo die Fläche gerade ist.
            animate(shape, "path", from: shape === maskLayer ? from[0] : start, to: shape.path, duration: time, curve: Self.curve)
        }
        content.alphaValue = opening ? 1 : 0
        badge.alphaValue = opening ? 0 : 1
        // Der Inhalt erscheint, wenn schon etwas Platz da ist, und geht, bevor die Fläche klein ist.
        let ease = CAMediaTimingFunction(name: .easeOut)
        if let l = content.layer {
            animate(l, "opacity", from: contentFrom, to: Float(opening ? 1 : 0), duration: time * (opening ? 0.7 : 0.45), delay: opening ? time * 0.18 : 0, curve: ease)
        }
        if let l = badge.layer {
            animate(l, "opacity", from: badgeFrom, to: Float(opening ? 0 : 1), duration: time * (opening ? 0.3 : 0.5), delay: opening ? 0 : time * 0.35, curve: ease)
        }
        CATransaction.commit()
    }

    private func animate(_ layer: CALayer, _ key: String, from: Any?, to: Any?, duration: Double, delay: Double = 0, curve: CAMediaTimingFunction) {
        let a = CABasicAnimation(keyPath: key)
        a.fromValue = from
        a.toValue = to
        a.duration = duration
        a.beginTime = delay > 0 ? layer.convertTime(CACurrentMediaTime(), from: nil) + delay : 0
        a.fillMode = .backwards
        a.timingFunction = curve
        layer.add(a, forKey: "bewegung-\(key)")
    }

    /// Die offene Liste ist länger geworden. Kleiner wird sie nur, wenn die Projekte zuklappen.
    private func refit(shrink: Bool = false) {
        let before = shownHeight, buttons = [plus, past, gear], places = buttons.map(\.frame.origin.y), wereBelow = shownBelow
        shownBelow = buttonsBelow
        floor = shrink ? contentHeight : max(floor, contentHeight)
        shownHeight = openHeight
        if shownHeight < before { hold = bounds.height }
        onLayout?()
        sync()
        // Die Knöpfe gleiten zwischen ihren beiden Plätzen und unter der aufgeklappten Liste mit.
        if animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, wereBelow || shownBelow {
            for (button, y) in zip(buttons, places) where button.frame.origin.y != y {
                guard let l = button.layer else { continue }
                var start = l.position
                start.y += y - button.frame.origin.y
                animate(l, "position", from: start, to: l.position, duration: Self.closeTime * slowdown, curve: Self.curve)
            }
        }
        guard shownHeight != before else { return }
        move(to: openRect, duration: Self.closeTime) { [weak self] in
            guard let self, self.hold > 0 else { return }
            self.hold = 0
            self.onLayout?()
            self.sync()
        }
    }

    // MARK: Maus

    private func collapseUnlessInside(after delay: TimeInterval) {
        cancel(#selector(collapseNow))
        if expanded, !mouseInside, !staysOpen { perform(#selector(collapseNow), with: nil, afterDelay: delay) }
    }

    private func cancel(_ selector: Selector) {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: selector, object: nil)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        tracking.forEach(removeTrackingArea)
        trackedRects = activeRects
        tracking = trackedRects.map { NSTrackingArea(rect: $0, options: [.mouseEnteredAndExited, .activeAlways], owner: self) }
        tracking.forEach(addTrackingArea)
    }

    /// Wo die Maus zählt. Neben den Dreiecken, über dem Streifen mit dem Task, liegt freie Menüleiste.
    private var activeRects: [NSRect] {
        guard !windowExpanded, stripWidth > tabWidth else { return [bounds] }
        return [NSRect(x: 0, y: 0, width: tabWidth, height: geometry.barHeight - 2),
                NSRect(x: 0, y: geometry.barHeight - 2, width: restWidth, height: restHeight - geometry.barHeight + 2)]
    }

    private func isOnIsland(_ screenPoint: NSPoint) -> Bool {
        guard let window else { return false }
        let p = convert(window.convertPoint(fromScreen: screenPoint), from: nil)
        return activeRects.contains { $0.contains(p) }
    }

    override func mouseEntered(with event: NSEvent) {
        guard !ignoresHover else { return }
        mouseInside = true
        cancel(#selector(collapseNow))
        if !expanded, !asksFocus { perform(#selector(expandOnHover), with: nil, afterDelay: 0.15) }
    }

    override func mouseExited(with event: NSEvent) {
        mouseInside = false
        cancel(#selector(expandOnHover))
        // Bei offenem Eingabefeld etwas mehr Nachsicht, falls die Maus beim Griff zur Tastatur verrutscht.
        collapseUnlessInside(after: list.editing == nil ? 0.3 : 0.6)
    }

    override func mouseUp(with event: NSEvent) {
        // Klicks in der Liste wertet sie selbst aus.
        if expanded, !list.frame.contains(convert(event.locationInWindow, from: nil)) { list.finishEditing(commit: true) }
        if !expanded {
            // Erst aufklappen, dann die Frage beantworten: So geht das eine ins andere über.
            let asked = asksFocus
            expandNow()
            if asked { onFocusAnswer?() }
        } else if !list.showsLower {
            return
        } else if gearRect.insetBy(dx: -3, dy: -3).contains(convert(event.locationInWindow, from: nil)) {
            onSettings?()
        } else if pastRect.insetBy(dx: -3, dy: -3).contains(convert(event.locationInWindow, from: nil)) {
            onHistory?()
        } else if offersTopics, plusRect.insetBy(dx: -3, dy: -3).contains(convert(event.locationInWindow, from: nil)) {
            onTopic?()
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        toolMenu.append(to: menu)
        return menu
    }

    @objc private func expandOnHover() {
        // Beim Zuklappen ist das Fenster noch kurz groß. Steht die Maus danach nicht auf den Dreiecken, bleibt die Liste zu.
        if window != nil, !isOnIsland(NSEvent.mouseLocation) {
            mouseInside = false
            return
        }
        expandNow()
    }

    func expandNow() {
        cancel(#selector(expandOnHover))
        cancel(#selector(collapseNow))
        guard !expanded else { return }
        expanded = true
        windowExpanded = true
        slack = .zero
        if plan.todos.isEmpty { list.actions?.nextQuestion() }
        fillLayer.fillColor = Theme.island.cgColor
        floor = max(floor, contentHeight)
        hold = 0
        shownHeight = openHeight
        shownBelow = buttonsBelow
        onLayout?()
        sync()
        // Am Bildschirmrand liegen die Dreiecke nicht ganz links in der Liste: Die Bewegung beginnt trotzdem bei ihnen.
        if badgeX != 0, fillLayer.animation(forKey: "bewegung-path") == nil { setShape(restRect) }
        move(to: openRect, duration: Self.openTime)
    }

    /// Angefangener Text hält die Liste offen, ein leeres Eingabefeld nicht.
    @objc func collapseNow() {
        guard expanded, !list.hasUnfinishedText, !list.isDragging else { return }
        list.finishEditing(commit: false)
        cancel(#selector(collapseNow))
        expanded = false
        if asksFocus { fillLayer.fillColor = Theme.late.cgColor }
        move(to: restRect, duration: Self.closeTime) { [weak self] in
            guard let self else { return }
            self.windowExpanded = false
            self.floor = 0
            self.hold = 0
            // Beim nächsten Öffnen ist alles wieder zugeklappt.
            self.list.openSection = nil
            self.list.openSteps = []
            self.list.setLower(false)
            self.badgeX = 0
            self.setShape(self.restRect)
            self.onLayout?()
            self.sync()
        }
    }

    /// Die Insel wird abgebaut: Eingabe übernehmen, alles Ausstehende absagen.
    func shutDown() {
        list.finishEditing(commit: true)
        NSObject.cancelPreviousPerformRequests(withTarget: self)
        onLayout = nil
        motion += 1
    }

    /// Höhe der Fläche, wie sie gerade zu sehen ist, nur für Prüfungen.
    var visibleHeightForTesting: CGFloat { (fillLayer.presentation()?.path ?? fillLayer.path)?.boundingBox.height ?? 0 }

    var tabWidthForTesting: CGFloat { tabWidth }
    /// Breite, mit der die Dreiecke wirklich gezeichnet werden.
    var drawnTabForTesting: CGFloat { badge.tabWidth }

    /// Mitte des Zahnrads in Fensterkoordinaten, nur für Prüfungen.
    var gearPointForTesting: NSPoint { convert(NSPoint(x: gearRect.midX, y: gearRect.midY), to: nil) }
    var plusPointForTesting: NSPoint { convert(NSPoint(x: plusRect.midX, y: plusRect.midY), to: nil) }
    var pastPointForTesting: NSPoint { convert(NSPoint(x: pastRect.midX, y: pastRect.midY), to: nil) }
}

/// Verwaltet je Bildschirm eine Insel.
@MainActor
final class IslandController {
    private struct Entry {
        let panel: ToolPanel
        let view: IslandView
        let screen: NSScreen
    }

    private var entries: [Entry] = []
    private var neighbor = Neighbor()
    /// Rechter Rand des Nachbarn je Bildschirm, zuletzt im zugeklappten Zustand.
    private var neighborEdges: [NSScreen: CGFloat] = [:]
    weak var actions: TodoActions?

    var plan = DayPlan(day: "") {
        didSet { for e in entries { e.view.plan = plan } }
    }
    var hint: String? {
        didSet { for e in entries { e.view.hint = hint } }
    }
    var projects = Projects() {
        didSet { for e in entries { e.view.list.projects = projects } }
    }
    var past: [PastTodo] = [] {
        didSet { for e in entries { e.view.list.past = past } }
    }
    var question: String? {
        didSet { for e in entries { e.view.list.question = question } }
    }
    var asksFocus = false {
        didSet { for e in entries { e.view.asksFocus = asksFocus } }
    }
    var offersTopics = false {
        didSet { for e in entries { e.view.offersTopics = offersTopics } }
    }
    var enabled = false {
        didSet { if enabled != oldValue { rebuild() } }
    }
    var followNeighbor = false {
        didSet { neighbor.enabled = enabled && followNeighbor }
    }

    init() {
        neighbor.onChange = { [weak self] in self?.layoutAll() }
    }

    /// Nur für Prüfungen: ein anderer Nachbar.
    func setNeighborForTesting(_ bundleID: String?) {
        neighbor.enabled = false
        neighbor = Neighbor(bundleID: bundleID)
        neighbor.onChange = { [weak self] in self?.layoutAll() }
        rebuild()
    }

    /// Baut die Inseln neu auf, zum Beispiel wenn ein Monitor an- oder abgesteckt wird.
    func rebuild() {
        for e in entries {
            e.view.shutDown()
            e.panel.orderOut(nil)
        }
        entries.removeAll()
        neighborEdges.removeAll()
        neighbor.enabled = enabled && followNeighbor
        guard enabled else { return }
        neighbor.measure()
        for screen in NSScreen.screens {
            // Eine Ebene unter dem Nachbarn: Klappt dessen Liste auf, liegt sie über den Dreiecken.
            let panel = ToolPanel(level: NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue - 1),
                                  behavior: [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle])
            let view = IslandView(geometry: .of(screen))
            view.plan = plan
            view.offersTopics = offersTopics
            view.list.actions = actions
            view.toolMenu.actions = actions
            view.list.question = question
            view.list.projects = projects
            view.list.past = past
            view.onSettings = { [weak self, weak panel] in
                if let panel { self?.actions?.openSettings(below: panel.frame) }
            }
            view.onHistory = { [weak self, weak panel] in
                if let panel { self?.actions?.openHistory(near: panel.frame) }
            }
            view.onTopic = { [weak self, weak panel] in
                if let panel { self?.actions?.addTopic(near: panel.frame) }
            }
            view.onFocusAnswer = { [weak self] in self?.actions?.answerFocus() }
            view.toolMenu.onSettings = view.onSettings
            view.toolMenu.onHistory = view.onHistory
            view.toolMenu.onTopic = view.onTopic
            view.toolMenu.onQuit = { [weak self] in self?.actions?.quit() }
            if CommandLine.arguments.contains("--ohne-maus") {
                panel.ignoresMouseEvents = true
                view.ignoresHover = true
            }
            panel.contentView = view
            view.onLayout = { [weak self, weak panel, weak view] in
                if let self, let panel, let view { self.layout(panel, view, screen) }
            }
            view.asksFocus = asksFocus
            entries.append(Entry(panel: panel, view: view, screen: screen))
            layout(panel, view, screen)
        }
    }

    private func layoutAll() {
        // Eine offene Liste bleibt stehen, sonst rückte sie unter der Maus weg.
        for e in entries where !e.view.windowExpanded { layout(e.panel, e.view, e.screen) }
    }

    private func layout(_ panel: ToolPanel, _ view: IslandView, _ screen: NSScreen) {
        let size = view.preferredSize
        // Der linke Rand hängt nicht davon ab, ob Zusätze offen sind. So rückt nichts zur Seite, wenn einer dazukommt.
        let edge = IslandPlacement.neighborMaxX(windows: neighbor.frames, screen: screen.frame, last: neighborEdges[screen])
        neighborEdges[screen] = edge
        // In der zweiten Reihe steht sie, wo sie ohne Nachbarn stünde, nur eine Menüleiste tiefer.
        let below = IslandPlacement.isBelow(width: view.restWidth, screen: screen.frame, neighborMaxX: edge)
        let base = IslandPlacement.x(width: IslandView.baseWidth, screen: screen.frame, notchMaxX: view.geometry.notchMaxX,
                                     neighborMaxX: below ? nil : edge)
        let rest = min(base, screen.frame.maxX - view.restWidth)
        // Aufgeklappt bleibt der linke Rand, wo die Dreiecke standen. Nur am Bildschirmrand rückt die Liste nach links.
        let anchor = panel.isVisible && panel.frame.width >= IslandView.width ? panel.frame.minX : rest
        let x = view.windowExpanded ? min(anchor, screen.frame.maxX - size.width) : rest
        view.badgeX = view.windowExpanded ? max(0, min(rest - x, size.width - view.restWidth)) : 0
        // Eine offene Liste wechselt die Reihe nicht unter der Maus.
        let top = view.windowExpanded && panel.isVisible ? panel.frame.maxY : screen.frame.maxY - (below ? view.geometry.barHeight : 0)
        let frame = NSRect(x: x, y: top - size.height, width: size.width, height: size.height)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    /// Platz, unter dem sich die Einstellungen öffnen, wenn sie nicht von der Insel aus aufgerufen werden.
    var settingsAnchor: NSRect? { (entries.first { $0.screen == NSScreen.main } ?? entries.first)?.panel.frame }

    /// Nur für Prüfungen.
    var viewForTesting: IslandView? { entries.first?.view }
}
