import AppKit
import ThreeDoCore

/// Farben und Schriften.
@MainActor
enum Theme {
    static func rgb(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    /// Offene Todos.
    static let open = rgb(0x64B5FF)
    /// Erledigte Todos.
    static let done = rgb(0x30D158)
    /// Lila: im Fokus, und im Rückblick erst nachträglich abgehakt.
    static let late = rgb(0xBF5AF2)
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
    /// Gibt es Untertodos, stehen sie als drei winzige Dreiecke darin.
    static func todoMark(center: CGPoint, done: Bool, mark: Int = 0, steps: [Slot] = [], scale: CGFloat = 1, color: NSColor = Theme.done) {
        if done {
            disc(center: center, diameter: 16 * scale, color: color)
            check(center: center, scale: scale, color: .black)
        } else {
            ring(center: center, diameter: 14.5 * scale, lineWidth: 1.5 * scale, color: mark > 0 ? Theme.late : Theme.open)
            if !steps.isEmpty {
                let side = 6.6 * scale, height = side * 0.866
                // Der Schwerpunkt des Dreiecks liegt in der Mitte des Kreises.
                parts(steps, x: center.x - side / 2, bottom: center.y + height / 3, side: side, tipUp: true, line: 0.5 * scale, small: true)
                // Der innere Ring des angehefteten Todos rückt nach außen und macht ihnen Platz.
                if mark == 2 { ring(center: center, diameter: 18.5 * scale, lineWidth: 1 * scale, color: Theme.late) }
            } else if mark == 2 { ring(center: center, diameter: 8 * scale, lineWidth: 1.5 * scale, color: Theme.late) }
        }
    }

    /// Das Dreieck eines Untertodos in der Liste: offen ein Umriss, erledigt gefüllt.
    static func stepMark(center c: CGPoint, done: Bool, color: NSColor? = nil) {
        let side: CGFloat = 9, h = side * 0.866
        shape([CGPoint(x: c.x - side / 2, y: c.y + h / 2), CGPoint(x: c.x, y: c.y - h / 2), CGPoint(x: c.x + side / 2, y: c.y + h / 2)],
              color ?? (done ? Theme.done : Theme.open), filled: done, line: 1.4)
    }

    /// Ein Dreieck aus drei kleinen, eines in jeder Ecke. Das erste sitzt in der einzelnen Ecke, wenn die Spitze oben ist,
    /// sonst links oben.
    private static func parts(_ slots: [Slot], x: CGFloat, bottom: CGFloat, side: CGFloat, tipUp: Bool, line: CGFloat, small: Bool = false) {
        let part = side * 0.46, h = side * 0.866, ph = part * 0.866, top = bottom - h
        let left = x, middle = x + (side - part) / 2, right = x + side - part
        let places = tipUp ? [(middle, top + ph), (left, bottom), (right, bottom)] : [(left, top + ph), (right, top + ph), (middle, bottom)]
        for (slot, place) in zip(slots, places) {
            // Im Kreis wäre ein Umriss zu fein: Freies ist dort nur angedeutet.
            if small, slot == .free {
                shape(corners(place.0, place.1, part, tipUp), Theme.faint, line: line)
            } else {
                triangle(slot, x: place.0, bottom: place.1, side: part, tipUp: tipUp, line: line)
            }
        }
    }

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
    /// offen blau, erledigt grün, noch frei nur ein blauer Umriss. Sind die drei geschafft, werden sie zu einer Fläche mit Haken.
    /// Ein Todo mit Untertodos setzt sich aus drei kleinen zusammen, je Untertodo eines, bis es abgehakt ist.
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
                    parts(steps, x: x, bottom: bottom, side: badgeSide, tipUp: i % 2 == 0, line: 0.9)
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
        case .open, .free: Theme.open
        case .focus: Theme.late
        case .done, .trio: Theme.done
        }
        shape(corners(x, bottom, side, tipUp), color, filled: slot != .free, line: line)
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
