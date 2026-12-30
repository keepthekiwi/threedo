import AppKit
import ServiceManagement
import ThreeDoCore

/// Fenster der Einstellungen. Nimmt den Tastaturfokus an, damit Esc es schließt.
final class SettingsPanel: TypingPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { close() }
}

/// Hintergrund: dunkle, abgerundete Fläche mit Trennlinien. An freien Stellen und Beschriftungen lässt sie sich ziehen.
class SettingsBackground: NSView {
    var dividers: [NSRect] = []
    /// Hinterlegte Eingabefelder.
    var fields: [NSRect] = []
    private var dragStart: (mouse: NSPoint, origin: NSPoint)?

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return (hit as? NSTextField)?.isEditable == false ? self : hit
    }

    override func mouseDown(with event: NSEvent) {
        dragStart = window.map { (NSEvent.mouseLocation, $0.frame.origin) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let dragStart else { return }
        let now = NSEvent.mouseLocation
        window?.setFrameOrigin(NSPoint(x: round(dragStart.origin.x + now.x - dragStart.mouse.x), y: round(dragStart.origin.y + now.y - dragStart.mouse.y)))
    }

    /// Nur Träger für andere Ansichten, ohne eigene Fläche.
    var isPlain = false

    override func draw(_ dirtyRect: NSRect) {
        guard !isPlain else { return }
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 16, yRadius: 16)
        Theme.surface.setFill()
        shape.fill()
        Theme.border.setStroke()
        shape.lineWidth = 1
        shape.stroke()
        for r in fields { Draw.roundedFill(r, radius: 7, color: Theme.raised) }
        Theme.border.setFill()
        dividers.forEach { $0.fill() }
    }
}

/// Die Fragen untereinander, rechts beim Überfahren ein (x) zum Entfernen.
final class QuestionListView: NSView, NSViewToolTipOwner {
    /// Besitzer der Hinweise ist die Ansicht selbst, denn macOS hält ihn nicht fest.
    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
        questions.indices.first { rect($0).contains(point) }.map { questions[$0] } ?? ""
    }
    static let rowHeight: CGFloat = 24
    var questions: [String] = [] {
        didSet {
            guard questions != oldValue || frame.height == 0 else { return }
            hovered = nil
            setFrameSize(NSSize(width: frame.width, height: max(Self.rowHeight, CGFloat(questions.count) * Self.rowHeight)))
            removeAllToolTips()
            for (i, q) in questions.enumerated() where Draw.width(q, font: Self.font) > frame.width - 46 {
                addToolTip(rect(i), owner: self, userData: nil)
            }
            needsDisplay = true
        }
    }
    var onRemove: ((String) -> Void)?
    private static let font = Theme.font(12)
    private var hovered: Int? { didSet { if hovered != oldValue { needsDisplay = true } } }
    private var pressed: Int?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func rect(_ i: Int) -> NSRect { NSRect(x: 0, y: CGFloat(i) * Self.rowHeight, width: frame.width, height: Self.rowHeight) }
    private func close(_ i: Int) -> NSRect { NSRect(x: frame.width - 30, y: rect(i).minY, width: 24, height: Self.rowHeight) }
    private func row(_ event: NSEvent) -> Int? {
        let p = convert(event.locationInWindow, from: nil)
        return questions.indices.first { rect($0).contains(p) }
    }
    private func onClose(_ event: NSEvent) -> Int? {
        row(event).flatMap { close($0).contains(convert(event.locationInWindow, from: nil)) ? $0 : nil }
    }

    func scrollToEnd() { scrollToVisible(rect(questions.count - 1)) }

    override func mouseMoved(with event: NSEvent) { hovered = row(event) }
    override func mouseExited(with event: NSEvent) { hovered = nil }
    override func mouseDown(with event: NSEvent) { pressed = onClose(event) }
    override func mouseDragged(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        // Der zweite Klick eines Doppelklicks träfe schon die nächste Frage.
        if let pressed, event.clickCount < 2, onClose(event) == pressed { onRemove?(questions[pressed]) }
        pressed = nil
    }

    override func draw(_ dirtyRect: NSRect) {
        if questions.isEmpty { Draw.text(L("No questions", "Keine Fragen"), in: NSRect(x: 8, y: 0, width: 200, height: Self.rowHeight), font: Self.font, color: Theme.faint) }
        for (i, q) in questions.enumerated() {
            let r = rect(i)
            if hovered == i {
                Draw.roundedFill(r, radius: 6, color: Theme.hover)
                Draw.symbol("xmark", in: close(i), pointSize: 9, color: Theme.textPrimary)
            }
            Draw.text(q, in: NSRect(x: 8, y: r.minY, width: r.width - (hovered == i ? 42 : 14), height: r.height), font: Self.font, color: Theme.textPrimary)
        }
    }
}

private extension SoundProfile {
    var name: String {
        switch self {
        case .updraft: L("Updraft", "Aufwind")
        case .glow: L("Glow", "Leuchten")
        case .shimmer: L("Shimmer", "Schimmer")
        case .wave: L("Wave", "Welle")
        case .pulse: L("Pulse", "Puls")
        }
    }
}

@MainActor
final class SettingsController: NSObject, NSWindowDelegate, NSTextFieldDelegate {
    private enum Option: Int { case island = 1, widget, follow, login, focus, triangles, projects, steps, topics, sound }

    private var panel: SettingsPanel?
    private var switches: [Option: NSSwitch] = [:]
    private var closesOnResignKey = true
    /// Minuten: erste Prüfung von und bis, nach dem Klick von und bis.
    private var minutes: [NSTextField] = []
    private var questionList: QuestionListView?
    private var languageChoice: ChoiceView?
    private var soundChoice: ChoiceView?
    private var newQuestion: NSTextField?
    private(set) var focusDemo: FocusDemo?
    private(set) var projectDemo: ProjectDemo?
    /// Eine andere Sprache ist gewählt.
    var onLanguage: (() -> Void)?
    /// Die Fragen haben sich geändert.
    var onQuestions: (() -> Void)?
    var onChange: (() -> Void)?
    /// Schalter oder Zeiten der Frage "Fokus?" haben sich geändert.
    var onFocusChange: (() -> Void)?
    var onQuit: (() -> Void)?
    /// Alle Themen, für die Schalter ihrer Widgets.
    var topics: () -> Topics = { Topics() }
    weak var actions: TodoActions? { didSet { trash.actions = actions } }
    private let trash = TrashMenu()
    private var trashButton: NSButton?
    /// Je Thema ein Schalter, dazu seine Beschriftung.
    private var topicSwitches: [(id: String, toggle: NSSwitch, label: NSTextField)] = []

    /// Zwei Spalten nebeneinander, damit das Fenster auch auf einen kleinen Bildschirm passt.
    private static let column: CGFloat = 340

    /// Schließt das Fenster und übernimmt dabei eine angefangene Eingabe.
    func close() { panel?.close() }

    var isOpen: Bool { panel?.isVisible ?? false }

    func toggle(below tool: NSRect) {
        if isOpen { panel?.close() } else { open(below: tool) }
    }

    /// `makeKey: false` ist nur für Prüfungen da: Das Fenster nimmt dann niemandem die Tastatur weg.
    func open(below tool: NSRect, makeKey: Bool = true) {
        let panel = self.panel ?? build()
        self.panel = panel
        closesOnResignKey = makeKey
        sync()
        guard let screen = NSScreen.screens.first(where: { $0.frame.intersects(tool) }) ?? NSScreen.main else { return }
        panel.setFrame(SettingsPlacement.frame(tool: tool, size: panel.frame.size, area: screen.visibleFrame.insetBy(dx: 8, dy: 8)), display: true)
        if makeKey {
            panel.makeKeyAndOrderFront(nil)
            // Sonst stünde der Cursor gleich im ersten Zahlenfeld.
            panel.makeFirstResponder(nil)
        } else { panel.orderFrontRegardless() }
    }

    private func build() -> SettingsPanel {
        let bg = SettingsBackground(frame: .zero)
        /// Linker Rand der Spalte und die Höhe, bis zu der sie gefüllt ist.
        var x: CGFloat = 0, y: CGFloat = 14

        func label(_ text: String, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor, at y: CGFloat) {
            let field = NSTextField(labelWithString: text)
            field.font = Theme.font(size, weight)
            field.textColor = color
            field.sizeToFit()
            field.setFrameOrigin(NSPoint(x: x + 16, y: y))
            bg.addSubview(field)
        }
        func group(_ title: String) {
            label(title, size: 11, weight: .medium, color: Theme.textSecondary, at: y)
            y += 20
        }
        func row(_ title: String, sub: String? = nil, _ option: Option) {
            label(title, size: 13, weight: .medium, color: Theme.textPrimary, at: y)
            if let sub { label(sub, size: 11, color: Theme.textSecondary, at: y + 18) }
            let sw = NSSwitch()
            sw.tag = option.rawValue
            sw.target = self
            sw.action = #selector(switched(_:))
            sw.setAccessibilityLabel(title)
            sw.sizeToFit()
            sw.setFrameOrigin(NSPoint(x: x + Self.column - 16 - sw.frame.width, y: round(y + (sub == nil ? 9 : 17) - sw.frame.height / 2)))
            bg.addSubview(sw)
            switches[option] = sw
            y += sub == nil ? 32 : 44
        }
        func divider() {
            bg.dividers.append(NSRect(x: x + 16, y: y + 2, width: Self.column - 32, height: 1))
            y += 16
        }

        label(L("Settings", "Einstellungen"), size: 14, weight: .semibold, color: Theme.textPrimary, at: y)
        y = 44
        group(L("Display", "Anzeige"))
        row(L("Notch island", "Notch-Insel"), sub: L("Three triangles for your to-dos at the top edge", "Drei Dreiecke für deine Todos am oberen Rand"), .island)
        if let name = Neighbor.name {
            row(L("Next to \(name)", "Neben \(name)"), sub: L("Stay to its right and move with it", "Rechts daneben bleiben und mitrücken"), .follow)
        }
        row(L("Desktop widget", "Desktop-Widget"), sub: L("Your to-dos on the desktop", "Deine Todos auf dem Schreibtisch"), .widget)
        row(L("Triangles widget", "Dreiecke-Widget"), sub: L("Your week, month or year at a glance", "Woche, Monat oder Jahr auf einen Blick"), .triangles)
        row(L("Topic widgets", "Themen-Widgets"), sub: L("Up to three, with the (+) next to the gear", "Bis zu drei, mit (+) neben dem Zahnrad"), .topics)
        addTopicSwitches(to: bg, x: x, y: &y)
        row(L("Sub-to-dos", "Untertodos"), sub: L("Up to three small steps per to-do and project", "Bis zu drei kleine Schritte je Todo und Projekt"), .steps)
        divider()
        group(L("Focus", "Fokus"))
        let demo = FocusDemo(frame: NSRect(x: x + 16, y: y + 2, width: Self.column - 32, height: FocusDemo.height))
        bg.addSubview(demo)
        focusDemo = demo
        y += FocusDemo.height + 14
        row(L("Ask “Focus?”", "„Fokus?“ einblenden"), sub: L("When nothing has been checked off for a while", "Wenn länger nichts abgehakt wurde"), .focus)
        minutes = []
        for title in [L("First check after", "Erste Prüfung nach"), L("After you click it", "Nach dem Klick")] {
            label(title, size: 13, color: Theme.textPrimary, at: y + 3)
            for (left, text) in [(CGFloat(226), L("to", "bis")), (294, L("min", "Min."))] {
                label(text, size: 12, color: Theme.textSecondary, at: y + 4)
                bg.subviews.last?.setFrameOrigin(NSPoint(x: x + left, y: y + 4))
            }
            for left in [CGFloat(182), 250] {
                let field = NSTextField(string: "")
                field.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
                field.alignment = .center
                field.isBordered = false
                field.drawsBackground = true
                field.backgroundColor = Theme.raised
                field.textColor = Theme.textPrimary
                field.focusRingType = .none
                field.wantsLayer = true
                field.layer?.cornerRadius = 5
                field.setAccessibilityLabel(L("\(title), minutes", "\(title), Minuten"))
                field.delegate = self
                field.frame = NSRect(x: x + left, y: y + 3, width: 38, height: 18)
                bg.addSubview(field)
                minutes.append(field)
            }
            y += 28
        }
        y += 6
        let leftBottom = y + 6

        // Rechte Spalte.
        (x, y) = (Self.column, 44)
        group(ListItem.Section.projects.title)
        let projectDemo = ProjectDemo(frame: NSRect(x: x + 16, y: y + 2, width: Self.column - 32, height: ProjectDemo.height))
        bg.addSubview(projectDemo)
        self.projectDemo = projectDemo
        y += ProjectDemo.height + 14
        row(L("Mark projects", "Projekte markieren"), sub: L("Purple, on top, and suggested as a to-do", "Lila, ganz oben und als Todo vorgeschlagen"), .projects)
        divider()
        group(L("Questions above the empty list", "Fragen über der leeren Liste"))
        let questions = QuestionListView(frame: NSRect(x: 0, y: 0, width: Self.column - 24, height: 0))
        questions.onRemove = { [weak self] text in
            Prefs.shared.questions.removeAll { $0 == text }
            self?.sync()
            self?.onQuestions?()
        }
        let scroll = NSScrollView(frame: NSRect(x: x + 8, y: y, width: Self.column - 16, height: 24 * 4.5))
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.borderType = .noBorder
        scroll.documentView = questions
        bg.addSubview(scroll)
        questionList = questions
        y += scroll.frame.height + 6
        let add = NSTextField(string: "")
        add.placeholderString = L("New question, press Return to add", "Neue Frage, Return fügt sie hinzu")
        add.font = Theme.font(12)
        add.isBordered = false
        add.drawsBackground = false
        add.textColor = Theme.textPrimary
        add.focusRingType = .none
        add.usesSingleLineMode = true
        add.cell?.isScrollable = true
        add.delegate = self
        add.frame = NSRect(x: x + 22, y: y + 6, width: Self.column - 44, height: 16)
        bg.fields.append(NSRect(x: x + 16, y: y, width: Self.column - 32, height: 28))
        bg.addSubview(add)
        newQuestion = add
        y += 38
        divider()
        group(L("Sound", "Ton"))
        row(L("When checking off", "Beim Abhaken"), sub: L("With a finale once all three are done", "Mit Finale, wenn alle drei geschafft sind"), .sound)
        let sounds = ChoiceView(labels: SoundProfile.allCases.map(\.name), gap: 0)
        sounds.frame = NSRect(x: x + 16, y: y, width: Self.column - 32, height: 24)
        sounds.onPick = { [weak self] in self?.pick(SoundProfile.allCases[$0]) }
        bg.addSubview(sounds)
        soundChoice = sounds
        y += 34
        divider()
        group(L("General", "Allgemein"))
        // Beide Wörter, damit jeder die Zeile findet.
        label("Language / Sprache", size: 13, weight: .medium, color: Theme.textPrimary, at: y)
        let languages = ChoiceView(labels: Language.allCases.map(\.name), gap: 0)
        languages.frame = NSRect(x: x + Self.column - 16 - 148, y: y - 3, width: 148, height: 24)
        languages.selected = Language.allCases.firstIndex(of: Language.current) ?? 0
        languages.onPick = { [weak self] in self?.pick(Language.allCases[$0]) }
        bg.addSubview(languages)
        languageChoice = languages
        y += 32
        label(L("Recently deleted", "Zuletzt gelöscht"), size: 13, weight: .medium, color: Theme.textPrimary, at: y)
        let restore = NSButton(title: "", target: self, action: #selector(restoreClicked(_:)))
        restore.isBordered = false
        restore.attributedTitle = NSAttributedString(string: L("Restore…", "Wiederherstellen …"), attributes: [.font: Theme.font(12, .medium), .foregroundColor: Theme.open])
        restore.sizeToFit()
        restore.setFrameOrigin(NSPoint(x: x + Self.column - 16 - restore.frame.width, y: y))
        bg.addSubview(restore)
        trashButton = restore
        y += 32
        row(L("Start at login", "Beim Anmelden starten"), .login)
        y = max(y, leftBottom - 32)
        let quit = NSButton(title: "", target: self, action: #selector(quitClicked))
        quit.isBordered = false
        quit.attributedTitle = NSAttributedString(string: L("Quit", "Beenden"), attributes: [.font: Theme.font(12, .medium), .foregroundColor: Theme.open])
        quit.sizeToFit()
        quit.setFrameOrigin(NSPoint(x: 2 * Self.column - 16 - quit.frame.width, y: y - 1))
        bg.addSubview(quit)
        y += 32

        let panel = SettingsPanel(contentRect: NSRect(x: 0, y: 0, width: 2 * Self.column, height: y),
                                  styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.delegate = self
        panel.contentView = bg
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        return panel
    }

    private static let topicRow: CGFloat = 28

    /// Unter den Themen-Widgets je ein Schalter pro Thema, eingerückt. Mehr als drei gibt es nur aus einer älteren Fassung, dann rollt die Liste.
    private func addTopicSwitches(to bg: NSView, x: CGFloat, y: inout CGFloat) {
        topicSwitches = []
        let all = topics().items
        guard !all.isEmpty else { return }
        let width = Self.column - 32, rows = SettingsBackground(frame: NSRect(x: 0, y: 0, width: width, height: CGFloat(all.count) * Self.topicRow))
        for (i, topic) in all.enumerated() {
            let top = CGFloat(i) * Self.topicRow, name = topic.title.isEmpty ? L("Untitled", "Ohne Titel") : topic.title
            let field = NSTextField(labelWithString: name), toggle = NSSwitch()
            field.font = Theme.font(12)
            field.lineBreakMode = .byTruncatingTail
            field.frame = NSRect(x: 14, y: top + 6, width: width - 70, height: 16)
            toggle.controlSize = .small
            toggle.tag = i
            toggle.target = self
            toggle.action = #selector(topicSwitched(_:))
            toggle.setAccessibilityLabel(name)
            toggle.sizeToFit()
            toggle.setFrameOrigin(NSPoint(x: width + 2 - toggle.frame.width, y: round(top + (Self.topicRow - toggle.frame.height) / 2)))
            rows.addSubview(field)
            rows.addSubview(toggle)
            topicSwitches.append((topic.id, toggle, field))
        }
        rows.isPlain = true
        let height = min(CGFloat(all.count), CGFloat(Topics.limit) + 0.5) * Self.topicRow
        if all.count > Topics.limit {
            let scroll = NSScrollView(frame: NSRect(x: x + 16, y: y - 4, width: width, height: height))
            scroll.drawsBackground = false
            scroll.hasVerticalScroller = true
            scroll.autohidesScrollers = true
            scroll.scrollerStyle = .overlay
            scroll.borderType = .noBorder
            scroll.documentView = rows
            bg.addSubview(scroll)
        } else {
            rows.setFrameOrigin(NSPoint(x: x + 16, y: y - 4))
            bg.addSubview(rows)
        }
        y += height + 6
    }

    @objc private func topicSwitched(_ sender: NSSwitch) {
        guard topicSwitches.indices.contains(sender.tag) else { return }
        let id = topicSwitches[sender.tag].id, prefs = Prefs.shared
        if sender.state == .off { prefs.hiddenTopics.insert(id) } else if topics().shown(hiding: prefs.hiddenTopics).items.count < Topics.limit { prefs.hiddenTopics.remove(id) }
        sync()
        onChange?()
    }

    @objc private func restoreClicked(_ sender: NSButton) {
        trash.build()?.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY + 4), in: sender)
        sync()
    }

    /// Nach dem Klick, denn das Fenster wird dabei neu aufgebaut. Die obere Ecke bleibt, wo sie ist.
    private func pick(_ language: Language) {
        guard language != Language.current else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard let old = self.panel, language != Language.current else { return }
                old.makeFirstResponder(nil)
                let prefs = Prefs.shared
                prefs.language = language
                prefs.questions = Questions.translated(prefs.questions, to: language)
                Language.chosen = language
                self.onLanguage?()
                old.delegate = nil
                old.orderOut(nil)
                old.contentView = nil
                let new = self.build()
                self.panel = new
                self.sync()
                new.setFrameTopLeftPoint(NSPoint(x: old.frame.minX, y: old.frame.maxY))
                if self.closesOnResignKey {
                    new.makeKeyAndOrderFront(nil)
                    new.makeFirstResponder(nil)
                } else { new.orderFrontRegardless() }
            }
        }
    }

    /// Jeder Klick spielt den Klang vor, auch auf den schon gewählten.
    private func pick(_ profile: SoundProfile) {
        guard Prefs.shared.soundOn else { return }
        Prefs.shared.soundProfile = profile
        sync()
        SoundPlayer.shared.play(.preview(Celebration.finale))
        SoundPlayer.shared.prepare()
    }

    private func sync() {
        let prefs = Prefs.shared
        switches[.sound]?.state = prefs.soundOn ? .on : .off
        soundChoice?.selected = SoundProfile.allCases.firstIndex(of: prefs.soundProfile) ?? 0
        soundChoice?.alphaValue = prefs.soundOn ? 1 : 0.4
        switches[.island]?.state = prefs.showIsland ? .on : .off
        switches[.widget]?.state = prefs.showWidget ? .on : .off
        switches[.triangles]?.state = prefs.showTriangles ? .on : .off
        switches[.follow]?.state = prefs.followNeighbor ? .on : .off
        switches[.projects]?.state = prefs.markProjects ? .on : .off
        switches[.steps]?.state = prefs.showSteps ? .on : .off
        switches[.topics]?.state = prefs.showTopics ? .on : .off
        let shown = topics().shown(hiding: prefs.hiddenTopics)
        for (id, toggle, label) in topicSwitches {
            let on = shown.contains(id)
            toggle.state = on ? .on : .off
            toggle.isEnabled = prefs.showTopics && (on || shown.items.count < Topics.limit)
            label.textColor = prefs.showTopics ? Theme.textPrimary : Theme.textSecondary
        }
        let hasDeleted = actions?.deleted.isEmpty == false
        trashButton?.isEnabled = hasDeleted
        trashButton?.alphaValue = hasDeleted ? 1 : 0.4
        switches[.focus]?.state = prefs.focusOn ? .on : .off
        let times = [prefs.focusFirst, prefs.focusAgain].flatMap { [$0.lowerBound, $0.upperBound] }
        for (field, value) in zip(minutes, times) {
            field.stringValue = "\(value)"
            field.isEnabled = prefs.focusOn
        }
        questionList?.questions = prefs.questions
        switches[.login]?.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func switched(_ sender: NSSwitch) {
        guard let option = Option(rawValue: sender.tag) else { return }
        let on = sender.state == .on
        let prefs = Prefs.shared
        switch option {
        case .island:
            prefs.showIsland = on
            // Mindestens eine Anzeige bleibt immer an.
            if !on, !prefs.showWidget { prefs.showWidget = true }
        case .widget:
            prefs.showWidget = on
            if !on, !prefs.showIsland { prefs.showIsland = true }
        case .triangles:
            prefs.showTriangles = on
        case .follow:
            prefs.followNeighbor = on
        case .projects:
            prefs.markProjects = on
        case .steps:
            prefs.showSteps = on
        case .topics:
            prefs.showTopics = on
        case .sound:
            prefs.soundOn = on
            if on { SoundPlayer.shared.tick(.todo) } else {
                SoundPlayer.shared.stop()
                SoundPlayer.shared.prepare()
            }
        case .focus:
            prefs.focusOn = on
            onFocusChange?()
        case .login:
            do {
                if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSSound.beep()
            }
        }
        sync()
        if ![.login, .focus, .sound].contains(option) { onChange?() }
    }

    /// Übernimmt eine Zeit mit Return, Tab oder Klick daneben. Unlesbares fällt auf den alten Wert zurück.
    func controlTextDidEndEditing(_ obj: Notification) {
        if let newQuestion, obj.object as? NSTextField === newQuestion {
            let prefs = Prefs.shared, after = Questions.adding(newQuestion.stringValue, to: prefs.questions)
            newQuestion.stringValue = ""
            guard after != prefs.questions else { return }
            prefs.questions = after
            sync()
            questionList?.scrollToEnd()
            onQuestions?()
            return
        }
        guard minutes.count == 4 else { return }
        let prefs = Prefs.shared, before = [prefs.focusFirst, prefs.focusAgain]
        func range(_ i: Int, _ old: ClosedRange<Int>) -> ClosedRange<Int> {
            func value(_ field: NSTextField) -> Int? { Int(field.stringValue.trimmingCharacters(in: .whitespaces)) }
            return FocusWatch.range(value(minutes[i]) ?? old.lowerBound, value(minutes[i + 1]) ?? old.upperBound)
        }
        let after = [range(0, before[0]), range(2, before[1])]
        guard after != before else { return sync() }
        prefs.focusFirst = after[0]
        prefs.focusAgain = after[1]
        sync()
        onFocusChange?()
    }

    /// Esc verwirft zuerst die Eingabe. Erst das nächste Esc schließt das Fenster.
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(NSResponder.cancelOperation(_:)) else { return false }
        control.abortEditing()
        if control === newQuestion { newQuestion?.stringValue = "" }
        sync()
        panel?.makeFirstResponder(nil)
        return true
    }

    @objc private func quitClicked() { onQuit?() }

    /// Geschlossen wird das Fenster ganz abgebaut, damit es keinen Speicher belegt. Erst im nächsten Durchlauf,
    /// denn das Schließen kann aus einem seiner Knöpfe kommen.
    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? SettingsPanel else { return }
        // Die Hörprobe dauert ein paar Sekunden und soll das Fenster nicht überleben.
        SoundPlayer.shared.stopPreview()
        // Eine angefangene Eingabe übernehmen.
        closing.makeFirstResponder(nil)
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard self.panel === closing, !closing.isVisible else { return }
                self.switches = [:]
                self.topicSwitches = []
                self.trashButton = nil
                self.minutes = []
                self.questionList = nil
                self.languageChoice = nil
                self.soundChoice = nil
                self.newQuestion = nil
                self.focusDemo = nil
                self.projectDemo = nil
                closing.delegate = nil
                closing.contentView = nil
                self.panel = nil
            }
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        if closesOnResignKey { panel?.close() }
    }

    /// Nur für Prüfungen.
    var viewForTesting: NSView? { panel?.contentView }
    var topicSwitchesForTesting: [NSSwitch] { topicSwitches.map(\.toggle) }
    var minutesForTesting: [NSTextField] { minutes }
    var newQuestionForTesting: NSTextField? { newQuestion }
    var languageForTesting: ChoiceView? { languageChoice }
    var soundForTesting: (choice: ChoiceView?, toggle: NSSwitch?) { (soundChoice, switches[.sound]) }
    var questionListForTesting: QuestionListView? { questionList }
}
