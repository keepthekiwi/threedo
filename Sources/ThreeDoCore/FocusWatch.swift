import Foundation

/// Fragt nach einer zufälligen Zeit "Fokus?", wenn seit der letzten Prüfung nichts abgehakt wurde.
/// Gefragt wird nur, solange eines der drei Todos des Tages offen ist.
public struct FocusWatch: Sendable {
    /// Minuten bis zur nächsten Prüfung. Nach einem Klick auf die Frage gilt `again`, sonst `first`.
    public var first: ClosedRange<Int> = 45...90
    public var again: ClosedRange<Int> = 40...60

    /// Wann das nächste Mal geprüft wird. `nil`, solange die Frage steht oder die Funktion aus ist.
    public private(set) var due: Date?
    public private(set) var isAsking = false
    private var ticked = false
    private var usesAgain = false

    public init() {}

    /// Schaltet ein oder beginnt von vorn, zum Beispiel nach geänderten Zeiten oder an einem neuen Tag.
    public mutating func start(at now: Date) { schedule(again: false, now) }

    public mutating func stop() {
        due = nil
        isAsking = false
    }

    /// Ein Todo wurde abgehakt. Eine offene Frage hat sich damit erledigt.
    public mutating func didTick(at now: Date) {
        ticked = true
        if isAsking { schedule(again: false, now) }
    }

    /// Kein Todo des Tages ist mehr offen: Dann gibt es nichts zu fragen.
    public mutating func planChanged(_ plan: DayPlan, at now: Date) {
        if isAsking, !Self.needsFocus(plan) { schedule(again: false, now) }
    }

    /// Ruft die App auf, sobald `due` erreicht ist.
    public mutating func check(_ plan: DayPlan, at now: Date) {
        guard let due, now >= due else { return }
        if ticked || !Self.needsFocus(plan) { return schedule(again: false, now) }
        isAsking = true
        self.due = nil
    }

    /// Klick auf die Frage.
    public mutating func answer(at now: Date) {
        if isAsking { schedule(again: true, now) }
    }

    /// Der Mac ist aufgewacht. War die Prüfung im Schlaf fällig, beginnt die Zeit neu: Geschlafen heißt nicht abgelenkt.
    public mutating func didWake(at now: Date) {
        if let due, now >= due { schedule(again: usesAgain, now) }
    }

    private static func needsFocus(_ plan: DayPlan) -> Bool { plan.base.contains { !$0.done } }

    private mutating func schedule(again: Bool, _ now: Date) {
        usesAgain = again
        isAsking = false
        ticked = false
        let range = again ? self.again : first
        due = now.addingTimeInterval(Double.random(in: Double(range.lowerBound)...Double(range.upperBound)) * 60)
    }

    /// Macht aus zwei eingegebenen Zahlen einen gültigen Bereich: 1 Minute bis 8 Stunden, der kleinere Wert zuerst.
    public static func range(_ a: Int, _ b: Int) -> ClosedRange<Int> {
        let x = min(max(a, 1), 480), y = min(max(b, 1), 480)
        return min(x, y)...max(x, y)
    }
}
