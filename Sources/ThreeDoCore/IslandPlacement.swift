import CoreGraphics

/// Wo die Insel am oberen Bildschirmrand sitzt. Koordinaten wie bei macOS: y wächst nach oben.
public enum IslandPlacement {
    public static let gap: CGFloat = 6
    /// Höher ist nur die aufgeklappte Insel des Nachbarn. Ihr weicht ThreeDo nicht aus, sie klappt gleich wieder zu.
    public static let restHeight: CGFloat = 60

    /// Linker Rand: rechts neben der Insel des Nachbarn, sonst rechts neben der Kamera-Aussparung, sonst mittig.
    public static func x(width: CGFloat, screen: CGRect, notchMaxX: CGFloat?, neighborMaxX: CGFloat?) -> CGFloat {
        let edge = [notchMaxX, neighborMaxX].compactMap { $0 }.max()
        let x = edge.map { $0 + gap } ?? (screen.midX - width / 2)
        return max(screen.minX, min(x, screen.maxX - width)).rounded()
    }

    /// Ist der Nachbar so breit, dass die Insel rechts nicht mehr daneben passt, hängt sie in einer zweiten Reihe unter ihm.
    /// `width` ist die ganze Breite in Ruhe, auch mit angeheftetem Task.
    public static func isBelow(width: CGFloat, screen: CGRect, neighborMaxX: CGFloat?) -> Bool {
        neighborMaxX.map { $0 + gap + width > screen.maxX } ?? false
    }

    /// Rechter Rand der zugeklappten Nachbar-Insel auf diesem Bildschirm, `nil` ohne Nachbar.
    public static func neighborMaxX(windows: [CGRect], screen: CGRect) -> CGFloat? {
        windows.filter { abs($0.maxY - screen.maxY) < 2 && $0.height <= restHeight && $0.width > 1 && screen.contains(CGPoint(x: $0.midX, y: $0.midY)) }
            .map(\.maxX).max()
    }

    /// Wie oben. Ist die Insel des Nachbarn gerade aufgeklappt, gilt der Rand von vorher, sonst rutschte ThreeDo dahinter.
    public static func neighborMaxX(windows: [CGRect], screen: CGRect, last: CGFloat?) -> CGFloat? {
        if let closed = neighborMaxX(windows: windows, screen: screen) { return closed }
        let open = windows.contains { abs($0.maxY - screen.maxY) < 2 && $0.width > 1 && screen.contains(CGPoint(x: $0.midX, y: $0.midY)) }
        return open ? last : nil
    }
}
