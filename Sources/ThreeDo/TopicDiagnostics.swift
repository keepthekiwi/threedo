import AppKit
import ThreeDoCore

/// Prüfungen für Größe, Anzahl und Wiederherstellen der Themen-Widgets. Sie brauchen keine Tastatur und laufen mit
/// "--themen-test --unsichtbar --auch-verdeckt", ohne dass etwas zu sehen ist.
extension AppDelegate {
    func topicChecks(_ check: (Bool, String) -> Void) {
        func wait(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        func reached(_ condition: () -> Bool) -> Bool {
            let end = Date().addingTimeInterval(3)
            while !condition(), Date() < end { wait(0.02) }
            return condition()
        }
        func topic(_ n: Int, _ id: String = "t1") -> Topic { Topic(id: id, title: id, projects: Projects((0..<n).map { "\(id)-\($0)" }, since: plan.day)) }
        func titles(_ list: TodoListView) -> [String] { list.shownForTesting.compactMap { if case .project(let p, _) = $0 { p.title } else { nil } } }
        func move(_ list: TodoListView, _ row: Int) {
            if let e = NSEvent.mouseEvent(with: .mouseMoved, location: list.convert(NSPoint(x: 60, y: list.rects()[row].midY), to: nil), modifierFlags: [], timestamp: 0,
                                          windowNumber: list.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 0, pressure: 0) { list.mouseMoved(with: e) }
        }
        func scroll(_ list: TodoListView, _ lines: Int32) {
            guard let e = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: lines, wheel2: 0, wheel3: 0) else { return }
            e.flags = []
            NSEvent(cgEvent: e).map(list.scrollWheel)
        }
        func settled(_ tile: TopicTile) -> Bool { reached { tile.frame.height == tile.view.preferredSize.height } && tile.view.list.settledForTesting && tile.view.list.topPanelFitsForTesting }
        func corner(_ tile: TopicTile) -> NSPoint { NSPoint(x: tile.frame.minX, y: tile.frame.maxY) }

        let prefs = Prefs.shared, before = (prefs.showTopics, prefs.hiddenTopics, topics, trash)
        prefs.showTopics = true
        prefs.hiddenTopics = []
        replaceForTesting(Trash())
        defer {
            (prefs.showTopics, prefs.hiddenTopics) = (before.0, before.1)
            replaceForTesting(before.2)
            replaceForTesting(before.3)
        }

        // Größe: ab dem sechsten gekürzt, mit der Maus bis zehn, danach rollt es.
        replaceForTesting(Topics([topic(8)]))
        guard let tile = topicTiles.tileForTesting("t1"), let screen = NSScreen.screens.first?.visibleFrame else { return check(false, "Themen: Widget fehlt") }
        let list = tile.view.list
        list.hidesLower = true
        tile.layout()
        let low = tile.frame.height, rows = Array(list.rects().prefix(6))
        check(settled(tile) && titles(list) == (0..<5).map { "t1-\($0)" } && list.shownForTesting.last == .peek, "Themen: Mit acht Projekten stehen fünf da")
        move(list, 2)
        check(reached { titles(list).count == 8 } && settled(tile) && tile.frame.height > low && Array(list.rects().prefix(6)) == rows, "Themen: Mit der Maus klappt es auf, die ersten fünf bleiben an ihrem Platz")
        list.pointer(inside: false)
        check(reached { titles(list).count == 5 } && settled(tile) && tile.frame.height == low, "Themen: Ohne Maus klappt es wieder zu")
        replaceForTesting(Topics([topic(5)]))
        check(settled(tile) && titles(list).count == 5 && list.shownForTesting.last == .addProject(above: 0, below: 0), "Themen: Mit fünf steht alles da")
        replaceForTesting(Topics([topic(14)]))
        check(settled(tile) && titles(list).count == 5 && tile.frame.height == low, "Themen: Auch mit vierzehn stehen nur fünf da")
        scroll(list, -3)
        let fixed = titles(list).first == "t1-0"
        move(list, 1)
        let ten = reached { titles(list).count == 10 } && settled(tile), high = tile.frame.height
        scroll(list, -9)
        check(fixed && ten && titles(list) == (4..<14).map { "t1-\($0)" } && tile.frame.height == high && !list.items.contains { if case .all = $0 { true } else { false } },
              "Themen: Mehr als zehn stehen nie da, der Rest lässt sich hineinrollen")
        list.pointer(inside: false)
        check(reached { titles(list) == (0..<5).map { "t1-\($0)" } } && settled(tile), "Themen: Nach dem Rollen stehen wieder die ersten fünf da")
        let place = prefs.topicTopLeft("t1")
        prefs.setTopicTopLeft("t1", NSPoint(x: screen.minX + 40, y: screen.minY + 310))
        tile.layout()
        list.setLower(true)
        check(settled(tile) && (5..<10).contains(titles(list).count) && tile.frame.minY >= screen.minY, "Themen: Weit unten klappt es nur so weit auf, wie Platz ist (\(titles(list).count))")
        list.setLower(false)
        prefs.setTopicTopLeft("t1", place)
        tile.layout()

        // Untertodos eines Projekts umsortieren.
        let showedSteps = prefs.showSteps
        prefs.showSteps = true
        replaceForTesting(Topics([topic(3)]))
        for t in ["x", "y", "z"] { addStep(t, to: topics.items[0].projects.items[1].id) }
        func drag(_ a: Int, _ b: Int) {
            let rects = list.rects()
            func event(_ type: NSEvent.EventType, _ y: CGFloat) -> NSEvent? {
                NSEvent.mouseEvent(with: type, location: list.convert(NSPoint(x: rects[a].midX, y: y), to: nil), modifierFlags: [], timestamp: 0,
                                   windowNumber: list.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
            }
            event(.leftMouseDown, rects[a].midY).map(list.mouseDown)
            for i in 1...10 { event(.leftMouseDragged, rects[a].midY + (rects[b].midY - rects[a].midY) * CGFloat(i) / 10).map(list.mouseDragged) }
            event(.leftMouseUp, rects[b].midY).map(list.mouseUp)
        }
        func order() -> [String] { topics.items[0].projects.items[1].steps.map(\.title) }
        move(list, 2)
        let opens = reached { list.openSteps == [topics.items[0].projects.items[1].id] }, spotBefore = corner(tile)
        // Zeilen: Überschrift, 0, 1, x, y, z, 2.
        drag(3, 5)
        let down = order() == ["y", "z", "x"] && list.settledForTesting && !list.openSteps.isEmpty
        drag(5, 1)
        let up = order() == ["x", "y", "z"] && list.settledForTesting
        check(opens && down && up && corner(tile) == spotBefore && titles(list) == ["t1-0", "t1-1", "t1-2"], "Themen: Untertodos eines Projekts lassen sich durch Ziehen umsortieren \([opens, down, up])")
        list.pointer(inside: false)
        prefs.showSteps = showedSteps

        // Anzahl: höchstens drei, einzeln schaltbar.
        replaceForTesting(Topics([topic(2), topic(7, "t2")]))
        let offered = canAddTopic
        addTopic(near: tile.frame)
        if let id = topics.items.last?.id { rename(id: id, to: "t3") }
        addTopic(near: tile.frame)
        let menu = NSMenu()
        tile.view.toolMenu.append(to: menu)
        check(offered && topics.items.count == 3 && topicTiles.countForTesting == 3 && !canAddTopic && island.viewForTesting?.offersTopics == false
              && !menu.items.contains { $0.title == L("New topic widget", "Neues Themen-Widget") }, "Themen: Nach dem dritten Widget lässt sich keins mehr anlegen")
        settings.open(below: tile.frame, makeKey: false)
        let switches = settings.topicSwitchesForTesting, all = topics
        if switches.count == 3 {
            func flip(_ i: Int) { switches[i].state = switches[i].state == .on ? .off : .on; switches[i].sendAction(switches[i].action, to: switches[i].target) }
            flip(1)
            let off = topicTiles.countForTesting == 2 && topicTiles.tileForTesting("t2") == nil && topics == all && !canAddTopic
            flip(1)
            check(off && topicTiles.countForTesting == 3 && topicTiles.tileForTesting("t2") != nil, "Themen: Jedes Widget lässt sich einzeln aus- und einschalten, der Inhalt bleibt")
        } else { check(false, "Themen: Schalter in den Einstellungen fehlen (\(switches.count))") }
        settings.close()

        // Gelöschtes zurückholen.
        guard let second = topicTiles.tileForTesting("t2") else { return check(false, "Themen: zweites Widget fehlt") }
        let spot = corner(second), kept = topics
        remove(id: "t2")
        let gone = topicTiles.countForTesting == 2 && deleted.count == 1
        let restore = TrashMenu()
        restore.actions = self
        let entries = restore.build()?.items ?? []
        if let item = entries.first { NSApp.sendAction(item.action ?? #selector(NSObject.description), to: item.target, from: item) }
        check(gone && topics == kept && deleted.isEmpty && topicTiles.tileForTesting("t2").map(corner) == spot, "Gelöschtes: Ein Thema kommt mit allen Projekten an seine alte Stelle zurück")
        check(entries.first?.title == L("Topic “t2” with 7 projects · today", "Thema „t2“ mit 7 Projekten · heute"), "Gelöschtes: Das Menü nennt Thema und Zahl der Projekte")
        let project = topics.items[1].projects.items[3].id
        remove(id: project)
        let less = topics.items[1].projects.items.count == 6
        if let id = deleted.first?.item.id { self.restore(deleted: id) }
        check(less && topics == kept && deleted.isEmpty, "Gelöschtes: Ein Projekt kommt an seinen Platz zurück")
        remove(id: "t1")
        addTopic(near: .zero)
        if let id = topics.items.last?.id { rename(id: id, to: "t4") }
        let blocked = restore.build()?.items.first
        if let id = deleted.first?.item.id { self.restore(deleted: id) }
        check(blocked?.isEnabled == false && topics.items.map(\.title) == ["t2", "t3", "t4"] && deleted.count == 1, "Gelöschtes: Gibt es schon drei Themen, bleibt es im Papierkorb")
        emptyTrash()
        check(deleted.isEmpty && restore.build() == nil, "Gelöschtes: lässt sich endgültig löschen")
    }

    func runTopicChecks() {
        setlinebuf(stdout)
        var failed = false
        topicChecks { ok, text in
            print((ok ? "ok     " : "FEHLER ") + text)
            if !ok { failed = true }
        }
        print(failed ? "ENDE MIT FEHLERN" : "ENDE OHNE FEHLER")
        exit(failed ? 1 : 0)
    }
}
