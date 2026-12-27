import CoreGraphics
import Foundation

/// Wo ein neues Widget erscheint: so nah wie möglich rechts neben der Stelle, an der es angelegt wurde, ohne ein anderes
/// zu verdecken. Koordinaten wie bei macOS: y wächst nach oben.
public enum TilePlacement {
    public static let gap: CGFloat = 16

    /// Die linke obere Ecke. `near` ist der Platz der Insel oder des Widgets, `area` der nutzbare Teil des Bildschirms.
    public static func topLeft(size: CGSize, near: CGRect, area: CGRect, taken: [CGRect]) -> CGPoint {
        let left = area.minX + gap, right = max(left, area.maxX - gap - size.width)
        let top = area.maxY - gap, bottom = min(top, area.minY + gap + size.height)
        let wish = CGPoint(x: min(max(near.maxX + gap, left), right), y: min(max(near.maxY, bottom), top))
        // Etwas weniger als der volle Abstand, damit genau angrenzende Plätze nicht an Rundungen scheitern.
        let blocked = (taken + [near]).map { $0.insetBy(dx: 1 - gap, dy: 1 - gap) }
        var best: (place: CGPoint, distance: CGFloat)?
        for x in [wish.x] + Array(stride(from: left, through: right, by: 12)) {
            for y in [wish.y] + Array(stride(from: top, through: bottom, by: -12)) {
                let distance = hypot(x - wish.x, y - wish.y), frame = CGRect(x: x, y: y - size.height, width: size.width, height: size.height)
                if distance < best?.distance ?? .infinity, !blocked.contains(where: frame.intersects) { best = (CGPoint(x: x, y: y), distance) }
            }
        }
        // Ist alles belegt, liegt das neue etwas versetzt über den anderen.
        let place = best?.place ?? CGPoint(x: min(wish.x + 24 * CGFloat(taken.count), right), y: max(wish.y - 24 * CGFloat(taken.count), bottom))
        return CGPoint(x: place.x.rounded(), y: place.y.rounded())
    }
}
