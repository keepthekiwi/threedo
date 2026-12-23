import CoreGraphics
import Foundation
import Testing
@testable import ThreeDoCore

private func day(_ key: String, _ titles: String..., done: Int = 0) -> DayPlan {
    DayPlan(day: key, todos: titles.enumerated().map { Todo(id: "\(key)-\($1)", title: $1, done: $0 < done) })
}

@Suite struct Verlauf {
    @Test func hebtTageGeordnetUndEinmalAuf() {
        var h = History(days: [day("2026-12-22", "b"), day("2026-12-20", "a"), day("2026-12-21")])
        #expect(h.days.map(\.day) == ["2026-12-20", "2026-12-22"])
        h.record(day("2026-12-22", "b", "c"))
        #expect(h.days.count == 2 && h.day("2026-12-22")?.todos.count == 2)
        h.record(day("2026-12-22"))
        #expect(h.days.map(\.day) == ["2026-12-20"])
    }

    @Test func nachtragenIstUmkehrbarUndLaesstErledigtesStehen() {
        var h = History(days: [day("2026-12-22", "am Tag", "offen", done: 1)])
        let onTime = h.toggleLate(day: "2026-12-22", id: "2026-12-22-am Tag")
        #expect(!onTime && h.days[0].todos[0].done && !h.days[0].todos[0].late)
        let late = h.toggleLate(day: "2026-12-22", id: "2026-12-22-offen")
        #expect(late && h.days[0].todos[1].done && h.days[0].todos[1].late)
        #expect(Tally(h.days) .text == "2 of 2 done, 1 marked later")
        h.toggleLate(day: "2026-12-22", id: "2026-12-22-offen")
        #expect(!h.days[0].todos[1].done && !h.days[0].todos[1].late && Tally(h.days).text == "1 of 2 done")
        let unknown = h.toggleLate(day: "2026-12-01", id: "x")
        #expect(!unknown)
    }

    @Test func alteDateiOhneNachtragLaesstSichLesen() throws {
        let old = #"{"day":"2026-12-23","todos":[{"done":true,"extra":false,"id":"1","title":"a"}]}"#
        let plan = try JSONDecoder().decode(DayPlan.self, from: Data(old.utf8))
        #expect(plan.todos == [Todo(id: "1", title: "a", done: true)])
        let again = try JSONDecoder().decode(DayPlan.self, from: JSONEncoder().encode(plan))
        #expect(again == plan)
    }

    @Test func verlaufInDatei() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = HistoryFile(url: dir.appendingPathComponent("verlauf.json"))
        #expect(file.load() == nil)
        var h = History(days: [day("2026-12-22", "a")])
        h.toggleLate(day: "2026-12-22", id: "2026-12-22-a")
        try file.save(h)
        #expect(file.load() == h)
    }
}

@Suite struct Zeitraum {
    let today = "2026-12-23" // Mittwoch

    @Test func grenzen() {
        #expect(Period.days.range(today: today, offset: 0) == "2026-12-17"..."2026-12-23")
        #expect(Period.days.range(today: today, offset: -1) == "2026-12-10"..."2026-12-16")
        #expect(Period.week.range(today: today, offset: 0) == "2026-12-21"..."2026-12-27")
        #expect(Period.week.range(today: today, offset: -1) == "2026-12-14"..."2026-12-20")
        #expect(Period.month.range(today: today, offset: 0) == "2026-12-01"..."2026-12-31")
        #expect(Period.month.range(today: today, offset: -10) == "2026-02-01"..."2026-02-28")
        #expect(Period.quarter.range(today: today, offset: 0) == "2026-10-01"..."2026-12-31")
        #expect(Period.quarter.range(today: "2027-02-10", offset: -1) == "2026-10-01"..."2026-12-31")
        #expect(Period.year.range(today: today, offset: -2) == "2024-01-01"..."2024-12-31")
    }

    @Test func wocheBeginntAmMontag() {
        #expect(Days.monday(of: "2026-12-21") == "2026-12-21" && Days.monday(of: "2026-12-27") == "2026-12-21")
        #expect(Days.weekday("2026-12-21") == "Monday" && Days.weekday("2026-12-27") == "Sunday")
        #expect(Days.weekTitle("2026-12-21", today: today) == "This week · Week 52")
        #expect(Days.weekTitle("2026-12-20", today: today) == "Last week · Week 51")
        #expect(Days.weekTitle("2026-12-13", today: today) == "Week 50")
        // Der 1. Januar 2027 ist ein Freitag und gehört noch zur Woche 53.
        #expect(Days.week("2027-01-01") == 53 && Days.week("2027-01-04") == 1)
    }

    @Test func titel() {
        #expect(Period.days.title(today: today, offset: 0) == "Last 7 days")
        #expect(Period.week.title(today: today, offset: -1) == "Week 51 · December 14 – 20")
        #expect(Period.week.title(today: today, offset: -3) == "Week 49 · November 30 – December 6")
        #expect(Period.week.title(today: today, offset: 1) == "Week 53 · December 28, 2026 – January 3, 2027")
        #expect(Period.month.title(today: today, offset: -9) == "March 2026")
        #expect(Period.quarter.title(today: today, offset: 0) == "Q4 2026")
        #expect(Period.year.title(today: today, offset: 0) == "2026")
    }
}

@Suite struct Muster {
    let size = CGSize(width: 564, height: 280)

    @Test func allePassenHineinUndSindGetrenntTreffbar() {
        for n in [1, 3, 4, 20, 21, 90, 300, 1100, 2500] {
            let m = Mosaic(count: n, in: size)
            for i in 0..<n {
                let c = m.corners(i)
                for p in c { #expect(p.x >= m.line / 2 - 0.01 && p.x <= size.width - m.line / 2 + 0.01 && p.y >= 0 && p.y <= size.height) }
                let middle = CGPoint(x: (c[0].x + c[1].x + c[2].x) / 3, y: (c[0].y + c[1].y + c[2].y) / 3)
                #expect(m.index(at: middle) == i)
            }
        }
        #expect(Mosaic(count: 0, in: size).index(at: CGPoint(x: 100, y: 100)) == nil)
        // Auch ein ganzes Jahr bleibt gut zu treffen.
        #expect(Mosaic(count: 1100, in: size).side >= 13)
        // Auch im kleinen Widget passt ein Jahr mit drei Todos am Tag ganz hinein.
        let small = CGSize(width: 142, height: 78), year = Mosaic(count: 1100, in: small)
        #expect(year.corners(0).allSatisfy { $0.y >= 0 } && year.corners(1099).allSatisfy { $0.y <= small.height })
    }
}

@Suite struct BeschaedigteDateien {
    /// Von Hand geänderte Dateien dürfen die App nicht zum Absturz bringen.
    @Test func unmoeglicheWerte() throws {
        for day in ["2025-13-01", "2025-00-10", "12-23-2026", "2025-02-99", "x", ""] {
            #expect(!Days.brief(day).isEmpty && !Days.short(day).isEmpty)
        }
        let todo = try JSONDecoder().decode(Todo.self, from: Data(#"{"id":"a","title":"A","done":false,"extra":false,"mark":9223372036854775807}"#.utf8))
        var plan = DayPlan(day: "2026-12-23", todos: [todo])
        #expect(todo.mark == 0 && plan.cycleMark(id: "a"))
    }
}
