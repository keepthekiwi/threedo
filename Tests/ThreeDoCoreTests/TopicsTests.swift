import CoreGraphics
import Foundation
import Testing
@testable import ThreeDoCore

@Suite struct Themen {
    @Test func anlegenFuellenUmbenennenEntfernen() throws {
        var t = Topics()
        let made = (t.add(), t.add()), garden = try #require(made.0), office = try #require(made.1)
        #expect(t.items.count == 2 && t.items[0].isEmpty && t.withoutEmpty.items.isEmpty)
        let named = t.rename(id: garden, to: " Garten "), blank = t.rename(id: garden, to: "  ")
        #expect(named && !blank && t.items[0].title == "Garten" && t.withoutEmpty.items.map(\.id) == [garden])
        for p in ["Beet", "Zaun"] { t.addProject(p, to: garden, on: "2026-12-26") }
        t.addProject("Ablage", to: office)
        let lost = t.addProject("x", to: "gibt es nicht"), fence = t.items[0].projects.items[1].id
        #expect(!lost && t.owner(of: fence) == garden && t.owner(of: garden) == nil && !t.items[1].isEmpty)
        t.rename(id: fence, to: "Zaun streichen")
        #expect(t.items[0].projects.items.map(\.title) == ["Beet", "Zaun streichen"] && t.items[0].projects.items[0].since == "2026-12-26")
        let again = try JSONDecoder().decode(Topics.self, from: JSONEncoder().encode(t))
        #expect(again == t)
        t.remove(id: fence)
        #expect(t.items[0].projects.items.map(\.title) == ["Beet"] && t.items[1].projects.items.count == 1)
        let gone = t.remove(id: garden), twice = t.remove(id: garden)
        #expect(gone && !twice && t.items.map(\.id) == [office])
    }

    @Test func dreiMarkierteJeThema() {
        var t = Topics([Topic(title: "a", projects: Projects(["1", "2", "3", "4"])), Topic(title: "b", projects: Projects(["5"]))])
        let ids = t.items[0].projects.items.map(\.id), other = t.items[1].projects.items[0].id
        let marks = [ids[3], ids[2], ids[1], ids[0], other].map { id in t.change(project: id) { $0.toggleMark(id: id) } }
        #expect(marks == [true, true, true, false, true] && t.items[0].projects.items.map(\.title) == ["4", "3", "2", "1"])
        #expect(t.unmarked.items.allSatisfy { $0.projects.marked.isEmpty } && t.unmarked.items.map(\.id) == t.items.map(\.id))
        // In ein anderes Thema lässt sich nichts ziehen.
        let across = t.change(project: other) { $0.move(id: other, onto: ids[0]) }
        #expect(!across)
    }

    @Test func aufbauWieProjekte() {
        let topic = Topic(title: "Garten", projects: Projects((0..<7).map { "p\($0)" }))
        let rows = ListItem.items(for: topic, offset: 0)
        #expect(rows.first == .title("Garten", hint: nil) && rows[6] == .line && rows.last == .addProject(above: 0, below: 0))
        #expect(Array(rows.dropFirst()) == Array(ListItem.items(for: topic.projects, open: true, offset: 0).dropFirst()))
    }

    @Test func neuesWidgetFindetFreienPlatz() {
        let area = CGRect(x: 0, y: 0, width: 1440, height: 870), size = CGSize(width: 340, height: 230)
        let island = CGRect(x: 800, y: 600, width: 340, height: 300)
        func place(_ near: CGRect, _ taken: [CGRect]) -> CGRect {
            let p = TilePlacement.topLeft(size: size, near: near, area: area, taken: taken)
            return CGRect(x: p.x, y: p.y - size.height, width: size.width, height: size.height)
        }
        var taken: [CGRect] = []
        for _ in 0..<5 {
            let new = place(island, taken)
            #expect(area.contains(new) && !new.intersects(island) && !taken.contains(where: new.intersects))
            taken.append(new)
        }
        // Rechts ist Platz: direkt daneben.
        #expect(place(CGRect(x: 100, y: 500, width: 340, height: 300), []).origin == CGPoint(x: 456, y: 570))
        // Alles belegt: trotzdem auf dem Bildschirm.
        #expect(area.contains(place(island, [area])))
    }
}
