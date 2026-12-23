import AppKit
import ThreeDoCore

/// Erklärt in den Einstellungen den Rechtsklick auf den Kreis: links Maus und Todo, rechts die geschlossene Insel.
/// Der Ablauf wiederholt sich, solange das Fenster offen ist.
final class FocusDemo: PieceView {
    static let height: CGFloat = 96

    /// Bisherige Rechtsklicks: 1 lila, 2 angeheftet, 3 wieder aus.
    private(set) var clicks = 0
    private var timer: Timer?
    private let button = CAShapeLayer()
    private let ripple = CAShapeLayer()

    private static let mouse = NSRect(x: 16, y: 18, width: 20, height: 30)
    private static let mark = CGPoint(x: 58, y: 33)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        // Rechte Maustaste: leuchtet beim Klick kurz auf.
        let m = Self.mouse, path = CGMutablePath()
        path.move(to: CGPoint(x: m.midX + 1.5, y: m.minY + 2.5))
        path.addArc(tangent1End: CGPoint(x: m.maxX - 2.5, y: m.minY + 2.5), tangent2End: CGPoint(x: m.maxX - 2.5, y: m.minY + 12), radius: 7)
        path.addLine(to: CGPoint(x: m.maxX - 2.5, y: m.minY + 12))
        path.addLine(to: CGPoint(x: m.midX + 1.5, y: m.minY + 12))
        path.closeSubpath()
        button.path = path
        button.fillColor = Theme.late.cgColor
        ripple.path = CGPath(ellipseIn: CGRect(x: -8, y: -8, width: 16, height: 16), transform: nil)
        ripple.position = Self.mark
        ripple.fillColor = nil
        ripple.strokeColor = Theme.late.cgColor
        ripple.lineWidth = 1.5
        for l in [button, ripple] {
            l.opacity = 0
            layer?.addSublayer(l)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(L("Right-click the circle of a to-do: once turns it purple, twice pins it below the triangles, three times turns it off",
                                "Rechtsklick auf den Kreis eines Todos: einmal lila, zweimal steht das Todo unter den Dreiecken, dreimal wieder aus"))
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
        clicks = clicks % 3 + 1
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            pulse(button, "opacity", [0, 1, 1, 0], 0.5)
            pulse(ripple, "opacity", [0.9, 0], 0.7)
            pulse(ripple, "transform.scale", [1, 2.4], 0.7)
        }
        fadeNextChange(duration: 0.35)
        needsDisplay = true
    }

    private func pulse(_ layer: CALayer, _ key: String, _ values: [CGFloat], _ duration: Double) {
        let a = CAKeyframeAnimation(keyPath: key)
        a.values = values
        a.duration = duration
        layer.add(a, forKey: key)
    }

    private var plan: DayPlan {
        var p = DayPlan(day: "", todos: ["1", "2", "3"].map { Todo(id: $0, title: L("Send the quote", "Angebot senden")) })
        for _ in 0..<(clicks % 3) { p.cycleMark(id: "1") }
        return p
    }

    override func draw(_ dirtyRect: NSRect) {
        let plan = plan, todo = plan.todos[0], m = Self.mouse
        Draw.roundedFill(bounds, radius: 10, color: Theme.raised)
        let body = NSBezierPath(roundedRect: m, xRadius: 10, yRadius: 10)
        body.lineWidth = 1.5
        body.move(to: NSPoint(x: m.midX, y: m.minY))
        body.line(to: NSPoint(x: m.midX, y: m.minY + 13))
        Theme.textSecondary.setStroke()
        body.stroke()
        Draw.todoMark(center: Self.mark, done: false, mark: todo.mark)
        Draw.text(todo.title, in: NSRect(x: 74, y: 23, width: 116, height: 20), font: Theme.font(12, .medium), color: Theme.textPrimary)

        // Die geschlossene Insel, wie sie am oberen Rand steht.
        let pinned = plan.pinned != nil, x = bounds.maxX - 124
        Draw.roundedFill(NSRect(x: x, y: 14, width: pinned ? 114 : 58, height: pinned ? 42 : 24), radius: 9, color: .black)
        Draw.badge(center: CGPoint(x: x + 29, y: 26), plan: plan)
        if pinned { Draw.text(todo.title, in: NSRect(x: x + 11, y: 35, width: 102, height: 18), font: Theme.font(10.5, .medium), color: Theme.textPrimary) }

        let caption = [L("Right-click the circle to set your focus", "Rechtsklick auf den Kreis setzt den Fokus"),
                       L("1× right-click: circle and triangle turn purple", "1× Rechtsklick: Kreis und Dreieck werden lila"),
                       L("2× right-click: pinned below the triangles", "2× Rechtsklick: Todo steht unter den Dreiecken"),
                       L("3× right-click: off again", "3× Rechtsklick: wieder aus")][clicks]
        Draw.text(caption, in: NSRect(x: 12, y: bounds.maxY - 27, width: bounds.width - 24, height: 18), font: Theme.font(11), color: Theme.textSecondary, alignment: .center)
    }
}
