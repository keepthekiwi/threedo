import Testing
@testable import ThreeDoCore

@Suite struct Vortage {
    // 23.12.2026 ist ein Mittwoch, der Montag davor der 21.
    private let today = "2026-12-23"
    private func day(_ key: String, _ open: [String], done: [String] = []) -> DayPlan {
        DayPlan(day: key, todos: open.map { Todo(id: key + $0, title: $0) } + done.map { Todo(id: key + $0, title: $0, done: true) })
    }

    @Test func nurOffenesDerJuengsteTagZuerst() {
        var h = History(days: [day("2026-12-18", ["alt"]), day("2026-12-22", ["a", "b"], done: ["fertig"]), day(today, ["heute"])])
        #expect(h.leftOpen(before: today).map(\.todo.title) == ["a", "b", "alt"])
        h.toggleLate(day: "2026-12-22", id: "2026-12-22a")
        #expect(h.leftOpen(before: today).map(\.todo.title) == ["b", "alt"])
        // Gerade Nachgetragenes bleibt noch stehen, zählt aber nicht mehr.
        let kept = h.leftOpen(before: today, keeping: ["2026-12-22a", "2026-12-22fertig"])
        #expect(kept.map(\.todo.title) == ["a", "b", "alt"])
        #expect(ListItem.items(for: kept, today: today, open: false, offset: 0) == [.section(.past, count: 2, open: false)])
    }

    @Test func imFokusZaehltNurDerJuengsteTag() {
        func plan(_ key: String, done: Bool) -> DayPlan { DayPlan(day: key, todos: [Todo(id: "x", title: "x", done: done), Todo(id: key, title: key, done: true)]) }
        let open = History(days: ["2026-12-20", "2026-12-21", "2026-12-22"].map { plan($0, done: false) })
        #expect(open.leftOpen(before: today).map(\.day) == ["2026-12-22"])
        #expect(open.leftOpen(before: today, current: ["x"]).isEmpty)
        // Am letzten Tag geschafft: Auch die Tage davor zählen nicht mehr als offen.
        #expect(History(days: [plan("2026-12-21", done: false), plan("2026-12-22", done: true)]).leftOpen(before: today).isEmpty)
    }

    @Test func trennlinieJeWoche() {
        let past = History(days: [day("2026-12-13", ["c"]), day("2026-12-20", ["b"]), day("2026-12-21", ["a"])]).leftOpen(before: today)
        #expect(ListItem.items(for: past, today: today, open: true, offset: 0) == [
            .section(.past, count: 3, open: true),
            .week("This week · Week 52"), .past(past[0]), .week("Last week · Week 51"), .past(past[1]), .week("Week 50"), .past(past[2]),
        ])
        #expect(ListItem.items(for: [], today: today, open: true, offset: 0).last == .heading("Nothing left open"))
        #expect(Days.brief("2026-12-21") == "Mon, Dec 21")
    }

    @Test func langeListeRollt() {
        let past = History(days: (1...20).map { day(Days.adding(-$0, to: today), ["t"]) }).leftOpen(before: today)
        let last = ListItem.lastOffset(past, today: today)
        // 20 Todos und vier Wochen.
        #expect(past.count == 20 && last == 24 - ListItem.visiblePast)
        let top = ListItem.items(for: past, today: today, open: true, offset: -3), end = ListItem.items(for: past, today: today, open: true, offset: 99)
        #expect(top.count == end.count && top.last == .more(above: 0, below: 13))
        #expect(end[end.count - 2] == .past(past[19]) && end.last == .more(above: 12, below: 0))
    }
}
