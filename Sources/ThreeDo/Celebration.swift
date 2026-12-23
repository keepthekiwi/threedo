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
        let base = plan.base
        let isLast = base.count >= DayPlan.limit && base.allSatisfy(\.done) && base.contains { $0.id == id }
        run(in: view) { v, layer in
            v.cheer(layer, mark, row, scale)
            if isLast { v.build(layer, marks, area, after: 0.75) }
        }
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

    // MARK: Ein Todo

    /// Das Dreieck dreht sich aus dem Kreis und schlägt als Haken auf. Vom Aufschlag läuft grünes Licht durch die Zeile.
    private func cheer(_ layer: CALayer, _ mark: CGPoint, _ row: NSRect, _ scale: CGFloat) {
        wave(layer, mark, row, scale, after: 0.6)
        stamp(layer, mark, scale)
    }

    // MARK: Alle drei

    private static let colors = [Theme.done, Theme.open, Theme.late]

    /// Schritt für Schritt etwas Großes: Aus den drei Kreisen fliegen Dreiecke und setzen sich Reihe für Reihe zu einem
    /// immer größeren Dreieck zusammen. Am Ende leuchtet es als Ganzes grün auf.
    private func build(_ layer: CALayer, _ marks: [CGPoint], _ area: NSRect, after delay: Double) {
        let time = 3.4, rows = 5, h = min(area.height * 0.86, 190) / CGFloat(rows), side = h / 0.866
        let center = CGPoint(x: area.midX, y: area.midY)
        veil(layer, area, 0.82, time, delay)
        // Zeitpunkte als Anteil der ganzen Dauer: Abflug und Ankunft einer Reihe, danach das gemeinsame Aufleuchten.
        func leaves(_ row: Int) -> Double { 0.03 + Double(row) * 0.125 }
        func lands(_ row: Int) -> Double { leaves(row) + 0.17 }
        let glow = lands(rows - 1) + 0.06
        // Der äußere Teil federt um die Mitte, der innere rückt nach oben, damit das wachsende Dreieck mittig bleibt.
        let outer = CALayer(), inner = CALayer()
        outer.position = center
        layer.addSublayer(outer)
        outer.addSublayer(inner)
        let steps = Array(0..<rows)
        func top(_ row: Int) -> CGPoint { CGPoint(x: 0, y: -CGFloat(row + 1) * h / 2) }
        inner.position = top(rows - 1)
        animate(inner, "position", [top(0)] + steps.map(top) + [top(rows - 1)], [0] + steps.map(lands) + [1], time, after: delay)
        animate(outer, "transform.scale", [1] + steps.flatMap { _ in [1, 1.07, 1] } + [1, 1.16, 1, 1, 0.7],
                [0] + steps.flatMap { [lands($0) - 0.005, lands($0) + 0.02, lands($0) + 0.05] } + [glow, glow + 0.035, glow + 0.09, 0.92, 1], time, after: delay)
        burst(layer, center, after: delay + time * glow)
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
                let go = leaves(row) + late, land = lands(row) - 0.08 + late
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

    /// Kleine Dreiecke stieben auseinander.
    private func burst(_ layer: CALayer, _ center: CGPoint, after delay: Double) {
        let count = 16
        for i in 0..<count {
            let angle = CGFloat(i) / CGFloat(count) * 2 * .pi + .random(in: -0.15...0.15), far = CGFloat.random(in: 48...96)
            let end = CGPoint(x: center.x + cos(angle) * far, y: center.y + sin(angle) * far)
            let piece = shape(triangle(side: .random(in: 5...9)), Self.colors[i % 3], at: end, line: 1)
            layer.addSublayer(piece)
            animate(piece, "position", [center, end, CGPoint(x: end.x, y: end.y + 10)], [0, 0.6, 1], 0.95, .easeOut, after: delay)
            animate(piece, "transform.rotation.z", [0, CGFloat.random(in: -4...4)], nil, 0.95, after: delay)
            animate(piece, "opacity", [1, 1, 0], [0, 0.55, 1], 0.95, after: delay)
        }
    }

    // MARK: Teile

    /// Grünes Licht läuft vom Kreis durch die ganze Zeile.
    private func wave(_ layer: CALayer, _ mark: CGPoint, _ row: NSRect, _ scale: CGFloat, after delay: Double) {
        let clip = CALayer()
        clip.frame = row
        clip.cornerRadius = 10
        clip.masksToBounds = true
        layer.addSublayer(clip)
        let light = CAGradientLayer()
        let green = Theme.done
        light.colors = [0.10, 0.34, 0.85, 0].map { green.withAlphaComponent($0).cgColor }
        light.locations = [0, 0.72, 0.985, 1]
        light.startPoint = CGPoint(x: 0, y: 0.5)
        light.endPoint = CGPoint(x: 1, y: 0.5)
        light.bounds = CGRect(x: 0, y: 0, width: row.width + 8, height: row.height)
        light.position = CGPoint(x: row.width * 1.5, y: row.height / 2)
        light.opacity = 0
        clip.addSublayer(light)
        animate(light, "position.x", [-row.width / 2 + mark.x - row.minX, row.width / 2 + 4, row.width / 2 + 4], [0, 0.6, 1], 0.95, .easeOut, after: delay)
        animate(light, "opacity", [1, 1, 0], [0, 0.6, 1], 0.95, after: delay)
        pop(layer, mark, scale, from: 0.7, over: 1.25, after: delay)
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
