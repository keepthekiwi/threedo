import AppKit
import ThreeDoCore

/// Grundlage der Erklärungen in den Einstellungen: eine Maus, deren Tasten beim Klick aufleuchten, und ein Ablauf in
/// Schritten. Er wiederholt sich, solange das Fenster offen ist.
class ClickDemo: PieceView {
    static let mouse = NSRect(x: 16, y: 18, width: 20, height: 30)

    /// Bisherige Schritte. Null ist der Anfang vor dem ersten Klick.
    private(set) var clicks = 0
    /// So viele Schritte hat ein Durchlauf.
    var steps: Int { 3 }
    private var timer: Timer?
    private let button = CAShapeLayer()
    private let ripple = CAShapeLayer()

    init(frame frameRect: NSRect, label: String) {
        super.init(frame: frameRect)
        ripple.path = CGPath(ellipseIn: CGRect(x: -8, y: -8, width: 16, height: 16), transform: nil)
        ripple.fillColor = nil
        ripple.strokeColor = Theme.late.cgColor
        ripple.lineWidth = 1.5
        button.fillColor = Theme.late.cgColor
        for l in [button, ripple] {
            l.opacity = 0
            l.zPosition = 2
            layer?.addSublayer(l)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(label)
    }

    required init?(coder: NSCoder) { nil }

    /// Läuft nur in einem Fenster. Ohne Fenster steht auch der Zeitgeber still.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        timer?.invalidate()
        timer = nil
        guard window != nil else { return }
        let t = Timer(timeInterval: 2.2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.step() } }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    var isRunningForTesting: Bool { timer != nil }

    func step() {
        clicks = clicks % steps + 1
        fadeNextChange(duration: 0.35)
        needsDisplay = true
    }

    /// Eine Maustaste leuchtet kurz auf, und um die angeklickte Stelle läuft ein Ring.
    func showClick(at point: CGPoint, right: Bool = true) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let m = Self.mouse, path = CGMutablePath()
        path.move(to: CGPoint(x: 1.5, y: m.minY + 2.5))
        path.addArc(tangent1End: CGPoint(x: m.width / 2 - 2.5, y: m.minY + 2.5), tangent2End: CGPoint(x: m.width / 2 - 2.5, y: m.minY + 12), radius: 7)
        path.addLine(to: CGPoint(x: m.width / 2 - 2.5, y: m.minY + 12))
        path.addLine(to: CGPoint(x: 1.5, y: m.minY + 12))
        path.closeSubpath()
        var side = CGAffineTransform(translationX: m.midX, y: 0).scaledBy(x: right ? 1 : -1, y: 1)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        button.path = path.copy(using: &side)
        ripple.position = point
        CATransaction.commit()
        pulse(button, "opacity", [0, 1, 1, 0], 0.5)
        pulse(ripple, "opacity", [0.9, 0], 0.7)
        pulse(ripple, "transform.scale", [1, 2.4], 0.7)
    }

    private func pulse(_ layer: CALayer, _ key: String, _ values: [CGFloat], _ duration: Double) {
        let a = CAKeyframeAnimation(keyPath: key)
        a.values = values
        a.duration = duration
        layer.add(a, forKey: key)
    }

    /// Hintergrund, Maus und der Satz darunter.
    func drawFrame(_ caption: String) {
        let m = Self.mouse
        Draw.roundedFill(bounds, radius: 10, color: Theme.raised)
        let body = NSBezierPath(roundedRect: m, xRadius: 10, yRadius: 10)
        body.lineWidth = 1.5
        body.move(to: NSPoint(x: m.midX, y: m.minY))
        body.line(to: NSPoint(x: m.midX, y: m.minY + 13))
        Theme.textSecondary.setStroke()
        body.stroke()
        Draw.text(caption, in: NSRect(x: 12, y: bounds.maxY - 27, width: bounds.width - 24, height: 18), font: Theme.font(11), color: Theme.textSecondary, alignment: .center)
    }
}

/// Erklärt den Rechtsklick auf den Kreis: links Maus und Todo, rechts die geschlossene Insel.
/// Schritte: 1 lila, 2 angeheftet, 3 wieder aus.
final class FocusDemo: ClickDemo {
    static let height: CGFloat = 96
    private static let mark = CGPoint(x: 58, y: 33)

    init(frame frameRect: NSRect) {
        super.init(frame: frameRect, label: L("Right-click the circle of a to-do: once turns it purple, twice pins it below the triangles, three times turns it off",
                                              "Rechtsklick auf den Kreis eines Todos: einmal lila, zweimal steht das Todo unter den Dreiecken, dreimal wieder aus"))
    }

    required init?(coder: NSCoder) { nil }

    override func step() {
        super.step()
        showClick(at: Self.mark)
    }

    private var plan: DayPlan {
        var p = DayPlan(day: "", todos: ["1", "2", "3"].map { Todo(id: $0, title: L("Send the quote", "Angebot senden")) })
        for _ in 0..<(clicks % 3) { p.cycleMark(id: "1") }
        return p
    }

    override func draw(_ dirtyRect: NSRect) {
        let plan = plan, todo = plan.todos[0]
        drawFrame([L("Right-click the circle to set your focus", "Rechtsklick auf den Kreis setzt den Fokus"),
                   L("1× right-click: circle and triangle turn purple", "1× Rechtsklick: Kreis und Dreieck werden lila"),
                   L("2× right-click: pinned below the triangles", "2× Rechtsklick: Todo steht unter den Dreiecken"),
                   L("3× right-click: off again", "3× Rechtsklick: wieder aus")][clicks])
        Draw.todoMark(center: Self.mark, done: false, mark: todo.mark)
        Draw.text(todo.title, in: NSRect(x: 74, y: 23, width: 116, height: 20), font: Theme.font(12, .medium), color: Theme.textPrimary)

        // Die geschlossene Insel, wie sie am oberen Rand steht.
        let pinned = plan.pinned != nil, x = bounds.maxX - 124
        Draw.roundedFill(NSRect(x: x, y: 14, width: pinned ? 114 : 58, height: pinned ? 42 : 24), radius: 9, color: .black)
        Draw.badge(center: CGPoint(x: x + 29, y: 26), plan: plan)
        if pinned { Draw.text(todo.title, in: NSRect(x: x + 11, y: 35, width: 102, height: 18), font: Theme.font(10.5, .medium), color: Theme.textPrimary) }
    }
}

/// Erklärt die markierten Projekte: links "Projekte & Next", rechts die drei Plätze des Tages.
/// Schritte: 1 markiert und oben, 2 am neuen Tag vorgeschlagen, 3 ein Todo dafür eingetragen, 4 von vorn.
final class ProjectDemo: ClickDemo {
    static let height: CGFloat = 138
    override var steps: Int { 4 }

    private static let left = NSRect(x: 46, y: 12, width: 106, height: 92), right = NSRect(x: 160, y: 12, width: 138, height: 92)
    private static let row: CGFloat = 28
    private var projects = Projects([L("Taxes", "Steuer"), L("Garden", "Garten"), L("Blog", "Blog")])
    private let yesterday = [L("Shopping", "Einkauf"), L("Phone call", "Anruf"), L("Walk", "Laufen")].map { Todo(title: $0, done: true) }
    private lazy var target = projects.items[2].id
    private let projectRows = (0..<3).map { _ in ItemView(frame: .zero) }
    private let todoRows = (0..<3).map { _ in ItemView(frame: .zero) }

    init(frame frameRect: NSRect) {
        super.init(frame: frameRect, label: L("Right-click a project to mark it: it turns purple and moves to the top, three at most. On a new day it appears on a free to-do slot, click it to add a to-do for it",
                                              "Rechtsklick auf ein Projekt markiert es: Es wird lila und rückt nach oben, höchstens drei. Am neuen Tag steht es auf einem freien Todo-Platz, ein Klick darauf trägt ein Todo dafür ein"))
        for (rows, area) in [(projectRows, Self.left), (todoRows, Self.right)] {
            for (i, v) in rows.enumerated() {
                v.frame = NSRect(x: area.minX + 2, y: area.minY + 3 + CGFloat(i) * (Self.row + 1), width: area.width - 4, height: Self.row)
                addSubview(v)
            }
        }
        show()
    }

    required init?(coder: NSCoder) { nil }

    override func step() {
        super.step()
        func center(_ v: NSView) -> CGPoint { CGPoint(x: v.frame.minX + 18, y: v.frame.midY) }
        if clicks == 1 { showClick(at: center(projectRows[2])) }
        if clicks == 3 { showClick(at: center(todoRows[0]), right: false) }
        if clicks == 4 { showClick(at: center(projectRows[0])) }
        show()
    }

    private func show() {
        var projects = projects, plan = DayPlan(day: "")
        if (1...3).contains(clicks) { projects.toggleMark(id: target) }
        if clicks == 3 { plan.add(L("Pick photos", "Fotos wählen"), project: target) }
        // Die Zeilen gleiten von ihrem alten Platz an den neuen.
        let places = projectRows.map(\.frame)
        let before = projectRows.map { v -> String? in if case .project(let p, _)? = v.item { p.id } else { nil } }
        for (i, project) in projects.items.enumerated() {
            let v = projectRows[i]
            v.item = .project(project, top: true)
            guard let old = before.firstIndex(of: project.id), old != i else { continue }
            v.frame = places[old]
            v.glide(to: places[i], duration: 0.35)
        }
        // Bis der neue Tag beginnt, steht rechts noch der alte.
        let items = clicks == 2 || clicks == 3 ? ListItem.items(for: plan, suggestions: projects.suggestions(for: plan)) : yesterday.map(ListItem.todo)
        for (v, item) in zip(todoRows, items) { v.item = item }
    }

    override func draw(_ dirtyRect: NSRect) {
        drawFrame([L("Right-click a project to mark it", "Rechtsklick auf ein Projekt markiert es"),
                   L("Purple and on top, three at most", "Lila und ganz oben, höchstens drei"),
                   L("New day: it waits on a free slot", "Neuer Tag: Es steht auf einem freien Platz"),
                   L("Click it and add a to-do for it", "Klick darauf, dann ein Todo dafür eintragen"),
                   L("Right-click again: mark removed", "Noch ein Rechtsklick: Markierung weg")][clicks])
        for area in [Self.left, Self.right] { Draw.roundedFill(area, radius: 9, color: .black) }
    }
}
