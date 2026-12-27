import AppKit
import ThreeDoCore

/// Kurze Belohnung beim Abhaken. Die Bewegung rechnet macOS, danach ist die Ansicht wieder weg und kostet nichts mehr.
final class Celebration: PieceView {
    /// Nur für Einzelbilder: verlangsamt.
    static var slowdown = 1.0

    static func stop(in view: NSView) {
        for v in view.subviews where v is Celebration { v.removeFromSuperview() }
    }

    /// Belohnung für ein abgehaktes Todo. `mark` ist die Mitte des Kreises, `row` die Zeile, beides in Koordinaten von `view`.
    /// Ist damit das letzte der drei Haupttodos geschafft, folgt das Finale über `area`, ausgehend von den Kreisen `marks`.
    static func play(for id: String, in plan: DayPlan, view: NSView, mark: CGPoint, row: NSRect, marks: [CGPoint], area: NSRect, scale: CGFloat = 1) {
        run(in: view) { v, layer in
            v.cheer(layer, mark, row, scale)
            if plan.completesThree(id) { v.build(layer, marks, area, after: buildsAfter) }
        }
    }

    /// Belohnung für ein abgehaktes Untertodo: Sein Dreieck dreht sich und rastet grün ein, dann fliegt die Seite, für die es
    /// steht, in das Dreieck seines Todos oder Projekts. `line` und `parent` sind die beiden Zeilen, `before` zeigt sie vor dem Haken.
    static func playStep(side: Int, of steps: [Step], line: ItemView, parent: ItemView, before: (line: ListItem, parent: ListItem), view: NSView) {
        run(in: view) { v, layer in
            let from = CGPoint(x: line.frame.minX + ItemView.titleX(before.line) / 2, y: line.frame.midY)
            let to = CGPoint(x: parent.frame.minX + parent.stepsX(before.parent), y: parent.frame.midY)
            // Vor einem Projekt steht kein Kreis, nur das Dreieck.
            var ring: Int?
            if case .todo(let todo) = before.parent { ring = todo.mark }
            v.isStep = true
            line.hold(before.line, hidesMark: true)
            parent.hold(before.parent, hidesMark: false)
            v.onEnd = { line.release(); parent.release() }
            var focused = false
            if case .step(let step, _) = before.line { focused = step.mark > 0 }
            v.snap(layer, side, from, line.frame, color: focused ? Theme.late : Theme.step)
            v.fly(layer, side, from, to)
            v.catchSide(layer, steps, ring, to)
            v.later(Self.snaps) { line.release(hidesMark: true) }
            v.later(Self.lifts) { line.release() }
            v.later(Self.arrives) { parent.release(hidesMark: true) }
            v.later(Self.arrives + Self.bounce) { parent.release() }
        }
    }

    /// Läuft gerade die Bewegung eines Untertodos? Solange bleiben die Zeilen, wo sie sind.
    static func isStepRunning(in view: NSView) -> Bool { view.subviews.contains { ($0 as? Celebration)?.isStep == true } }

    private var isStep = false
    private var onEnd: (() -> Void)?

    override func removeFromSuperview() {
        super.removeFromSuperview()
        let end = onEnd
        onEnd = nil
        end?()
    }

    private func later(_ seconds: Double, _ body: @escaping @MainActor () -> Void) {
        let timer = Timer(timeInterval: seconds * Self.slowdown, repeats: false) { [weak self] _ in
            // Vorzeitig beendet hat `onEnd` schon alles gezeigt.
            MainActor.assumeIsolated { if self?.onEnd != nil { body() } }
        }
        RunLoop.main.add(timer, forMode: .common)
    }

    private static func run(in view: NSView, _ body: (Celebration, CALayer) -> Void) {
        stop(in: view)
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let v = Celebration(frame: view.bounds)
        view.addSubview(v)
        guard let layer = v.layer else { return v.removeFromSuperview() }
        layer.zPosition = 5
        layer.masksToBounds = false
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak v] in MainActor.assumeIsolated { v?.removeFromSuperview() } }
        body(v, layer)
        CATransaction.commit()
    }

    // MARK: Zeitpunkte, auch für die Töne

    /// Der Haken schlägt auf, in Sekunden nach dem Klick.
    static let hit = 0.6
    private static let buildsAfter = 0.75, buildTime = 3.4, rows = 5
    /// Als Anteil der Dauer des Finales: Abflug und Ankunft einer Reihe, danach das gemeinsame Aufleuchten.
    private static func leaves(_ row: Int) -> Double { 0.03 + Double(row) * 0.125 }
    private static func lands(_ row: Int) -> Double { leaves(row) + 0.17 }
    private static let glow = lands(rows - 1) + 0.06
    /// Dasselbe in Sekunden nach dem Aufschlag des Hakens.
    static let finale = FinaleTiming(rows: (0..<rows).map { buildsAfter - hit + buildTime * lands($0) }, glow: buildsAfter - hit + buildTime * glow)

    // MARK: Ein Todo

    /// Das Dreieck dreht sich aus dem Kreis und schlägt als Haken auf. Vom Aufschlag läuft grünes Licht durch die Zeile.
    private func cheer(_ layer: CALayer, _ mark: CGPoint, _ row: NSRect, _ scale: CGFloat) {
        wave(layer, mark, row, scale, after: Self.hit)
        stamp(layer, mark, scale)
    }

    // MARK: Ein Untertodo

    /// Zeitpunkte in Sekunden: Die Seite rastet ein, löst sich und kommt an. Danach federt der Kreis des Todos.
    static let snaps = 0.47
    private static let lifts = 0.8, arrives = 1.4, bounce = 0.38
    /// So lange stehen Bewegung und Zeile übereinander, damit beim Wechsel nichts flackert.
    private static let overlap = 0.05
    /// Seitenlänge des Dreiecks in der Zeile und im Kreis des Todos, wie in `Draw.stepMark` und `Draw.todoMark`.
    private static let stepSide: CGFloat = 11, slotSide: CGFloat = 8.2
    /// Vom Mittelpunkt des Zeichens zum Schwerpunkt des Dreiecks.
    private static let stepDrop: CGFloat = stepSide * 0.866 / 6, slotDrop: CGFloat = 0.4

    /// Das kleine Dreieck dreht sich einmal, die pinke oder lila Seite rastet grün ein, und Licht läuft durch die Zeile.
    private func snap(_ layer: CALayer, _ side: Int, _ mark: CGPoint, _ row: NSRect, color: NSColor) {
        light(layer, mark, row, strength: 0.55, time: 0.8, after: Self.snaps)
        let whole = CALayer(), time = Self.lifts + Self.overlap, hit = Self.snaps / time
        whole.position = CGPoint(x: mark.x, y: mark.y + Self.stepDrop)
        whole.opacity = 0
        for i in 0..<3 where i != side { whole.addSublayer(edge(i, Self.stepSide, Theme.faint, line: 1.3)) }
        let own = edge(side, Self.stepSide, color, line: 2), open = color.cgColor, green = Theme.done.cgColor
        whole.addSublayer(own)
        layer.addSublayer(whole)
        animate(whole, "opacity", [1, 1], nil, time)
        animate(whole, "transform.rotation.z", [0, 2 * CGFloat.pi, 2 * CGFloat.pi], [0, hit, 1], time, .easeIn)
        animate(whole, "transform.scale", [1, 1.4, 0.82, 1.15, 1, 1], [0, hit * 0.7, hit, hit + (1 - hit) * 0.4, hit + (1 - hit) * 0.75, 1], time)
        animate(own, "strokeColor", [open, open, green, green], [0, hit - 0.06, hit, 1], time)
    }

    /// Die grüne Seite hebt ab und landet genau auf ihrem Platz im Kreis des Todos.
    private func fly(_ layer: CALayer, _ side: Int, _ from: CGPoint, _ to: CGPoint) {
        let piece = edge(side, Self.stepSide, Theme.done, line: 2)
        let start = CGPoint(x: from.x, y: from.y + Self.stepDrop), end = CGPoint(x: to.x, y: to.y + Self.slotDrop)
        piece.opacity = 0
        layer.addSublayer(piece)
        let time = Self.arrives - Self.lifts + Self.overlap, land = (Self.arrives - Self.lifts) / time
        animate(piece, "opacity", [1, 1], nil, time, after: Self.lifts)
        animate(piece, "position", [start, CGPoint(x: start.x + 5, y: start.y - 4), end, end], [0, 0.3, land, 1], time, after: Self.lifts)
        animate(piece, "transform.scale", [1, 1.5, Self.slotSide / Self.stepSide, Self.slotSide / Self.stepSide], [0, 0.35, land, 1], time, after: Self.lifts)
    }

    /// Der Kreis des Todos fängt die Seite auf und federt. Sind alle Untertodos erledigt, federt er stärker.
    private func catchSide(_ layer: CALayer, _ steps: [Step], _ focus: Int?, _ mark: CGPoint) {
        let slots = Slot.sides(of: steps), all = Draw.allDone(slots), color = (focus ?? 0) > 0 ? Theme.late : Theme.open
        let whole = CALayer()
        whole.position = mark
        whole.opacity = 0
        func ring(_ diameter: CGFloat, _ line: CGFloat, _ color: NSColor) -> CAShapeLayer {
            let l = CAShapeLayer()
            l.path = CGPath(ellipseIn: CGRect(x: -diameter / 2, y: -diameter / 2, width: diameter, height: diameter), transform: nil)
            l.fillColor = nil
            l.strokeColor = color.cgColor
            l.lineWidth = line
            return l
        }
        if focus != nil { whole.addSublayer(ring(14.5, 1.5, color)) }
        if focus == 2 { whole.addSublayer(ring(18.5, 1, color)) }
        let place = CGPoint(x: 0, y: Self.slotDrop)
        if all {
            let full = shape(triangle(side: Self.slotSide), Theme.done, at: place, line: 1)
            full.opacity = 1
            whole.addSublayer(full)
        } else {
            // Grün zuletzt, wie in `Draw.frame`.
            func rank(_ slot: Slot) -> Int { slot == .free ? 0 : slot == .open ? 1 : slot == .focus ? 2 : 3 }
            for i in slots.indices.sorted(by: { rank(slots[$0]) < rank(slots[$1]) }) {
                let l = edge(i, Self.slotSide, [Theme.faint, Theme.step, Theme.late, Theme.done][rank(slots[i])], line: 1, cut: 0)
                l.position = place
                whole.addSublayer(l)
            }
        }
        layer.addSublayer(whole)
        let time = Self.bounce + Self.overlap
        animate(whole, "opacity", [1, 1], nil, time, after: Self.arrives)
        animate(whole, "transform.scale", [1, all ? 1.45 : 1.25, 0.95, 1, 1], [0, 0.3, 0.6, 0.82, 1], time, after: Self.arrives)
    }

    /// Eine Seite eines Dreiecks um seinen Schwerpunkt: links, rechts, Grundseite.
    private func edge(_ i: Int, _ side: CGFloat, _ color: NSColor, line: CGFloat, cut: CGFloat = 0.1) -> CAShapeLayer {
        let h = side * 0.866, points = [CGPoint(x: -side / 2, y: h / 3), CGPoint(x: 0, y: -h * 2 / 3), CGPoint(x: side / 2, y: h / 3)]
        let a = points[i], b = points[(i + 1) % 3], path = CGMutablePath()
        path.addLines(between: [CGPoint(x: a.x + (b.x - a.x) * cut, y: a.y + (b.y - a.y) * cut), CGPoint(x: b.x + (a.x - b.x) * cut, y: b.y + (a.y - b.y) * cut)])
        let l = CAShapeLayer()
        l.path = path
        l.fillColor = nil
        l.strokeColor = color.cgColor
        l.lineWidth = line
        l.lineCap = .round
        return l
    }

    // MARK: Alle drei

    private static let colors = [Theme.done, Theme.open, Theme.late]

    /// Schritt für Schritt etwas Großes: Aus den drei Kreisen fliegen Dreiecke und setzen sich Reihe für Reihe zu einem
    /// immer größeren Dreieck zusammen. Am Ende leuchtet es als Ganzes grün auf.
    private func build(_ layer: CALayer, _ marks: [CGPoint], _ area: NSRect, after delay: Double) {
        let time = Self.buildTime, rows = Self.rows, glow = Self.glow, h = min(area.height * 0.86, 190) / CGFloat(rows), side = h / 0.866
        let center = CGPoint(x: area.midX, y: area.midY)
        veil(layer, area, 0.82, time, delay)
        // Der äußere Teil federt um die Mitte, der innere rückt nach oben, damit das wachsende Dreieck mittig bleibt.
        let outer = CALayer(), inner = CALayer()
        outer.position = center
        layer.addSublayer(outer)
        outer.addSublayer(inner)
        let steps = Array(0..<rows)
        func top(_ row: Int) -> CGPoint { CGPoint(x: 0, y: -CGFloat(row + 1) * h / 2) }
        inner.position = top(rows - 1)
        animate(inner, "position", [top(0)] + steps.map(top) + [top(rows - 1)], [0] + steps.map(Self.lands) + [1], time, after: delay)
        animate(outer, "transform.scale", [1] + steps.flatMap { _ in [1, 1.07, 1] } + [1, 1.16, 1, 1, 0.7],
                [0] + steps.flatMap { [Self.lands($0) - 0.005, Self.lands($0) + 0.02, Self.lands($0) + 0.05] } + [glow, glow + 0.035, glow + 0.09, 0.92, 1], time, after: delay)
        for row in steps {
            for i in 0...(2 * row) {
                let up = i % 2 == 0, turn: CGFloat = up ? 0 : .pi
                let place = CGPoint(x: CGFloat(i - row) * side / 2, y: CGFloat(row) * h + (up ? h * 2 / 3 : h / 3))
                let piece = shape(triangle(side: side - 3.5), Self.colors[row % 3], at: place, line: 1.5)
                inner.addSublayer(piece)
                let from = marks.isEmpty ? center : marks[(row + i) % marks.count]
                let start = CGPoint(x: from.x - center.x - top(row).x, y: from.y - center.y - top(row).y)
                // Die Teile einer Reihe kommen nacheinander, von links nach rechts, und werden erst kurz vor dem Ziel groß.
                let late = row == 0 ? 0 : 0.08 * Double(i) / Double(2 * row)
                let go = Self.leaves(row) + late, land = Self.lands(row) - 0.08 + late
                let color = Self.colors[row % 3].cgColor, green = Theme.done.withAlphaComponent(up ? 1 : 0.72).cgColor
                let lit = glow + Double(row) * 0.012
                animate(piece, "position", [start, start, place, place], [0, go, land, 1], time, after: delay)
                animate(piece, "transform.rotation.z", [turn - 2 * .pi, turn - 2 * .pi, turn, turn], [0, go, land, 1], time, after: delay)
                animate(piece, "transform.scale", [0.3, 0.3, 0.45, 1, 1], [0, go, go + (land - go) * 0.75, land, 1], time, after: delay)
                animate(piece, "opacity", [0, 0, 1, 1, 0], [0, go, go + 0.03, 0.92, 1], time, after: delay)
                for key in ["fillColor", "strokeColor"] { animate(piece, key, [color, color, green, green], [0, lit, lit + 0.05, 1], time, after: delay) }
            }
        }
    }

    /// Die Liste tritt kurz zurück.
    private func veil(_ layer: CALayer, _ area: NSRect, _ strength: CGFloat, _ time: Double, _ delay: Double) {
        let veil = CALayer()
        veil.frame = area
        veil.cornerRadius = 10
        veil.backgroundColor = NSColor.black.cgColor
        veil.opacity = 0
        layer.addSublayer(veil)
        animate(veil, "opacity", [0, strength, strength, 0], [0, 0.18, 0.88, 1], time, after: delay)
    }

    // MARK: Teile

    /// Grünes Licht läuft vom Kreis durch die ganze Zeile.
    private func wave(_ layer: CALayer, _ mark: CGPoint, _ row: NSRect, _ scale: CGFloat, after delay: Double) {
        light(layer, mark, row, strength: 1, time: 0.95, after: delay)
        pop(layer, mark, scale, from: 0.7, over: 1.25, after: delay)
    }

    private func light(_ layer: CALayer, _ mark: CGPoint, _ row: NSRect, strength: CGFloat, time: Double, after delay: Double) {
        let clip = CALayer()
        clip.frame = row
        clip.cornerRadius = 10
        clip.masksToBounds = true
        layer.addSublayer(clip)
        let light = CAGradientLayer()
        let green = Theme.done
        light.colors = [0.10, 0.34, 0.85, 0].map { green.withAlphaComponent($0 * strength).cgColor }
        light.locations = [0, 0.72, 0.985, 1]
        light.startPoint = CGPoint(x: 0, y: 0.5)
        light.endPoint = CGPoint(x: 1, y: 0.5)
        light.bounds = CGRect(x: 0, y: 0, width: row.width + 8, height: row.height)
        light.position = CGPoint(x: row.width * 1.5, y: row.height / 2)
        light.opacity = 0
        clip.addSublayer(light)
        animate(light, "position.x", [-row.width / 2 + mark.x - row.minX, row.width / 2 + 4, row.width / 2 + 4], [0, 0.6, 1], time, .easeOut, after: delay)
        animate(light, "opacity", [1, 1, 0], [0, 0.6, 1], time, after: delay)
    }

    /// Ein großes Dreieck springt aus dem Kreis, dreht sich und setzt sich als Haken.
    private func stamp(_ layer: CALayer, _ mark: CGPoint, _ scale: CGFloat) {
        let ring = CAShapeLayer()
        ring.path = CGPath(ellipseIn: CGRect(x: -8 * scale, y: -8 * scale, width: 16 * scale, height: 16 * scale), transform: nil)
        ring.fillColor = nil
        ring.strokeColor = Theme.done.cgColor
        ring.lineWidth = 1.5
        ring.position = mark
        ring.opacity = 0
        layer.addSublayer(ring)
        animate(ring, "transform.scale", [1, 1, 3.4], [0, 0.6, 1], 1)
        animate(ring, "opacity", [0, 0, 0.9, 0], [0, 0.6, 0.62, 1], 1)

        let big = shape(triangle(side: 19 * scale), Theme.done, at: mark, line: 3 * scale)
        big.opacity = 0
        let tick = checkmark(scale)
        tick.position = CGPoint(x: 0, y: 1.5 * scale)
        big.addSublayer(tick)
        layer.addSublayer(big)
        animate(big, "transform.scale", [0.3, 2.5, 2.2, 2.3, 0.75], [0, 0.32, 0.44, 0.52, 0.66], 1)
        animate(big, "transform.rotation.z", [-2 * CGFloat.pi, 0, 0], [0, 0.38, 1], 1, .easeOut)
        animate(big, "opacity", [1, 1, 0, 0], [0, 0.6, 0.68, 1], 1)
    }

    // MARK: Bausteine

    /// Der grüne Kreis mit Haken federt einmal.
    private func pop(_ layer: CALayer, _ mark: CGPoint, _ scale: CGFloat, from: CGFloat, over: CGFloat, after delay: Double) {
        let disc = CAShapeLayer()
        disc.path = CGPath(ellipseIn: CGRect(x: -8 * scale, y: -8 * scale, width: 16 * scale, height: 16 * scale), transform: nil)
        disc.fillColor = Theme.done.cgColor
        disc.position = mark
        disc.opacity = 0
        disc.addSublayer(checkmark(scale))
        layer.addSublayer(disc)
        animate(disc, "transform.scale", [from, over, 0.94, 1], [0, 0.45, 0.75, 1], 0.45, after: delay)
        animate(disc, "opacity", [1, 1], nil, 0.45, after: delay)
    }

    private func checkmark(_ s: CGFloat) -> CAShapeLayer {
        let path = CGMutablePath()
        path.addLines(between: [CGPoint(x: -3.4 * s, y: 0.2 * s), CGPoint(x: -1 * s, y: 2.7 * s), CGPoint(x: 3.5 * s, y: -2.6 * s)])
        let l = CAShapeLayer()
        l.path = path
        l.fillColor = nil
        l.strokeColor = NSColor.black.cgColor
        l.lineWidth = 1.8 * s
        l.lineCap = .round
        l.lineJoin = .round
        l.contentsScale = 2
        return l
    }

    /// Gleichseitiges Dreieck um seinen Schwerpunkt, Spitze oben.
    private func triangle(side: CGFloat) -> CGPath {
        let h = side * 0.866, path = CGMutablePath()
        path.addLines(between: [CGPoint(x: -side / 2, y: h / 3), CGPoint(x: 0, y: -h * 2 / 3), CGPoint(x: side / 2, y: h / 3)])
        path.closeSubpath()
        return path
    }

    private func shape(_ path: CGPath, _ color: NSColor, at p: CGPoint, line: CGFloat) -> CAShapeLayer {
        let l = CAShapeLayer()
        l.path = path
        l.fillColor = color.cgColor
        l.strokeColor = color.cgColor
        l.lineWidth = line
        l.lineJoin = .round
        l.position = p
        l.opacity = 0
        return l
    }

    private func animate(_ layer: CALayer, _ key: String, _ values: [Any], _ times: [Double]?, _ duration: Double,
                         _ curve: CAMediaTimingFunctionName = .easeInEaseOut, after delay: Double = 0) {
        let a = CAKeyframeAnimation(keyPath: key)
        a.values = values
        a.keyTimes = times?.map { NSNumber(value: $0) }
        a.duration = duration * Self.slowdown
        // Bis dahin ist die Ebene unsichtbar, ihre eigene Deckkraft ist null.
        if delay > 0 { a.beginTime = CACurrentMediaTime() + delay * Self.slowdown }
        a.timingFunctions = Array(repeating: CAMediaTimingFunction(name: curve), count: values.count - 1)
        layer.add(a, forKey: key)
    }
}
