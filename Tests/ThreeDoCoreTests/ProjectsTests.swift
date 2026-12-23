import Foundation
import Testing
@testable import ThreeDoCore

@Suite struct Projekte {
    @Test func eintragenAendernSortierenEntfernen() throws {
        var p = Projects()
        p.add(" Kurs  neu ")
        p.add("Website")
        p.add("Buch")
        let empty = p.add("  ")
        #expect(!empty && p.items.map(\.title) == ["Kurs neu", "Website", "Buch"])
        let id = p.items.map(\.id)
        p.move(id: id[2], onto: id[0])
        #expect(p.items.map(\.title) == ["Buch", "Kurs neu", "Website"])
        p.rename(id: id[1], to: "Seite")
        let blank = p.rename(id: id[1], to: " ")
        p.remove(id: id[0])
        #expect(!blank && p.items.map(\.title) == ["Buch", "Seite"] && !p.contains(id[0]))
        let again = try JSONDecoder().decode(Projects.self, from: JSONEncoder().encode(p))
        #expect(again == p)
    }

    @Test func zugeklapptNurDieUeberschrift() {
        let p = Projects(["a", "b"])
        #expect(ListItem.items(for: p, open: false, offset: 0) == [.section(.projects, count: 2, open: false)])
        #expect(ListItem.items(for: p, open: true, offset: 0) == [.section(.projects, count: 2, open: true)] + p.items.map { .project($0, top: true) } + [.addProject(above: 0, below: 0)])
    }

    @Test func langeListeZeigtEinenAusschnitt() {
        let p = Projects((0..<13).map { "p\($0)" })
        func rows(_ offset: Int, all: Int? = nil) -> [ListItem] { ListItem.items(for: p, open: true, offset: offset, all: all) }
        let top = rows(-4), end = rows(99), all = rows(3, all: 40)
        // Überschrift, zehn Projekte, Strich, Eingabe, Knopf.
        #expect(top.count == 14 && top[1] == .project(p.items[0], top: true) && top[6] == .line && top[7] == .project(p.items[5], top: false))
        #expect(top.suffix(2) == [.addProject(above: 0, below: 3), .all(count: 13, shown: false)])
        #expect(end[1] == .project(p.items[3], top: true) && end[3] == .line && end[11] == .project(p.items[12], top: false))
        #expect(end.suffix(2) == [.addProject(above: 3, below: 0), .all(count: 13, shown: false)])
        // Passen nicht alle auf den Bildschirm, rollt auch diese Ansicht.
        #expect(rows(3, all: 12)[1] == .project(p.items[1], top: true) && ListItem.lastOffset(p, all: 12) == 1)
        #expect(all.count == 17 && all.suffix(2) == [.addProject(above: 0, below: 0), .all(count: 13, shown: true)])
    }

    @Test func strichErstAbDemSechsten() {
        func items(_ n: Int) -> [ListItem] { ListItem.items(for: Projects((0..<n).map { "p\($0)" }), open: true, offset: 0) }
        #expect(!items(5).contains(.line) && items(6)[6] == .line && items(10).last == .addProject(above: 0, below: 0))
    }

    @Test func alterUndNachgetragenesDatum() throws {
        let ages = ["2026-12-23", "2026-12-22", "2026-12-10", "2026-12-09", "2026-11-20", "2026-09-01", "2025-12-23", "2024-01-01"]
            .map { Project(title: "p", since: $0).age(today: "2026-12-23") }
        #expect(ages == ["today", "1 day", "13 days", "2 weeks", "4 weeks", "3 months", "1 year", "2 years"])
        // Eine Datei aus der ersten Fassung kennt noch kein Datum.
        var old = try JSONDecoder().decode(Projects.self, from: Data(#"{"items":[{"id":"1","title":"alt"}]}"#.utf8))
        old.add("neu", on: "2026-12-24")
        let filled = old.fillDates("2026-12-23"), again = old.fillDates("2026-12-30")
        #expect(filled && !again && old.items.map(\.since) == ["2026-12-23", "2026-12-24"])
    }

    @Test func hoechstensDreiMarkiertUndDieStehenOben() throws {
        var p = Projects(["a", "b", "c", "d", "e"])
        let id = Dictionary(uniqueKeysWithValues: p.items.map { ($0.title, $0.id) })
        for t in ["d", "b", "e"] { p.toggleMark(id: id[t]!) }
        #expect(p.items.map(\.title) == ["d", "b", "e", "a", "c"] && p.marked.count == 3)
        let fourth = p.toggleMark(id: id["a"]!)
        // Markierte und übrige bleiben beim Ziehen unter sich.
        let across = p.move(id: id["a"]!, onto: id["d"]!), inside = p.move(id: id["e"]!, onto: id["d"]!)
        #expect(!fourth && !across && inside && p.items.map(\.title) == ["e", "d", "b", "a", "c"])
        p.toggleMark(id: id["e"]!)
        #expect(p.items.map(\.title) == ["d", "b", "e", "a", "c"] && p.marked.map(\.title) == ["d", "b"])
        let again = try JSONDecoder().decode(Projects.self, from: JSONEncoder().encode(p))
        #expect(again == p)
        // Ausgeschaltet darf frei sortiert werden, beim Einschalten rücken die markierten wieder nach oben.
        #expect(p.unmarked.marked.isEmpty && p.unmarked.items.map(\.id) == p.items.map(\.id))
        p.move(id: id["c"]!, onto: id["d"]!, grouped: false)
        let sorted = p.groupMarked(), twice = p.groupMarked()
        #expect(sorted && !twice && p.items.map(\.title) == ["d", "b", "c", "e", "a"])
    }

    @Test func markierteStehenAufFreienPlaetzen() throws {
        var p = Projects(["a", "b", "c"]), plan = DayPlan(day: "2026-12-24")
        p.toggleMark(id: p.items[0].id)
        p.toggleMark(id: p.items[1].id)
        let a = p.items[0], b = p.items[1]
        func rows(keepsAdd: Bool = false) -> [ListItem] { ListItem.items(for: plan, suggestions: p.suggestions(for: plan), keepsAdd: keepsAdd) }
        #expect(rows() == [.suggestion(a), .suggestion(b), .add])
        // Ein Todo für das Projekt nimmt den Vorschlag weg, auch wenn es schon erledigt ist.
        plan.add("für b", project: b.id)
        plan.toggle(id: plan.todos[0].id)
        #expect(rows() == [.todo(plan.todos[0]), .suggestion(a), .add])
        plan.add("frei")
        #expect(rows().last == .suggestion(a) && rows(keepsAdd: true).last == .add)
        let saved = try JSONDecoder().decode(DayPlan.self, from: JSONEncoder().encode(plan))
        #expect(saved == plan && saved.todos.map(\.project) == [b.id, nil])
        plan.add("drittes")
        #expect(rows().prefix(3).allSatisfy { if case .todo = $0 { true } else { false } } && !rows().contains(.suggestion(a)))
        plan.roll(to: "2026-12-25")
        #expect(rows() == [.suggestion(a), .suggestion(b), .add])
    }
}
