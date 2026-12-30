import AppKit
import ThreeDoCore

extension NSView {
    /// Setzt den Rahmen und lässt die Ansicht weich dorthin gleiten. Gezeichnet wird dabei nichts, nur ihr Bild bewegt.
    /// Mehrere Bewegungen kurz nacheinander addieren sich, deshalb springt auch beim Umkehren nichts.
    func glide(to target: NSRect, duration: CFTimeInterval = 0.22) {
        let delta = NSPoint(x: frame.minX - target.minX, y: frame.minY - target.minY)
        frame = target
        guard delta != .zero, let layer, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let a = CABasicAnimation(keyPath: "position")
        a.isAdditive = true
        a.fromValue = delta
        a.toValue = NSPoint.zero
        a.duration = duration
        a.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(a, forKey: "gleiten-\(UUID().uuidString)")
    }

    /// Blendet die nächste Änderung des Inhalts weich über. Das übernimmt macOS, die App zeichnet nur einmal.
    func fadeNextChange(duration: CFTimeInterval = 0.4) {
        guard let layer else { return }
        let transition = CATransition()
        transition.type = .fade
        transition.duration = duration
        transition.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(transition, forKey: "weicherWechsel")
    }
}

/// Fenster, in denen sich Text eingeben lässt.
class TypingPanel: NSPanel {
    /// Nur für Prüfungen: Kein Fenster ist zu sehen, und keines nimmt Maus oder Tastatur an. So stört nichts bei der Arbeit.
    static let unseen = CommandLine.arguments.contains("--unsichtbar")

    override func orderFrontRegardless() {
        if Self.unseen { (alphaValue, ignoresMouseEvents) = (0, true) }
        super.orderFrontRegardless()
    }
    override func makeKeyAndOrderFront(_ sender: Any?) {
        if Self.unseen { orderFrontRegardless() } else { super.makeKeyAndOrderFront(sender) }
    }
    override func makeKey() { if !Self.unseen { super.makeKey() } }

    /// Die App hat keine Menüleiste, also auch kein Menü "Bearbeiten". Die üblichen Tastenkürzel gibt es deshalb hier.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let key = event.charactersIgnoringModifiers?.lowercased()
        let action: Selector? = switch (flags, key) {
        case (.command, "v"): #selector(NSText.paste(_:))
        case (.command, "c"): #selector(NSText.copy(_:))
        case (.command, "x"): #selector(NSText.cut(_:))
        case (.command, "a"): #selector(NSText.selectAll(_:))
        case (.command, "z"): Selector(("undo:"))
        case ([.command, .shift], "z"): Selector(("redo:"))
        default: nil
        }
        if let action, NSApp.sendAction(action, to: nil, from: self) { return true }
        return super.performKeyEquivalent(with: event)
    }
}

/// Fenster von Insel und Widget: randlos, holt die App nie nach vorn. Die Tastatur nimmt es nur an,
/// solange ein Todo eingegeben wird.
class ToolPanel: TypingPanel {
    var acceptsTyping = false
    /// Nur für Prüfungen: Die Widgets rechnen auch mit, wenn gerade ein anderes Fenster oder eine App im Vollbild sie verdeckt.
    static let ignoresOcclusion = CommandLine.arguments.contains("--auch-verdeckt")

    init(level: NSWindow.Level, behavior: NSWindow.CollectionBehavior) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        collectionBehavior = behavior
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovable = false
        allowsToolTipsWhenApplicationIsInactive = true
        appearance = NSAppearance(named: .darkAqua)
        // Nach allen anderen Einstellungen setzen, weil manche davon die Ebene zurückstellen.
        self.level = level
    }

    /// Nur für Prüfungen: wie oft das Fenster verschwunden ist.
    private(set) var hiddenCountForTesting = 0
    override func orderOut(_ sender: Any?) {
        hiddenCountForTesting += 1
        super.orderOut(sender)
    }

    override var canBecomeKey: Bool { acceptsTyping }
    override var canBecomeMain: Bool { false }

    /// macOS schiebt Fenster sonst unter die Menüleiste.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

extension NSView {
    /// Die Maus steht gerade auf dieser Ansicht, und kein anderes Fenster liegt darüber.
    var mouseIsOver: Bool {
        guard let window, visibleRect.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)) else { return false }
        return NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0) == window.windowNumber
    }
}

/// Kleine Teilansicht mit eigenem Bildspeicher: Ändert sich eine Zeile, wird nur sie neu gezeichnet.
class PieceView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    override func setFrameSize(_ newSize: NSSize) {
        let changed = newSize != frame.size
        super.setFrameSize(newSize)
        if changed { needsDisplay = true }
    }

    /// Mausereignisse gehen an die umgebende Ansicht.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

extension Draw {
    /// Untertodos untereinander, nur zum Lesen: im kleinen Widget, solange die Maus auf ihrem Todo steht.
    static func steps(_ steps: [Step], in rect: NSRect, row: CGFloat) {
        for (i, s) in steps.prefix(DayPlan.limit).enumerated() {
            step(s, side: i, in: NSRect(x: rect.minX, y: rect.minY + CGFloat(i) * row, width: rect.width, height: row))
        }
    }

    /// Eine Zeile davon: das Dreieck mit der Seite, für die das Untertodo steht, und sein Text.
    static func step(_ step: Step, side: Int, in line: NSRect) {
        stepMark(center: CGPoint(x: line.minX + 6, y: line.midY), side: side, done: step.done, mark: step.mark)
        text(step.title, in: NSRect(x: line.minX + 18, y: line.minY, width: line.width - 18, height: line.height), font: Theme.font(11, .medium),
             color: step.done ? Theme.textSecondary : Theme.textPrimary, struck: step.done)
    }
}

/// Die Frage über der leeren Liste, höchstens drei Zeilen.
final class QuestionView: PieceView {
    private static let font = Theme.font(13, .semibold)
    /// So breit ist die Liste in Insel und Widget mindestens.
    private static let measure: CGFloat = 304
    private(set) var height: CGFloat = 0
    var text = "" {
        didSet {
            guard text != oldValue else { return }
            height = min(QuestionView.height(of: text, width: Self.measure, font: Self.font), Draw.lineHeight(Self.font) * 3)
            fadeNextChange(duration: 0.25)
            needsDisplay = true
        }
    }

    static func height(of text: String, width: CGFloat, font: NSFont) -> CGFloat {
        ceil((text as NSString).boundingRect(with: NSSize(width: width, height: 1000), options: [.usesLineFragmentOrigin], attributes: [.font: font]).height)
    }

    override func draw(_ dirtyRect: NSRect) {
        (text as NSString).draw(with: NSRect(x: 0, y: 0, width: Self.measure, height: height), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                attributes: [.font: Self.font, .foregroundColor: Theme.textPrimary])
    }
}

/// Die Fläche hinter den ersten fünf Projekten. Sie hebt sie vom Rest der Liste ab.
final class TopPanelView: PieceView {
    override func draw(_ dirtyRect: NSRect) { Draw.roundedFill(bounds, radius: 10, color: Theme.top) }
}

/// Eine Zeile der Liste.
final class ItemView: PieceView {
    static let titleX: CGFloat = 36
    /// Untertodos sind eingerückt, ihre Zeile ist entsprechend schmaler.
    static let stepInset: CGFloat = 26
    /// Wo der Text in der Zeile beginnt.
    static func titleX(_ item: ListItem) -> CGFloat {
        switch item {
        case .step, .addStep: 28
        // Vor Projekten steht kein Zeichen: Die ersten fünf erkennt man an der Fläche, markierte am Lila.
        case .title, .project, .addProject: 12
        default: titleX
        }
    }
    static func font(_ item: ListItem) -> NSFont {
        switch item {
        case .step, .addStep: Theme.font(12)
        case .title: Theme.font(14, .semibold)
        default: Theme.font(13, .medium)
        }
    }
    /// Breite der Fläche links neben dem (x), auf der beim Überfahren das Dreieck für das erste Untertodo steht.
    static let stepWidth: CGFloat = 26
    /// Hat ein Todo des Tages oder ein Projekt noch keine Untertodos, legt das Dreieck in seiner Zeile das erste an.
    static func offersStep(_ item: ListItem?) -> Bool {
        guard Prefs.shared.showSteps else { return false }
        return switch item {
        case .todo(let todo)?: !todo.extra && !todo.done && todo.steps.isEmpty
        case .project(let project, _)?: project.steps.isEmpty
        default: false
        }
    }
    /// Platz für das Dreieck mit den Untertodos eines Projekts, links neben seinem Alter.
    static let stepsWidth: CGFloat = 18

    /// Wo in der Zeile das Dreieck mit den Untertodos steht: bei einem Todo im Kreis, bei einem Projekt rechts.
    func stepsX(_ item: ListItem) -> CGFloat {
        guard case .project(let project, _) = item else { return Self.titleX(item) / 2 }
        if hovered, !lifted { return bounds.maxX - Self.closeWidth - Self.stepWidth / 2 + 2 }
        return bounds.maxX - 12 - Draw.width(project.age(today: today), font: Theme.font(11)) - 6 - 5
    }

    /// Das Dreieck, das beim Überfahren das erste Untertodo anlegt. Gibt zurück, wie viel Platz dem Text bleibt.
    private func drawOffer(_ title: NSRect, color: NSColor = Theme.textSecondary) -> NSRect {
        guard hovered, !lifted, Self.offersStep(item) else { return title }
        let place = CGPoint(x: bounds.maxX - Self.closeWidth - Self.stepWidth / 2 + 2, y: bounds.midY)
        if stepHot { Draw.disc(center: place, diameter: 20, color: Theme.border) }
        Draw.stepMark(center: CGPoint(x: place.x, y: place.y - 1), color: stepHot ? Theme.textPrimary : color)
        return NSRect(x: title.minX, y: title.minY, width: title.width - Self.stepWidth, height: title.height)
    }
    /// Breite der Fläche am rechten Rand, auf der beim Überfahren das (x) zum Löschen steht.
    static let closeWidth: CGFloat = 34
    /// Platz für den Tag rechts neben einem Todo der Vortage.
    static var dayWidth: CGFloat { Language.current == .english ? 76 : 64 }

    /// Der laufende Tag, für das Alter der Projekte.
    var today = "" {
        didSet { if today != oldValue { needsDisplay = true } }
    }
    /// Bei einem Untertodo: das wievielte es ist, also für welche Seite des Dreiecks es steht.
    var stepSide: Int? {
        didSet { if stepSide != oldValue { needsDisplay = true } }
    }
    /// Die Zeile liegt auf der blauen Fläche. Graues braucht dort mehr Kontrast.
    var onPanel = false {
        didSet { if onPanel != oldValue { needsDisplay = true } }
    }
    private var quiet: NSColor { onPanel ? Theme.textPrimary.withAlphaComponent(0.7) : Theme.textSecondary }
    /// Während der Bewegung beim Abhaken eines Untertodos steht die Zeile noch da wie vorher, siehe `Celebration.playStep`.
    private var held: ListItem?
    /// Das Zeichen links zeigt solange die Bewegung.
    private var hidesMark = false

    func hold(_ before: ListItem, hidesMark: Bool) {
        (held, self.hidesMark) = (before, hidesMark)
        // Das Überblenden vom Abhaken käme zu früh.
        layer?.removeAnimation(forKey: "weicherWechsel")
        needsDisplay = true
    }

    func release(hidesMark: Bool = false) {
        guard held != nil || self.hidesMark != hidesMark else { return }
        // Nur der Text blendet über. Das Zeichen wechselt genau dann, wenn die Bewegung es übergibt.
        if held != nil, hidesMark { fadeNextChange(duration: 0.2) }
        (held, self.hidesMark) = (nil, hidesMark)
        needsDisplay = true
    }

    var item: ListItem? {
        didSet {
            guard item != oldValue else { return }
            (held, hidesMark) = (nil, false)
            if case .todo(let new)? = item, case .todo(let old)? = oldValue, new.id == old.id, new.done != old.done || new.mark != old.mark || new.steps != old.steps { fadeNextChange() }
            if case .project(let new, _)? = item, case .project(let old, _)? = oldValue, new.id == old.id, new.steps != old.steps { fadeNextChange() }
            if case .step(let new, _)? = item, case .step(let old, _)? = oldValue, new.id == old.id { fadeNextChange(duration: 0.25) }
            // Ein Vorschlag erscheint, verschwindet oder wird zum Todo.
            if isSuggestion(item) || isSuggestion(oldValue) { fadeNextChange() }
            if case .past(let new)? = item, case .past(let old)? = oldValue, new.todo.id == old.todo.id { fadeNextChange() }
            needsDisplay = true
        }
    }
    var hovered = false {
        didSet { if hovered != oldValue { needsDisplay = true } }
    }
    /// Die Maus steht auf dem (x).
    var closeHot = false {
        didSet { if closeHot != oldValue { needsDisplay = true } }
    }
    /// Die Maus steht auf dem Dreieck für das erste Untertodo.
    var stepHot = false {
        didSet { if stepHot != oldValue { needsDisplay = true } }
    }
    /// Die Zeile wird gerade gezogen: angehoben dargestellt und über den anderen.
    var lifted = false {
        didSet {
            guard lifted != oldValue else { return }
            layer?.zPosition = lifted ? 1 : 0
            needsDisplay = true
        }
    }
    /// Über der Zeile liegt gerade das Eingabefeld: Der Text wird nicht gezeichnet.
    var editing = false {
        didSet { if editing != oldValue { needsDisplay = true } }
    }

    private func isSuggestion(_ item: ListItem?) -> Bool {
        if case .suggestion? = item { return true }
        return false
    }

    /// Überschriften bekommen beim Überfahren keine Fläche.
    private var isTitle: Bool {
        switch item {
        case .section?, .title?: true
        default: false
        }
    }

    /// Zeichnet beim Überfahren das (x) und gibt zurück, wie viel Platz dem Text bleibt.
    private func drawClose(_ title: NSRect, color: NSColor = Theme.textSecondary) -> NSRect {
        guard hovered, !lifted else { return title }
        let close = CGPoint(x: bounds.maxX - Self.closeWidth / 2, y: bounds.midY)
        if closeHot { Draw.disc(center: close, diameter: 20, color: Theme.border) }
        Draw.symbol("xmark", in: NSRect(x: close.x - 8, y: close.y - 8, width: 16, height: 16), pointSize: 9,
                    color: closeHot ? Theme.textPrimary : color)
        return NSRect(x: title.minX, y: title.minY, width: bounds.width - Self.closeWidth - title.minX, height: title.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let item = held ?? item else { return }
        let b = bounds, titleX = Self.titleX(item)
        let mark = CGPoint(x: b.minX + titleX / 2, y: b.midY)
        let title = NSRect(x: titleX, y: 0, width: b.width - titleX - 12, height: b.height)
        if case .project(let project, _) = item, project.marked, !editing {
            if lifted { Draw.roundedFill(b, radius: 10, color: Theme.raised) }
            Draw.roundedFill(b, radius: 10, color: Theme.late.withAlphaComponent(hovered || lifted ? 0.5 : 0.36))
        } else if editing || lifted {
            Draw.roundedFill(b, radius: 10, color: Theme.raised)
        } else if hovered, !isTitle {
            Draw.roundedFill(b, radius: 10, color: Theme.hover)
        }
        if lifted {
            let edge = NSBezierPath(roundedRect: b.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10)
            Theme.border.setStroke()
            edge.stroke()
        }
        switch item {
        case .todo(let todo):
            if !hidesMark { Draw.todoMark(center: mark, done: todo.done, mark: todo.mark, steps: Slot.steps(of: todo)) }
            guard !editing else { return }
            let title = drawOffer(drawClose(title))
            Draw.text(todo.title, in: title, font: Theme.font(13, .medium),
                      color: todo.done ? Theme.textSecondary : Theme.textPrimary, struck: todo.done)
        case .step(let step, _):
            if !hidesMark { Draw.stepMark(center: mark, side: stepSide, done: step.done, mark: step.mark) }
            guard !editing else { return }
            Draw.text(step.title, in: drawClose(title, color: quiet), font: Self.font(item), color: step.done ? quiet : Theme.textPrimary, struck: step.done)
        case .addStep:
            Draw.stepMark(center: mark, color: onPanel ? quiet : Theme.faint)
            guard !editing else { return }
            Draw.text(L("New sub-to-do", "Neues Untertodo"), in: title, font: Self.font(item), color: quiet)
        case .add:
            Draw.ring(center: mark, diameter: 14.5, lineWidth: 1.5, color: Theme.free)
            guard !editing else { return }
            Draw.symbol("plus", in: NSRect(x: mark.x - 7, y: mark.y - 7, width: 14, height: 14), pointSize: 8, color: Theme.textSecondary)
            Draw.text(L("New to-do", "Neues Todo"), in: title, font: Theme.font(13), color: Theme.textSecondary)
        case .suggestion(let project):
            // Halb durchsichtig: noch kein Todo, nur die Einladung dazu.
            let alpha: CGFloat = hovered ? 0.85 : 0.5
            Draw.ring(center: mark, diameter: 14.5, lineWidth: 1.5, color: Theme.late.withAlphaComponent(editing ? 1 : alpha))
            guard !editing else { return }
            Draw.symbol("plus", in: NSRect(x: mark.x - 7, y: mark.y - 7, width: 14, height: 14), pointSize: 8, color: Theme.late.withAlphaComponent(alpha))
            Draw.text(project.title, in: title, font: Theme.font(13, .medium), color: Theme.textPrimary.withAlphaComponent(alpha))
        case .section(let section, let count, let open):
            // Wie die Überschrift "Zusatz", dazu ein Pfeil. Zugeklappt steht dahinter, wie viele es sind.
            let color = hovered ? Theme.textPrimary : Theme.textSecondary, font = Theme.font(11, .medium)
            let text = section.title + (count > 0 && !open ? " · \(count)" : "")
            Draw.text(text, in: NSRect(x: 8, y: 0, width: b.width - 16, height: b.height), font: font, color: color)
            Draw.symbol(open ? "chevron.down" : "chevron.right", in: NSRect(x: 8 + Draw.width(text, font: font) + 5, y: 0, width: 10, height: b.height), pointSize: 8, color: color)
        case .project(let project, let top):
            guard !editing else { return }
            // Beim Überfahren macht das Alter dem (x) Platz.
            let age = project.age(today: today), font = Theme.font(11), showsAge = !hovered || lifted
            // Auf der blauen und der lila Fläche braucht es mehr Kontrast.
            let side = top || project.marked ? Theme.textPrimary.withAlphaComponent(0.75) : Theme.textSecondary
            var room = drawOffer(drawClose(title, color: side), color: side)
            if showsAge {
                Draw.text(age, in: title, font: font, color: side, alignment: .right)
                room.size.width -= Draw.width(age, font: font) + 10
            }
            if !project.steps.isEmpty {
                let length: CGFloat = 8.2, x = stepsX(item)
                // Wie im Kreis eines Todos: jede Seite ein Untertodo.
                if !hidesMark { Draw.frame(Slot.sides(of: project.steps), Draw.corners(x - length / 2, b.midY + 0.4 + length * 0.866 / 3, length, true), free: side.withAlphaComponent(0.35), line: 1.2) }
                room.size.width -= showsAge ? Self.stepsWidth : Self.stepWidth
            }
            Draw.text(project.title, in: room, font: Theme.font(13), color: Theme.textPrimary)
        case .title(let text, let hint):
            guard !editing else { return }
            var room = drawClose(title)
            if let hint {
                let font = Theme.font(12, .medium)
                Draw.text(hint, in: room, font: font, color: Theme.notice, alignment: .right)
                room.size.width -= Draw.width(hint, font: font) + 10
            }
            Draw.text(text.isEmpty ? L("Untitled", "Ohne Titel") : text, in: room, font: Self.font(item), color: text.isEmpty ? Theme.textSecondary : Theme.textPrimary)
        case .peek:
            Draw.symbol("chevron.compact.down", in: b, pointSize: 13, color: hovered ? Theme.textPrimary : Theme.textSecondary)
        case .line:
            // Nur Abstand: Die Trennung zeigt die Fläche hinter den ersten fünf.
            break
        case .all(let count, let shown):
            let text = shown ? L("Show fewer", "Weniger zeigen") : L("Show all \(count)", "Alle \(count) zeigen"), font = Theme.font(11, .medium), color = hovered ? Theme.textPrimary : Theme.open
            Draw.symbol(shown ? "chevron.up" : "chevron.down", in: NSRect(x: mark.x - 7, y: mark.y - 7, width: 14, height: 14), pointSize: 8, color: color)
            Draw.text(text, in: title, font: font, color: color)
        case .addProject(let above, let below):
            // Das Eingabefeld beginnt genau dort, wo das Zeichen steht.
            guard !editing else { return }
            // Das Zeichen genügt, die ganze Zeile lässt sich anklicken.
            Draw.symbol("plus", in: NSRect(x: titleX - 2, y: mark.y - 7, width: 14, height: 14), pointSize: 8, color: Theme.textSecondary)
            let more = [above > 0 ? "↑ \(above)" : nil, below > 0 ? "↓ \(below)" : nil].compactMap { $0 }.joined(separator: "   ")
            if !more.isEmpty { Draw.text(more, in: title, font: Theme.font(11), color: Theme.textSecondary, alignment: .right) }
        case .past(let past):
            Draw.todoMark(center: mark, done: past.todo.done, color: Theme.late)
            Draw.text(past.todo.title, in: NSRect(x: title.minX, y: 0, width: title.width - Self.dayWidth, height: b.height), font: Theme.font(13),
                      color: past.todo.done ? Theme.textSecondary : Theme.textPrimary, struck: past.todo.done)
            Draw.text(Days.brief(past.day), in: title, font: Theme.font(11), color: Theme.textSecondary, alignment: .right)
        case .week(let text):
            let font = Theme.font(10, .medium), x = 8 + Draw.width(text, font: font) + 8
            Draw.text(text, in: NSRect(x: 8, y: 0, width: b.width - 16, height: b.height), font: font, color: Theme.textSecondary)
            Theme.border.setFill()
            NSRect(x: x, y: b.midY.rounded(), width: b.width - 12 - x, height: 1).fill()
        case .more(let above, let below):
            let more = [above > 0 ? "↑ \(above)" : nil, below > 0 ? "↓ \(below)" : nil].compactMap { $0 }.joined(separator: "   ")
            Draw.text(more, in: title, font: Theme.font(11), color: Theme.textSecondary, alignment: .right)
        case .free:
            Draw.ring(center: mark, diameter: 14.5, lineWidth: 1.5, color: Theme.free)
        case .heading(let text):
            Draw.text(text, in: NSRect(x: 8, y: 0, width: b.width - 16, height: b.height), font: Theme.font(11, .medium), color: Theme.textSecondary)
        }
    }
}

/// Eine Textzeile mit linkem und rechtem Teil, zum Beispiel "ThreeDo" und ein Hinweis.
final class TextStripView: PieceView {
    struct Part: Equatable {
        var text: String
        var weight: NSFont.Weight = .regular
        var color: NSColor
    }

    var left: Part? { didSet { if left != oldValue { needsDisplay = true } } }
    var right: Part? { didSet { if right != oldValue { needsDisplay = true } } }

    override func draw(_ dirtyRect: NSRect) {
        var leftWidth = bounds.width
        if let right, !right.text.isEmpty {
            let font = Theme.font(12, right.weight)
            Draw.text(right.text, in: bounds, font: font, color: right.color, alignment: .right)
            leftWidth -= Draw.width(right.text, font: font) + 10
        }
        if let left {
            Draw.text(left.text, in: NSRect(x: 0, y: 0, width: leftWidth, height: bounds.height),
                      font: Theme.font(12, left.weight), color: left.color)
        }
    }
}
