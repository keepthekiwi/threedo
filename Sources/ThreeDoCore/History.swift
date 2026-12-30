import CoreGraphics
import Foundation

/// Die vergangenen Tage. Geladen wird er nur, wenn der Rückblick offen ist oder ein Tag zu Ende geht.
public struct History: Codable, Equatable, Sendable {
    /// Aufsteigend nach Tag, jeder Tag höchstens einmal, ohne leere Tage.
    public private(set) var days: [DayPlan]

    public init(days: [DayPlan] = []) {
        self.days = []
        for d in days { record(d) }
    }

    /// Hebt einen Tag auf. Gibt es ihn schon, gilt der neue Stand. Ein Tag ohne Todos wird nicht aufgehoben.
    public mutating func record(_ plan: DayPlan) {
        days.removeAll { $0.day == plan.day }
        guard !plan.todos.isEmpty else { return }
        let i = days.firstIndex { $0.day > plan.day } ?? days.count
        days.insert(plan, at: i)
    }

    /// Ein aufgehobener Tag, zum Beispiel wenn der Kalendertag auf einer Reise noch einmal beginnt.
    public func day(_ key: String) -> DayPlan? { days.first { $0.day == key } }

    /// Hakt ein offenes Todo nachträglich ab oder nimmt genau das wieder zurück.
    @discardableResult
    public mutating func toggleLate(day: String, id: String) -> Bool {
        guard let i = days.firstIndex(where: { $0.day == day }) else { return false }
        return days[i].toggleLate(id: id)
    }

    public func days(in range: ClosedRange<String>) -> [DayPlan] { days.filter { range.contains($0.day) } }
}

/// Ein Todo, das an einem vergangenen Tag offen geblieben ist.
public struct PastTodo: Equatable, Sendable {
    public let day: String
    public let todo: Todo

    public init(day: String, todo: Todo) {
        self.day = day
        self.todo = todo
    }
}

extension History {
    /// Offen Gebliebenes vor `today`, der jüngste Tag zuerst. In `keeping` stehen gerade nachgetragene, die noch zu sehen
    /// bleiben, damit sich ein Fehlklick zurücknehmen lässt. Ein Todo im Fokus steht an mehreren Tagen mit derselben Kennung:
    /// Es zählt nur sein jüngster Tag, und gar nicht, solange es heute in der Liste steht (`current`).
    public func leftOpen(before today: String, keeping: Set<String> = [], current: Set<String> = []) -> [PastTodo] {
        var seen = current
        return days.reversed().filter { $0.day < today }.flatMap { day in
            (day.base + day.extras).filter { seen.insert($0.id).inserted }
                .filter { !$0.done || ($0.late && keeping.contains($0.id)) }.map { PastTodo(day: day.day, todo: $0) }
        }
    }
}

/// Wie viele Todos erledigt sind.
public struct Tally: Equatable, Sendable {
    public var total = 0, done = 0, late = 0

    public init(_ days: [DayPlan]) {
        for todo in days.lazy.flatMap(\.todos) {
            total += 1
            if todo.done { done += 1 }
            if todo.done, todo.late { late += 1 }
        }
    }

    public var text: String {
        guard total > 0 else { return "" }
        return L("\(done) of \(total) done", "\(done) von \(total) erledigt") + (late > 0 ? L(", \(late) marked later", ", \(late) nachgetragen") : "")
    }
}

/// Rechnen mit Kalendertagen wie "2026-12-23". Wochen beginnen am Montag.
public enum Days {
    private static let calendar: Calendar = {
        var c = Calendar(identifier: .iso8601)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }()
    private static let monthsEN = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    private static let weekdaysEN = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    private static let monthsDE = ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"]
    private static let weekdaysDE = ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]

    static func parts(_ key: String) -> (year: Int, month: Int, day: Int) {
        let p = key.split(separator: "-").compactMap { Int($0) }
        // Von Hand geänderte Dateien können unmögliche Tage enthalten.
        return p.count == 3 && (1...12).contains(p[1]) && (1...31).contains(p[2]) ? (p[0], p[1], p[2]) : (2000, 1, 1)
    }

    static func key(year: Int, month: Int, day: Int) -> String { String(format: "%04d-%02d-%02d", year, month, day) }

    private static func date(_ key: String) -> Date {
        let p = parts(key)
        return calendar.date(from: DateComponents(year: p.year, month: p.month, day: p.day)) ?? .distantPast
    }

    public static func adding(_ n: Int, to key: String) -> String {
        DayPlan.dayKey(calendar.date(byAdding: .day, value: n, to: date(key)) ?? date(key), timeZone: calendar.timeZone)
    }

    public static func count(from a: String, to b: String) -> Int { calendar.dateComponents([.day], from: date(a), to: date(b)).day ?? 0 }

    /// 0 ist Montag, 6 ist Sonntag.
    static func weekdayIndex(_ key: String) -> Int { (calendar.component(.weekday, from: date(key)) + 5) % 7 }
    public static func weekday(_ key: String) -> String { L(weekdaysEN[weekdayIndex(key)], weekdaysDE[weekdayIndex(key)]) }
    public static func monday(of key: String) -> String { adding(-weekdayIndex(key), to: key) }
    public static func week(_ key: String) -> Int { calendar.component(.weekOfYear, from: date(key)) }
    static func monthName(_ month: Int) -> String { L(monthsEN[month - 1], monthsDE[month - 1]) }

    /// "December 23", "23. Dezember"
    public static func short(_ key: String) -> String {
        let p = parts(key)
        return L("\(monthName(p.month)) \(p.day)", "\(p.day). \(monthName(p.month))")
    }

    /// "Mon, Dec 21", "Mo 21.12."
    public static func brief(_ key: String) -> String {
        let p = parts(key)
        return L("\(weekday(key).prefix(3)), \(monthName(p.month).prefix(3)) \(p.day)", "\(weekday(key).prefix(2)) \(p.day).\(p.month).")
    }

    /// "December 17 – 23", "17. – 23. Dezember", nur bei Bedarf mit zweitem Monat und Jahr.
    static func span(_ range: ClosedRange<String>, today: String) -> String {
        let a = parts(range.lowerBound), b = parts(range.upperBound)
        let comma = L(",", ""), sameMonth = a.month == b.month && a.year == b.year
        let year = b.year != parts(today).year || a.year != b.year ? "\(comma) \(b.year)" : ""
        if a.year != b.year { return "\(short(range.lowerBound))\(comma) \(a.year) – \(short(range.upperBound))\(year)" }
        guard sameMonth else { return "\(short(range.lowerBound)) – \(short(range.upperBound))\(year)" }
        return L("\(short(range.lowerBound)) – \(b.day)", "\(a.day). – \(short(range.upperBound))") + year
    }

    /// "This week · Week 52", "Diese Woche · KW 52"
    public static func weekTitle(_ key: String, today: String) -> String {
        let monday = monday(of: key), current = self.monday(of: today)
        let name = monday == current ? L("This week · ", "Diese Woche · ") : monday == adding(-7, to: current) ? L("Last week · ", "Letzte Woche · ") : ""
        return name + L("Week \(week(key))", "KW \(week(key))")
    }
}

/// Zeiträume des Rückblicks. `offset` 0 ist der laufende, -1 der davor.
public enum Period: Int, CaseIterable, Sendable {
    case days, week, month, quarter, year

    public func range(today: String, offset: Int) -> ClosedRange<String> {
        let t = Days.parts(today)
        /// `length` Monate ab dem Monat `index`, gezählt seit dem Jahr null.
        func months(_ index: Int, _ length: Int) -> ClosedRange<String> {
            func first(_ i: Int) -> String { Days.key(year: i / 12, month: i % 12 + 1, day: 1) }
            return first(index)...Days.adding(-1, to: first(index + length))
        }
        switch self {
        case .days:
            let end = Days.adding(7 * offset, to: today)
            return Days.adding(-6, to: end)...end
        case .week:
            let start = Days.adding(7 * offset, to: Days.monday(of: today))
            return start...Days.adding(6, to: start)
        case .month: return months(t.year * 12 + t.month - 1 + offset, 1)
        case .quarter: return months((t.year * 4 + (t.month - 1) / 3 + offset) * 3, 3)
        case .year: return months((t.year + offset) * 12, 12)
        }
    }

    public func title(today: String, offset: Int) -> String {
        let range = range(today: today, offset: offset), p = Days.parts(range.lowerBound)
        switch self {
        case .days: return offset == 0 ? L("Last 7 days", "Letzte 7 Tage") : Days.span(range, today: today)
        case .week: return L("Week", "KW") + " \(Days.week(range.lowerBound)) · \(Days.span(range, today: today))"
        case .month: return "\(Days.monthName(p.month)) \(p.year)"
        case .quarter: return L("Q\((p.month - 1) / 3 + 1) \(p.year)", "\((p.month - 1) / 3 + 1). Quartal \(p.year)")
        case .year: return "\(p.year)"
        }
    }

    /// Beschriftung für den laufenden Zeitraum.
    public var label: String {
        switch self {
        case .days: L("7 days", "7 Tage")
        case .week: L("This week", "Diese Woche")
        case .month: L("This month", "Dieser Monat")
        case .quarter: L("This quarter", "Dieses Quartal")
        case .year: L("This year", "Dieses Jahr")
        }
    }
}

/// Lückenloses Muster aus Dreiecken, abwechselnd auf der Grundseite und auf der Spitze. Die y-Achse zeigt nach unten.
public struct Mosaic: Equatable, Sendable {
    public let count: Int, columns: Int
    /// Seitenlänge und Linienstärke. Die Linie rundet die Ecken und gehört zur sichtbaren Form.
    public let side: CGFloat, line: CGFloat
    private let step: CGFloat, rowStep: CGFloat, origin: CGPoint

    /// Wählt die Dreiecke so groß wie möglich, dass alle in `size` passen, aber nicht größer als `maxSide`.
    public init(count: Int, in size: CGSize, maxSide: CGFloat = 52) {
        var side = maxSide, line: CGFloat = 0, step: CGFloat = 1, rowStep: CGFloat = 1, columns = 1, rows = 1
        while true {
            // Unter drei Punkten Seitenlänge rücken die Dreiecke enger zusammen, damit auch ein volles Jahr Platz hat.
            let thinnest: CGFloat = side < 3 ? 0.3 : 0.8
            line = max(thinnest, side * 0.1)
            let distance = line + max(thinnest, side * 0.07)
            step = side / 2 + distance / 0.866
            rowStep = side * 0.866 + distance
            columns = max(1, Int((size.width - side - line) / step) + 1)
            rows = max(1, (count + columns - 1) / columns)
            if CGFloat(rows - 1) * rowStep + side * 0.866 + line <= size.height || side <= 1 { break }
            side -= 0.5
        }
        self.count = count
        self.columns = columns
        self.side = side
        self.line = line
        self.step = step
        self.rowStep = rowStep
        let width = CGFloat(min(count, columns) - 1) * step + side, height = CGFloat(rows - 1) * rowStep + side * 0.866
        origin = CGPoint(x: (size.width - width) / 2, y: (size.height - height) / 2)
    }

    public func corners(_ i: Int) -> [CGPoint] {
        let row = i / columns, column = i % columns
        let x = origin.x + CGFloat(column) * step, top = origin.y + CGFloat(row) * rowStep, bottom = top + side * 0.866
        let up = (row + column) % 2 == 0
        return [CGPoint(x: x, y: up ? bottom : top), CGPoint(x: x + side / 2, y: up ? top : bottom), CGPoint(x: x + side, y: up ? bottom : top)]
    }

    /// Ein Zusatz steht kleiner in der Mitte seines Feldes.
    public func smallCorners(_ i: Int) -> [CGPoint] {
        let c = corners(i), x = (c[0].x + c[1].x + c[2].x) / 3, y = (c[0].y + c[1].y + c[2].y) / 3
        return c.map { CGPoint(x: x + ($0.x - x) * 0.5, y: y + ($0.y - y) * 0.5) }
    }

    public func index(at p: CGPoint) -> Int? {
        (0..<count).first { i in
            let c = corners(i)
            func cross(_ a: CGPoint, _ b: CGPoint) -> CGFloat { (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) }
            let d = [cross(c[0], c[1]), cross(c[1], c[2]), cross(c[2], c[0])]
            return d.allSatisfy { $0 >= 0 } || d.allSatisfy { $0 <= 0 }
        }
    }
}
