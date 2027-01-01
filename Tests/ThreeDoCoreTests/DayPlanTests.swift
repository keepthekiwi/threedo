import CoreGraphics
import Foundation
import Testing
@testable import ThreeDoCore

private func plan(_ titles: String...) -> DayPlan {
    var p = DayPlan(day: "2026-12-23")
    for t in titles { p.add(t) }
    return p
}

@Suite struct Regel {
    @Test func viertesTodoWirdAbgelehnt() {
        var p = plan("a", "b", "c")
        #expect(!p.canAdd)
        let added = p.add("d")
        #expect(!added)
        #expect(p.todos.map(\.title) == ["a", "b", "c"])
    }

    @Test func einesAbgehaktEinesNeuAlsZusatz() {
        var p = plan("a", "b", "c")
        p.toggle(id: p.todos[1].id)
        let first = p.add("d")
        let second = p.add("e")
        #expect(first && !second)
        #expect(p.base.map(\.title) == ["a", "b", "c"])
        #expect(p.extras.map(\.title) == ["d"])
    }

    @Test func abgehakterZusatzMachtWiederPlatz() {
        var p = plan("a", "b", "c")
        p.toggle(id: p.todos[0].id)
        p.add("d")
        p.toggle(id: p.extras[0].id)
        let added = p.add("e")
        #expect(added && p.extras.map(\.title) == ["d", "e"])
    }

    @Test func hakenZuruecknehmenNurWennPlatzIst() {
        var p = plan("a", "b", "c")
        let id = p.todos[0].id
        p.toggle(id: id)
        let back = p.toggle(id: id)
        #expect(back && p.openCount == 3)
        p.toggle(id: id)
        p.add("d")
        // Bei einem der drei des Tages geht es immer, auch wenn dann vier offen sind.
        let main = p.toggle(id: id)
        #expect(main && p.openCount == 4)
        // Bei einem Zusatz nur, wenn weniger als drei offen sind.
        let extra = p.extras[0].id
        p.toggle(id: extra)
        let blocked = p.toggle(id: extra)
        #expect(!blocked && p.openCount == 3)
        p.toggle(id: id)
        let free = p.toggle(id: extra)
        #expect(free && p.openCount == 3)
    }

    @Test func vorDemDrittenTodoIstNichtsEinZusatz() {
        var p = plan("a")
        p.toggle(id: p.todos[0].id)
        p.add("b")
        p.add("c")
        #expect(p.extras.isEmpty)
        let added = p.add("d")
        #expect(added && p.extras.count == 1)
    }

    /// Zehntausend zufällige Schritte: Über drei offene geht es nur durch die drei des Tages.
    @Test func regelHaeltBeiZufaelligenSchritten() {
        var rng = SystemRandomNumberGenerator()
        var p = DayPlan(day: "0")
        for step in 0..<10_000 {
            let before = p
            let id = p.todos.randomElement(using: &rng)?.id ?? ""
            switch Int.random(in: 0..<10, using: &rng) {
            case 0..<5: p.add("t\(step)")
            case 5..<8: p.toggle(id: id)
            case 8: Bool.random(using: &rng) ? p.remove(id: id) : { p.move(id: id, onto: p.todos.randomElement()?.id ?? "") }()
            default: if step % 50 == 0 { p.roll(to: "\(step)") }
            }
            #expect(p.openCount <= max(3, before.openCount) || p.base.count { !$0.done } == before.base.count { !$0.done } + 1)
            #expect(p.base.count <= 3 && p.extras.count { !$0.done } <= 3)
        }
    }

    @Test func umsortierenBleibtInDerGruppe() {
        var p = plan("a", "b", "c")
        p.toggle(id: p.todos[0].id)
        p.add("d")
        p.toggle(id: p.todos[1].id)
        p.add("e")
        func id(_ t: String) -> String { p.todos.first { $0.title == t }!.id }
        p.move(id: id("a"), onto: id("c"))
        #expect(p.base.map(\.title) == ["b", "c", "a"] && p.base[2].done)
        p.move(id: id("a"), onto: id("b"))
        #expect(p.base.map(\.title) == ["a", "b", "c"])
        p.move(id: id("e"), onto: id("d"))
        #expect(p.extras.map(\.title) == ["e", "d"])
        let before = p
        let crossed = p.move(id: id("e"), onto: id("a"))
        #expect(!crossed && p == before)
    }

    @Test func untertodosBleibenBeimUmsortierenInIhremTodo() {
        var p = plan("a", "b")
        for t in ["a1", "a2", "a3"] { p.addStep(t, to: p.todos[0].id) }
        p.addStep("b1", to: p.todos[1].id)
        let a = p.todos[0].steps.map(\.id), b = p.todos[1].steps[0].id
        p.toggleStep(id: a[0])
        let down = p.move(id: a[0], onto: a[2])
        #expect(down && p.todos[0].steps.map(\.title) == ["a2", "a3", "a1"] && p.todos[0].steps.map(\.done) == [false, false, true])
        let up = p.move(id: a[0], onto: a[1])
        #expect(up && p.todos[0].steps.map(\.id) == [a[0], a[1], a[2]])
        let before = p
        let moved = [p.move(id: a[0], onto: b), p.move(id: a[0], onto: p.todos[1].id), p.move(id: p.todos[1].id, onto: a[0]), p.move(id: a[0], onto: a[0])]
        #expect(moved == [false, false, false, false] && p == before)
    }

    @Test func textWirdBereinigt() {
        var p = plan("  Rechnung\n schreiben \t")
        #expect(p.todos[0].title == "Rechnung schreiben")
        let empty = p.add(" \n ")
        let renamed = p.rename(id: p.todos[0].id, to: "  ")
        #expect(!empty && !renamed && p.todos.count == 1)
        #expect(DayPlan.clean(String(repeating: "x", count: 500))?.count == DayPlan.maxTitleLength)
    }
}

@Suite struct Tageswechsel {
    @Test func neuerTagBeginntLeer() {
        var p = plan("a", "b", "c")
        p.toggle(id: p.todos[0].id)
        p.add("d")
        let rolled = p.roll(to: "2026-12-24")
        #expect(rolled && p.todos.isEmpty)
        #expect(p.canAdd && !p.nextIsExtra)
    }

    @Test func gleicherTagAendertNichts() {
        var p = plan("a")
        p.toggle(id: p.todos[0].id)
        let rolled = p.roll(to: "2026-12-23")
        #expect(!rolled && p.todos.count == 1)
    }

    @Test func tagNachOrtszeit() {
        let date = Date(timeIntervalSince1970: 1_798_068_600) // 2026-12-23 23:30 UTC
        #expect(DayPlan.dayKey(date, timeZone: TimeZone(identifier: "UTC")!) == "2026-12-23")
        #expect(DayPlan.dayKey(date, timeZone: TimeZone(identifier: "Asia/Tokyo")!) == "2026-12-24")
    }
}

@Suite struct Liste {
    @Test func leererTagZeigtDreiPlaetze() {
        #expect(ListItem.items(for: plan()) == [.add, .free, .free])
    }

    @Test func vollerTagHatKeineZeileZumHinzufuegen() {
        let p = plan("a", "b", "c")
        #expect(ListItem.items(for: p) == p.todos.map(ListItem.todo))
    }

    @Test func entferntesHaupttodoMachtSeinenPlatzWiederFrei() {
        var p = plan("a", "b", "c")
        p.toggle(id: p.todos[1].id)
        p.add("d")
        // a, c und d sind offen. c wird entfernt: Oben ist ein Platz frei, nicht bei den Zusätzen.
        p.remove(id: p.todos[2].id)
        let (a, b, d) = (p.todos[0], p.todos[1], p.todos[2])
        #expect(ListItem.items(for: p) == [.todo(a), .todo(b), .add, .heading("Extra"), .todo(d)])
        #expect(Slot.slots(for: p) == [.open, .done, .free, .open])
        let added = p.add("e")
        #expect(added && p.base.map(\.title) == ["a", "b", "e"] && p.extras.map(\.title) == ["d"])
        #expect(ListItem.items(for: p) == [.todo(a), .todo(b), .todo(p.base[2]), .heading("Extra"), .todo(d)])
        // Das erledigte entfernen, während drei offen sind: Der Platz bei den dreien lässt sich trotzdem füllen.
        p.remove(id: b.id)
        #expect(p.isFull && ListItem.items(for: p) == [.todo(a), .todo(p.base[1]), .add, .heading("Extra"), .todo(d)])
        let replaced = p.add("f")
        #expect(replaced && p.base.map(\.title) == ["a", "e", "f"] && p.openCount == 4)
        // Danach gilt die Regel wieder: Erst wenn weniger als drei offen sind, ist Platz für einen Zusatz.
        let extra = p.add("g")
        p.toggle(id: a.id)
        let still = p.add("g")
        #expect(!extra && !still && p.openCount == 3 && !ListItem.items(for: p).contains(.add))
        p.toggle(id: d.id)
        let free = p.add("g")
        #expect(free && p.openCount == 3 && p.extras.map(\.title) == ["d", "g"])
    }

    @Test func dreiGeschafftAuchMitOffenemZusatz() {
        #expect(!plan().isMainDone)
        var p = plan("a", "b", "c")
        for todo in p.todos.prefix(2) { p.toggle(id: todo.id) }
        p.add("d")
        #expect(!p.isMainDone)
        p.toggle(id: p.todos[2].id)
        #expect(p.isMainDone && p.openCount == 1 && Slot.slots(for: p) == [.done, .done, .done, .open])
        // Ein gelöschtes Haupttodo macht seinen Platz frei: Dann sind es keine drei geschafften mehr.
        p.remove(id: p.todos[0].id)
        #expect(!p.isMainDone)
        var one = plan("a")
        one.toggle(id: one.todos[0].id)
        #expect(one.isMainDone)
    }

    @Test func plaetzeDerAnzeige() {
        #expect(Slot.slots(for: plan()) == [.free, .free, .free])
        #expect(Slot.slots(for: plan("a")) == [.open, .free, .free])
        var p = plan("a", "b", "c")
        #expect(Slot.slots(for: p) == [.open, .open, .open])
        p.toggle(id: p.todos[1].id)
        #expect(Slot.slots(for: p) == [.open, .done, .open])
        // Ein offener Zusatz bekommt einen eigenen Platz, das abgehakte Todo bleibt grün. Auch erledigt bleibt er stehen.
        p.add("d")
        #expect(p.openCount == 3 && Slot.slots(for: p) == [.open, .done, .open, .open])
        p.toggle(id: p.todos[3].id)
        #expect(Slot.slots(for: p) == [.open, .done, .open, .done])
        p.remove(id: p.todos[0].id)
        #expect(Slot.slots(for: p) == [.done, .open, .free, .done])
    }

    @Test func dreiGeschaffteZusaetzeWerdenEineFlaeche() {
        var p = plan("a", "b", "c")
        for todo in p.todos { p.toggle(id: todo.id) }
        func extras() -> [Slot] { Array(Slot.slots(for: p).dropFirst(3)) }
        for title in ["d", "e", "f"] { p.add(title) }
        p.toggle(id: p.todos[4].id)
        #expect(extras() == [.open, .done, .open] && Slot.extraWidth(for: p) == 3)
        p.toggle(id: p.todos[3].id)
        p.toggle(id: p.todos[5].id)
        #expect(extras() == [.trio] && Slot.extraWidth(for: p) == 3)
        p.add("g")
        #expect(extras() == [.trio, .open] && Slot.extraWidth(for: p) == 4)
        // Weitere geschaffte gehen in derselben Fläche auf: Die Anzeige bleibt kurz.
        p.toggle(id: p.todos[6].id)
        for title in ["h", "i"] {
            p.add(title)
            p.toggle(id: p.todos[p.todos.count - 1].id)
        }
        #expect(p.extras.count == 6 && extras() == [.trio])
        p.toggle(id: p.todos[3].id)
        #expect(extras() == [.trio, .open, .done, .done])
    }

    @Test func fokusSchaltetWeiterUndHeftetHoechstensEinesAn() {
        var p = plan("a", "b", "c")
        let (a, b) = (p.todos[0].id, p.todos[1].id)
        p.cycleMark(id: a)
        #expect(p.todos[0].mark == 1 && p.pinned == nil && Slot.slots(for: p) == [.focus, .open, .open])
        p.cycleMark(id: a)
        #expect(p.pinned?.id == a)
        p.cycleMark(id: b)
        p.cycleMark(id: b)
        #expect(p.pinned?.id == b && p.todos[0].mark == 1 && Slot.slots(for: p) == [.focus, .focus, .open])
        p.cycleMark(id: b)
        #expect(p.pinned == nil && p.todos[1].mark == 0)
        // Abhaken beendet den Fokus, und Erledigtes bekommt keinen.
        p.toggle(id: a)
        let marked = p.cycleMark(id: a)
        #expect(!marked && p.todos[0].mark == 0 && Slot.slots(for: p) == [.done, .open, .open])
        p.add("z")
        p.cycleMark(id: p.extras[0].id)
        #expect(Slot.slots(for: p) == [.done, .open, .open, .focus])
    }

    @Test func zusatzStehtUnterDenDreien() {
        var p = plan("a", "b", "c")
        p.toggle(id: p.todos[0].id)
        #expect(ListItem.items(for: p) == p.base.map(ListItem.todo) + [.heading("Extra"), .add])
        p.add("d")
        #expect(ListItem.items(for: p) == p.base.map(ListItem.todo) + [.heading("Extra"), .todo(p.extras[0])])
    }

    @Test func langeListeKuerztNurErledigte() {
        var p = plan("a", "b", "c")
        for i in 0..<9 {
            p.toggle(id: p.todos.last!.id)
            p.add("z\(i)")
        }
        let items = ListItem.items(for: p)
        #expect(items.contains(.heading("Extra · 4 more done")))
        for todo in p.todos where !todo.done { #expect(items.contains(.todo(todo))) }
    }
}

@Suite struct Datei {
    private func temp() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("threedo-\(UUID().uuidString)/todos.json")
    }

    @Test func speichernUndLesen() throws {
        let file = PlanFile(url: temp())
        defer { try? FileManager.default.removeItem(at: file.url.deletingLastPathComponent()) }
        #expect(file.load() == nil)
        var p = plan("Müll rausbringen", "b", "c")
        p.toggle(id: p.todos[0].id)
        p.add("Zusatz")
        try file.save(p)
        #expect(file.load() == p)
    }

    @Test func defekteDateiWirdAufgehoben() throws {
        let file = PlanFile(url: temp())
        let dir = file.url.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("kaputt".utf8).write(to: file.url)
        #expect(file.load() == nil)
        let left = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(left.count == 1 && left[0].contains("defekt"))
    }
}

@Suite struct Platz {
    let screen = CGRect(x: 0, y: 0, width: 1600, height: 1000)

    @Test func rechtsNebenDemNachbarn() {
        let island = CGRect(x: 650, y: 966, width: 300, height: 34)
        let edge = IslandPlacement.neighborMaxX(windows: [island], screen: screen)
        #expect(edge == 950)
        #expect(IslandPlacement.x(width: 46, screen: screen, notchMaxX: 900, neighborMaxX: edge) == 956)
    }

    @Test func aufgeklappteInselUndAndereBildschirmeZaehlenNicht() {
        let open = CGRect(x: 550, y: 600, width: 500, height: 400)
        let other = CGRect(x: -900, y: 970, width: 90, height: 30)
        #expect(IslandPlacement.neighborMaxX(windows: [open, other], screen: screen) == nil)
    }

    @Test func beimAufklappenDesNachbarnBleibtDerPlatz() {
        let closed = CGRect(x: 650, y: 966, width: 300, height: 34)
        let open = CGRect(x: 550, y: 600, width: 500, height: 400)
        let last = IslandPlacement.neighborMaxX(windows: [closed], screen: screen, last: nil)
        #expect(last == 950)
        #expect(IslandPlacement.neighborMaxX(windows: [open], screen: screen, last: last) == 950)
        #expect(IslandPlacement.neighborMaxX(windows: [open], screen: screen, last: nil) == nil)
        // Ohne Nachbar rückt ThreeDo wieder an die Aussparung.
        #expect(IslandPlacement.neighborMaxX(windows: [], screen: screen, last: last) == nil)
    }

    @Test func zweiteReiheNurOhnePlatzRechts() {
        func below(_ edge: CGFloat?, _ width: CGFloat = 62) -> Bool { IslandPlacement.isBelow(width: width, screen: screen, neighborMaxX: edge) }
        #expect(!below(nil))
        #expect(!below(950))
        // Bis genau an den Bildschirmrand bleibt sie daneben.
        #expect(!below(1532))
        #expect(below(1533))
        // Ein angehefteter Task braucht mehr Platz.
        #expect(!below(1300, 260))
        #expect(below(1400, 260))
    }

    @Test func ohneNachbarAnDerAussparungOderMittig() {
        #expect(IslandPlacement.x(width: 46, screen: screen, notchMaxX: 900, neighborMaxX: nil) == 906)
        #expect(IslandPlacement.x(width: 46, screen: screen, notchMaxX: nil, neighborMaxX: nil) == 777)
        #expect(IslandPlacement.x(width: 340, screen: screen, notchMaxX: nil, neighborMaxX: 1550) == 1260)
    }
}

@Suite struct Untertodos {
    @Test func hoechstensDreiUndNurBeiDenDreiDesTages() {
        var p = plan("a", "b", "c")
        let a = p.todos[0].id
        let added = ["1", " ", "2", "3", "4"].map { p.addStep($0, to: a) }
        #expect(added == [true, false, true, true, false] && p.todos[0].steps.map(\.title) == ["1", "2", "3"])
        #expect(p.openCount == 3 && !p.canAdd)
        p.toggle(id: p.todos[1].id)
        p.add("d")
        let toDone = p.addStep("x", to: p.todos[1].id), toExtra = p.addStep("x", to: p.extras[0].id), toNone = p.addStep("x", to: "?")
        #expect(!toDone && !toExtra && !toNone)
    }

    @Test func abhakenBearbeitenEntfernen() {
        var p = plan("a", "b")
        let a = p.todos[0].id
        for t in ["1", "2", "3"] { p.addStep(t, to: a) }
        let ids = p.todos[0].steps.map(\.id)
        for id in ids { p.toggleStep(id: id) }
        // Auch wenn alle drei fertig sind, hakst du das Todo selbst ab.
        #expect(p.todos[0].steps.allSatisfy(\.done) && !p.todos[0].done)
        p.toggleStep(id: ids[1])
        let renamed = p.rename(id: ids[1], to: "zwei"), emptied = p.rename(id: ids[1], to: "  ")
        #expect(renamed && !emptied && p.step(ids[1]) == Step(id: ids[1], title: "zwei"))
        p.remove(id: ids[0])
        #expect(p.todos.count == 2 && p.todos[0].steps.map(\.title) == ["zwei", "3"])
        #expect(p.withoutSteps.todos.allSatisfy(\.steps.isEmpty) && p.todos[0].steps.count == 2)
    }

    @Test func dreieckAusDreiKleinen() {
        var p = plan("a")
        let a = p.todos[0].id
        #expect(Slot.steps(of: p.todos[0]).isEmpty)
        p.addStep("1", to: a)
        p.addStep("2", to: a)
        p.toggleStep(id: p.todos[0].steps[0].id)
        #expect(Slot.steps(of: p.todos[0]) == [.done, .open, .free])
        // Der Fokus des Todos färbt seinen Kreis, der eines Untertodos dessen Seite.
        p.cycleMark(id: a)
        #expect(Slot.steps(of: p.todos[0]) == [.done, .open, .free])
        p.cycleMark(id: p.todos[0].steps[1].id)
        #expect(Slot.steps(of: p.todos[0]) == [.done, .focus, .free] && Slot.steps(of: p.todos[0], focus: false) == [.done, .open, .free])
        p.toggle(id: a)
        #expect(Slot.steps(of: p.todos[0]).isEmpty && p.todos[0].steps.count == 2)
    }

    @Test func fokusWieBeimTodo() {
        var p = plan("a", "b")
        let a = p.todos[0].id
        p.addStep("1", to: a)
        p.addStep("2", to: a)
        let ids = p.todos[0].steps.map(\.id)
        func marks() -> [Int] { [p.todos[0].mark] + p.todos[0].steps.map(\.mark) }
        for _ in 0..<2 { p.cycleMark(id: a) }
        for _ in 0..<2 { p.cycleMark(id: ids[0]) }
        // Angeheftet ist nur eines, egal ob Todo oder Untertodo.
        #expect(marks() == [1, 2, 0] && p.pinned?.id == ids[0] && p.pinned?.title == "1" && p.withoutSteps.pinned == nil)
        for _ in 0..<2 { p.cycleMark(id: ids[1]) }
        #expect(marks() == [1, 1, 2] && p.pinned?.id == ids[1])
        p.cycleMark(id: ids[1])
        p.toggleStep(id: ids[0])
        let onDone = p.cycleMark(id: ids[0])
        #expect(marks() == [1, 0, 0] && !onDone)
        for _ in 0..<2 { p.cycleMark(id: ids[1]) }
        p.toggle(id: a)
        #expect(marks() == [0, 0, 0] && p.pinned == nil)
    }

    @Test func imFokusBleibtEsAmNaechstenTag() {
        var p = plan("a", "b", "c")
        p.addStep("b1", to: p.todos[1].id)
        p.addStep("b2", to: p.todos[1].id)
        p.toggleStep(id: p.todos[1].steps[0].id)
        p.toggle(id: p.todos[0].id)
        p.add("d")
        p.cycleMark(id: p.todos[1].steps[1].id)
        for _ in 0..<2 { p.cycleMark(id: p.extras[0].id) }
        var b = p.todos[1]
        let d = p.extras[0].id
        p.roll(to: "2027-01-01")
        // b bleibt wegen seines Untertodos, das erledigte daneben nicht. d rückt auf. a ist erledigt, c nicht im Fokus.
        b.steps.removeFirst()
        #expect(p.todos.map(\.title) == ["b", "d"] && p.todos[0] == b && p.pinned?.id == d && p.extras.isEmpty && p.canAdd)
        p.toggle(id: d)
        p.roll(to: "2027-01-02")
        #expect(p.todos == [b])
    }

    @Test func erledigteMachenAmNaechstenTagPlatz() {
        var p = plan("a")
        let a = p.todos[0].id
        for t in ["1", "2", "3"] { p.addStep(t, to: a) }
        for step in p.todos[0].steps { p.toggleStep(id: step.id) }
        p.cycleMark(id: a)
        let full = !p.canAddStep(to: a)
        p.roll(to: "2027-01-01")
        // Das Todo bleibt im Fokus stehen, seine drei Plätze sind wieder frei.
        #expect(full && p.todos.map(\.id) == [a] && p.todos[0].mark == 1 && p.todos[0].steps.isEmpty && p.canAddStep(to: a))
        for t in ["4", "5"] { p.addStep(t, to: a) }
        p.toggleStep(id: p.todos[0].steps[0].id)
        p.roll(to: "2027-01-02")
        #expect(p.todos[0].steps.map(\.title) == ["5"])
    }

    @Test func auchImFokusBleibenHoechstensDrei() {
        var p = DayPlan(day: "2026-12-23", todos: (0..<5).map { Todo(id: "\($0)", title: "\($0)", extra: $0 > 2) })
        for i in 0..<4 { p.cycleMark(id: "\(i)") }
        for _ in 0..<2 { p.cycleMark(id: "4") }
        p.roll(to: "2026-12-24")
        #expect(p.todos.map(\.id) == ["0", "1", "4"] && p.pinned?.id == "4" && p.extras.isEmpty)
    }

    @Test func stehenNurUnterGeoeffnetenTodos() {
        var p = plan("a", "b", "c")
        let (a, b) = (p.todos[0].id, p.todos[1].id)
        p.addStep("1", to: a)
        let step = ListItem.step(p.todos[0].steps[0], of: a), todos = p.todos.map(ListItem.todo)
        #expect(ListItem.items(for: p, open: []) == todos)
        #expect(ListItem.items(for: p, open: [a, b]) == [todos[0], step, .addStep(a), todos[1], todos[2]])
        #expect(ListItem.items(for: p, open: [b], addsTo: b) == [todos[0], todos[1], .addStep(b), todos[2]])
    }

    @Test func alteUndNeueDateien() throws {
        let old = #"{"day":"2026-12-23","todos":[{"id":"1","title":"a","done":false,"extra":false}]}"#
        #expect(try JSONDecoder().decode(DayPlan.self, from: Data(old.utf8)).todos[0].steps.isEmpty)
        let oldStep = #"{"id":"1","title":"a","done":false}"#
        #expect(try JSONDecoder().decode(Step.self, from: Data(oldStep.utf8)).mark == 0)
        var p = plan("a")
        p.addStep("1", to: p.todos[0].id)
        p.cycleMark(id: p.todos[0].steps[0].id)
        #expect(try JSONDecoder().decode(DayPlan.self, from: JSONEncoder().encode(p)) == p)
    }
}
