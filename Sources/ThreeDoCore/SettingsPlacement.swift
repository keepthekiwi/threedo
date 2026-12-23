import CoreGraphics
import Foundation

/// Wo das Fenster der Einstellungen erscheint: unter der Anzeige (Insel oder Widget), damit es sie nicht verdeckt.
/// Die Stelle wird einmal beim Öffnen berechnet. Ändert die Anzeige danach ihre Größe, bleibt das Fenster stehen.
/// Koordinaten wie bei macOS: y wächst nach oben.
public enum SettingsPlacement {
    /// Abstand zwischen Anzeige und Fenster.
    public static let gap: CGFloat = 10

    /// `tool` ist der Platz der Anzeige, `size` die Größe des Fensters, `area` der nutzbare Teil des Bildschirms.
    /// Reihenfolge: darunter, sonst darüber, sonst rechts oder links daneben. Passt nichts davon,
    /// steht das Fenster am unteren Rand und überdeckt die Anzeige so wenig wie möglich.
    public static func frame(tool: CGRect, size: CGSize, area: CGRect, gap: CGFloat = gap) -> CGRect {
        // Waagerecht mittig unter der Anzeige, aber ganz auf dem Bildschirm.
        let centeredX = clampX(tool.midX - size.width / 2, size, area)
        // Senkrecht oben bündig mit der Anzeige, aber ganz auf dem Bildschirm (für die Stellen daneben).
        let alignedY = clampY(tool.maxY - size.height, size, area)

        let below = tool.minY - gap - size.height
        if below >= area.minY, below + size.height <= area.maxY {
            return rect(centeredX, below, size)
        }
        let above = tool.maxY + gap
        if above >= area.minY, above + size.height <= area.maxY {
            return rect(centeredX, above, size)
        }
        let right = tool.maxX + gap
        if right >= area.minX, right + size.width <= area.maxX {
            return rect(right, alignedY, size)
        }
        let left = tool.minX - gap - size.width
        if left >= area.minX, left + size.width <= area.maxX {
            return rect(left, alignedY, size)
        }
        return rect(centeredX, clampY(below, size, area), size)
    }

    /// Hält das Fenster waagerecht auf dem Bildschirm. Ist es breiter als der Bildschirm, bleibt der linke Rand sichtbar.
    private static func clampX(_ x: CGFloat, _ size: CGSize, _ area: CGRect) -> CGFloat {
        max(min(x, area.maxX - size.width), area.minX)
    }

    /// Hält das Fenster senkrecht auf dem Bildschirm. Ist es höher als der Bildschirm, bleibt der obere Rand sichtbar.
    private static func clampY(_ y: CGFloat, _ size: CGSize, _ area: CGRect) -> CGFloat {
        min(max(y, area.minY), area.maxY - size.height)
    }

    private static func rect(_ x: CGFloat, _ y: CGFloat, _ size: CGSize) -> CGRect {
        CGRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height)
    }
}
