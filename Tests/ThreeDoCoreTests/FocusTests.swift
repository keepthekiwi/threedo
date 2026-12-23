import Foundation
import Testing
@testable import ThreeDoCore

@Suite struct Fokus {
    let start = Date(timeIntervalSince1970: 1_798_000_000)
    let open = DayPlan(day: "2026-12-23", todos: [Todo(title: "a"), Todo(title: "b", done: true)])

    private func minutes(_ w: FocusWatch, from: Date) -> Double { (w.due ?? .distantPast).timeIntervalSince(from) / 60 }

    @Test func zeitenLiegenImBereichUndStreuen() {
        var w = FocusWatch(), seen: Set<Int> = []
        for _ in 0..<500 {
            w.start(at: start)
            #expect((45...90).contains(minutes(w, from: start)))
            seen.insert(Int(minutes(w, from: start)))
        }
        #expect(seen.count > 30)
    }

    @Test func fragtNurOhneFortschritt() {
        var w = FocusWatch()
        w.start(at: start)
        w.check(open, at: start.addingTimeInterval(44 * 60))
        #expect(!w.isAsking)
        let later = start.addingTimeInterval(91 * 60)
        w.check(open, at: later)
        #expect(w.isAsking && w.due == nil)
        // Nach dem Klick gilt der kürzere Bereich, auch beim Aufwachen.
        w.answer(at: later)
        #expect(!w.isAsking && (40...60).contains(minutes(w, from: later)))
        let morning = later.addingTimeInterval(9 * 3600)
        w.didWake(at: morning)
        #expect(!w.isAsking && (40...60).contains(minutes(w, from: morning)))
        // Etwas abgehakt: keine Frage, danach wieder der erste Bereich.
        w.didTick(at: morning)
        let next = morning.addingTimeInterval(61 * 60)
        w.check(open, at: next)
        #expect(!w.isAsking && (45...90).contains(minutes(w, from: next)))
        // Der Haken zählt nur für diese eine Prüfung.
        w.check(open, at: next.addingTimeInterval(91 * 60))
        #expect(w.isAsking)
    }

    @Test func fragtAuchBeiAngeheftetemTask() {
        var w = FocusWatch(), pinned = open
        for _ in 0..<2 { pinned.cycleMark(id: open.todos[0].id) }
        let later = start.addingTimeInterval(91 * 60)
        w.start(at: start)
        w.check(pinned, at: later)
        w.planChanged(pinned, at: later)
        #expect(pinned.pinned != nil && w.isAsking)
    }

    @Test func abhakenOderFertigNimmtDieFrageWeg() {
        var w = FocusWatch()
        let later = start.addingTimeInterval(91 * 60)
        w.start(at: start)
        w.check(open, at: later)
        w.didTick(at: later)
        #expect(!w.isAsking && w.due != nil)
        w.start(at: start)
        w.check(open, at: later)
        w.planChanged(open, at: later)
        #expect(w.isAsking)
        w.planChanged(DayPlan(day: "2026-12-23"), at: later)
        #expect(!w.isAsking && w.due != nil)
        w.stop()
        w.check(open, at: later.addingTimeInterval(1e6))
        #expect(!w.isAsking && w.due == nil)
    }

    @Test func ohneOffenesHaupttodoKeineFrage() {
        let extraOnly = DayPlan(day: "2026-12-23", todos: [Todo(title: "a", done: true), Todo(title: "z", extra: true)])
        for plan in [DayPlan(day: "2026-12-23"), extraOnly] {
            var w = FocusWatch()
            w.start(at: start)
            w.check(plan, at: start.addingTimeInterval(91 * 60))
            #expect(!w.isAsking && w.due != nil)
        }
    }

    @Test func eingegebeneZeitenWerdenGueltig() {
        #expect(FocusWatch.range(45, 90) == 45...90)
        #expect(FocusWatch.range(90, 45) == 45...90)
        #expect(FocusWatch.range(0, 9999) == 1...480)
    }
}

@Suite struct Fragen {
    @Test func nieZweimalDieselbeHintereinander() {
        var last: String?, seen: Set<String> = []
        for _ in 0..<500 {
            let next = Questions.next(after: last, in: Questions.standard())
            #expect(next != nil && next != last)
            last = next
            if let next { seen.insert(next) }
        }
        #expect(seen.count == 7)
        #expect(Questions.next(after: "a", in: ["a"]) == "a" && Questions.next(after: "a", in: []) == nil)
    }

    @Test func hinzufuegenBereinigt() {
        #expect(Questions.adding("  Was  zählt?\n", to: ["a"]) == ["a", "Was zählt?"])
        #expect(Questions.adding("a", to: ["a"]) == ["a"] && Questions.adding("  ", to: ["a"]) == ["a"])
    }
}
