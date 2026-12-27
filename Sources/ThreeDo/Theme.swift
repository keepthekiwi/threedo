import AppKit
import ThreeDoCore

/// Farben und Schriften.
@MainActor
enum Theme {
    static func rgb(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    /// Offene Todos. Fast so hell wie das Grün, deshalb unterscheidet auch die Form: offen ein Rahmen, erledigt gefüllt.
    static let open = rgb(0x64B5FF)
    /// Erledigte Todos.
    static let done = rgb(0x30D158)
    /// Lila: im Fokus, und im Rückblick erst nachträglich abgehakt.
    static let late = rgb(0xBF5AF2)
    /// Offene Untertodos: in ihrer Zeile und als Seite im Dreieck ihres Todos.
    static let step = rgb(0xFF6FAE)
    /// Hinweis, dass die Regel etwas nicht zulässt.
    static let notice = rgb(0xFF9F0A)
    static let island = NSColor.black
    static let islandBorder = NSColor(white: 1, alpha: 0.10)
    static let surface = rgb(0x1C1C1E)
    static let raised = rgb(0x2C2C2E)
    static let hover = NSColor(white: 1, alpha: 0.07)
    static let border = NSColor(white: 1, alpha: 0.12)
    /// Fläche hinter den ersten fünf Projekten.
    static let top = rgb(0x64B5FF, alpha: 0.30)
    static let faint = NSColor(white: 1, alpha: 0.22)
    /// Rahmen eines Platzes, für den es noch kein Todo gibt, in Insel, Liste und Widget. Heller als `faint`, sonst wäre er kaum zu sehen.
    static let free = NSColor(white: 1, alpha: 0.45)
    static let textPrimary = NSColor.white
    static let textSecondary = rgb(0x98989F)

    static func font(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        NSFont.systemFont(ofSize: size, weight: weight)
    }
}

/// Zeichenhilfen. Alles wird direkt gezeichnet, ohne Bilder.
@MainActor
enum Draw {
    static func lineHeight(_ font: NSFont) -> CGFloat {
        ceil(font.ascender - font.descender + font.leading)
    }

    static func width(_ s: String, font: NSFont) -> CGFloat {
        ceil((s as NSString).size(withAttributes: [.font: font]).width)
    }

    /// Eine Zeile Text, senkrecht mittig in `rect`, bei Bedarf mit Auslassungspunkten gekürzt.
    static func text(_ s: String, in rect: NSRect, font: NSFont, color: NSColor, alignment: NSTextAlignment = .left, struck: Bool = false) {
        guard rect.width > 4 else { return }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        style.alignment = alignment
        let h = lineHeight(font)
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: style]
        if struck { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        NSAttributedString(string: s, attributes: attributes)
            .draw(with: NSRect(x: rect.minX, y: rect.midY - h / 2, width: rect.width, height: h),
                  options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }

    /// Ein Systemsymbol, mittig in `rect`.
    static func symbol(_ name: String, in rect: NSRect, pointSize: CGFloat, color: NSColor) {
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
            .applying(NSImage.SymbolConfiguration(hierarchicalColor: color))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) else { return }
        let size = image.size
        image.draw(in: NSRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height),
                   from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    static func roundedFill(_ rect: NSRect, radius: CGFloat, color: NSColor) {
        color.setFill()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
    }

    static func ring(center: CGPoint, diameter: CGFloat, lineWidth: CGFloat, color: NSColor) {
        color.setStroke()
        let path = NSBezierPath(ovalIn: NSRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter))
        path.lineWidth = lineWidth
        path.stroke()
    }

    static func disc(center: CGPoint, diameter: CGFloat, color: NSColor) {
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter)).fill()
    }

    /// Haken in einer Ansicht, deren y-Achse nach unten zeigt.
    static func check(center c: CGPoint, scale: CGFloat, color: NSColor) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: c.x - 3.4 * scale, y: c.y + 0.2 * scale))
        path.line(to: NSPoint(x: c.x - 1 * scale, y: c.y + 2.7 * scale))
        path.line(to: NSPoint(x: c.x + 3.5 * scale, y: c.y - 2.6 * scale))
        path.lineWidth = 1.8 * scale
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        color.setStroke()
        path.stroke()
    }

    /// Der Kreis eines Todos: offen ein Ring, erledigt gefüllt mit Haken (nicht nur über die Farbe zu unterscheiden).
    /// Gibt es Untertodos, steht ein Dreieck darin, siehe `frame`.
    static func todoMark(center: CGPoint, done: Bool, mark: Int = 0, steps: [Slot] = [], scale: CGFloat = 1, color: NSColor = Theme.done) {
        if done {
            disc(center: center, diameter: 16 * scale, color: color)
            check(center: center, scale: scale, color: .black)
        } else {
            let color = mark > 0 ? Theme.late : Theme.open
            ring(center: center, diameter: 14.5 * scale, lineWidth: 1.5 * scale, color: color)
            if !steps.isEmpty {
                let side = 8.2 * scale, height = side * 0.866
                // Der Schwerpunkt des Dreiecks liegt in der Mitte des Kreises.
                frame(steps, corners(center.x - side / 2, center.y + 0.4 * scale + height / 3, side, true), free: Theme.faint, line: scale)
                // Der innere Ring des angehefteten Todos rückt nach außen und macht ihnen Platz.
                if mark == 2 { ring(center: center, diameter: 18.5 * scale, lineWidth: 1 * scale, color: Theme.late) }
            } else if mark == 2 { ring(center: center, diameter: 8 * scale, lineWidth: 1.5 * scale, color: Theme.late) }
        }
    }

    /// Das Dreieck eines Untertodos in der Liste. Hervorgehoben ist die Seite `side`, für die es im Dreieck seines Todos
    /// steht, ohne Angabe gilt die Farbe für alle drei. Im Fokus ist sie lila, angeheftet steht dazu ein Punkt in der Mitte.
    static func stepMark(center c: CGPoint, side: Int? = nil, done: Bool = false, mark: Int = 0, color: NSColor? = nil) {
        let color = color ?? (done ? Theme.done : mark > 0 ? Theme.late : Theme.step)
        guard let side else {
            let length: CGFloat = 9, h = length * 0.866
            return shape(corners(c.x - length / 2, c.y + h / 2, length, true), color, filled: false, line: 1.4)
        }
        let length: CGFloat = 11, points = corners(c.x - length / 2, c.y + length * 0.433, length, true)
        for i in 0..<3 where i != side { edge(i, of: points, Theme.faint, line: 1.3) }
        edge(side, of: points, color, line: 2)
        // Im Schwerpunkt, wie der innere Ring beim angehefteten Todo.
        if mark == 2, !done { disc(center: CGPoint(x: c.x, y: c.y + length * 0.144), diameter: 3, color: color) }
    }

    /// Ein offenes Todo mit Untertodos: ein Rahmen, bei dem jede Seite für eines steht, pink offen, lila im Fokus und grün erledigt. Das erste
    /// ist die linke Seite, das zweite die rechte, das dritte die Grundseite. Seiten ohne Untertodo bekommen die Farbe `free`.
    /// Sind alle angelegten erledigt, ist das Dreieck gefüllt.
    static func frame(_ slots: [Slot], _ points: [CGPoint], free: NSColor, line: CGFloat, alpha: CGFloat = 1) {
        if allDone(slots) { return shape(points, Theme.done.withAlphaComponent(alpha), line: line) }
        func sides(_ color: NSColor, _ belongs: (Slot) -> Bool) {
            let sides = (0..<3).filter { belongs(slots.indices.contains($0) ? slots[$0] : .free) }
            within(sides, of: points) { shape(points, color, filled: false, line: line) }
        }
        sides(free) { $0 == .free }
        sides(Theme.step.withAlphaComponent(alpha)) { $0 == .open }
        sides(Theme.late.withAlphaComponent(alpha)) { $0 == .focus }
        sides(Theme.done.withAlphaComponent(alpha)) { $0 == .done }
    }

    static func allDone(_ slots: [Slot]) -> Bool { !slots.contains { $0 == .open || $0 == .focus } }

    /// Zeichnet nur an diesen Seiten. Die Grenze läuft von der Mitte durch die Ecken, so treffen sich zwei Farben genau dort.
    private static func within(_ sides: [Int], of points: [CGPoint], draw: () -> Void) {
        guard !sides.isEmpty else { return }
        let middle = CGPoint(x: (points[0].x + points[1].x + points[2].x) / 3, y: (points[0].y + points[1].y + points[2].y) / 3)
        let area = NSBezierPath()
        for i in sides {
            area.move(to: middle)
            // Weit über die Ecken hinaus, damit auch die runden Enden der Linie dazugehören.
            for corner in [points[i], points[(i + 1) % 3]] { area.line(to: CGPoint(x: middle.x + (corner.x - middle.x) * 3, y: middle.y + (corner.y - middle.y) * 3)) }
            area.close()
        }
        NSGraphicsContext.saveGraphicsState()
        area.addClip()
        draw()
        NSGraphicsContext.restoreGraphicsState()
    }

    /// Eine Seite, an beiden Enden etwas kürzer, damit sich die drei einzeln erkennen lassen.
    static func edge(_ i: Int, of points: [CGPoint], _ color: NSColor, line: CGFloat) {
        let a = points[i], b = points[(i + 1) % 3], cut: CGFloat = 0.1
        let path = NSBezierPath()
        path.move(to: CGPoint(x: a.x + (b.x - a.x) * cut, y: a.y + (b.y - a.y) * cut))
        path.line(to: CGPoint(x: b.x + (a.x - b.x) * cut, y: b.y + (a.y - b.y) * cut))
        path.lineWidth = line
        path.lineCapStyle = .round
        color.setStroke()
        path.stroke()
    }

    /// Links, Spitze, rechts.
    private static func corners(_ x: CGFloat, _ bottom: CGFloat, _ side: CGFloat, _ tipUp: Bool) -> [CGPoint] {
        let top = bottom - side * 0.866, (base, tip) = tipUp ? (bottom, top) : (top, bottom)
        return [CGPoint(x: x, y: base), CGPoint(x: x + side / 2, y: tip), CGPoint(x: x + side, y: base)]
    }

    private static let badgeSide: CGFloat = 12.5
    private static let badgeStep: CGFloat = 9.83
    /// Die Dreiecke der Zusätze sind halb so groß wie die drei des Tages.
    private static let extraSide: CGFloat = badgeSide / 2
    static let extraStep: CGFloat = 6

    /// Eine Form aus geraden Linien, gefüllt samt Linie. Dadurch sind die Ecken leicht rund.
    static func shape(_ points: [CGPoint], _ color: NSColor, filled: Bool = true, line: CGFloat = 1.5) {
        let path = NSBezierPath()
        path.appendPoints(points)
        path.lineWidth = line
        path.lineJoinStyle = .round
        guard filled else {
            color.setStroke()
            path.stroke()
            return
        }
        // Halb durchsichtig dürfen sich Fläche und Linie nicht überdecken, sonst entsteht ein Rand.
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let alpha = color.alphaComponent
        if alpha < 1 {
            NSGraphicsContext.current?.cgContext.setAlpha(alpha)
            NSGraphicsContext.current?.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
        }
        color.withAlphaComponent(1).set()
        path.fill()
        path.stroke()
        if alpha < 1 { NSGraphicsContext.current?.cgContext.endTransparencyLayer() }
    }

    /// Die Anzeige neben der Aussparung: drei Dreiecke, jedes zweite auf der Spitze. Jedes steht für eines der drei Todos des Tages:
    /// erledigt grün gefüllt, offen nur ein blauer Rahmen, noch frei ein grauer. Sind die drei geschafft, werden sie zu einer Fläche mit Haken.
    /// Bei einem offenen Todo mit Untertodos steht jede Seite für eines, siehe `frame`.
    /// Jeder Zusatz hängt ein halb so großes an, für das dasselbe gilt.
    /// Für eine Ansicht, deren y-Achse nach unten zeigt.
    static func badge(center c: CGPoint, plan: DayPlan) {
        let h = badgeSide * 0.866, bottom = c.y + h / 2, slots = Slot.slots(for: plan)
        let main = 2 * badgeStep + badgeSide
        let left = c.x - (main + CGFloat(Slot.extraWidth(for: plan)) * extraStep) / 2
        if plan.isMainDone {
            joined(x: left, bottom: bottom, side: badgeSide, step: badgeStep, tipUp: true, line: 1.5)
        } else {
            for (i, slot) in slots.prefix(DayPlan.limit).enumerated() {
                let x = left + CGFloat(i) * badgeStep, steps = plan.base.indices.contains(i) ? Slot.steps(of: plan.base[i]) : []
                if steps.isEmpty {
                    triangle(slot, x: x, bottom: bottom, side: badgeSide, tipUp: i % 2 == 0, line: 1.5)
                } else {
                    frame(steps, corners(x, bottom, badgeSide, i % 2 == 0), free: plan.base[i].mark > 0 ? Theme.late : Theme.open, line: 1.5)
                }
            }
        }
        // Die Zusätze stehen auf derselben Grundlinie, der erste schmiegt sich an die Schräge des dritten Dreiecks.
        var place = 0
        for slot in slots.dropFirst(DayPlan.limit) {
            let x = left + main + CGFloat(place) * extraStep, tipUp = place % 2 == 1
            if slot == .trio {
                joined(x: x, bottom: bottom, side: extraSide, step: extraStep, tipUp: tipUp, line: 0.9)
            } else {
                triangle(slot, x: x, bottom: bottom, side: extraSide, tipUp: tipUp, line: 0.9)
            }
            place += slot.width
        }
    }

    private static func triangle(_ slot: Slot, x: CGFloat, bottom: CGFloat, side: CGFloat, tipUp: Bool, line: CGFloat) {
        let color = switch slot {
        case .free: Theme.free
        case .open: Theme.open
        case .focus: Theme.late
        case .done, .trio: Theme.done
        }
        shape(corners(x, bottom, side, tipUp), color, filled: slot == .done || slot == .trio, line: line)
    }

    /// Drei geschaffte Dreiecke als eine Fläche mit Haken.
    private static func joined(x: CGFloat, bottom: CGFloat, side: CGFloat, step: CGFloat, tipUp: Bool, line: CGFloat) {
        let top = bottom - side * 0.866, right = x + 2 * step + side, (base, tip) = tipUp ? (bottom, top) : (top, bottom)
        shape([CGPoint(x: x, y: base), CGPoint(x: x + side / 2, y: tip), CGPoint(x: right - side / 2, y: tip), CGPoint(x: right, y: base)],
              Theme.done, line: line)
        check(center: CGPoint(x: (x + right) / 2, y: (top + bottom) / 2), scale: side / badgeSide, color: .black)
    }
}

private extension NSBezierPath {
    /// Ein geschlossener Linienzug.
    func appendPoints(_ points: [CGPoint]) {
        guard let first = points.first else { return }
        move(to: first)
        points.dropFirst().forEach { line(to: $0) }
        close()
    }
}
