import AppKit
import ThreeDoCore

/// Prüfhilfen. Laufen nur in der Testfassung, die eigene Daten hat und nichts speichert.
extension AppDelegate {
    private static func plan(_ titles: [String], done: [Int] = [], then more: [String] = [], finished: Int = 0) -> DayPlan {
        var p = DayPlan(day: DayPlan.dayKey(Date()))
        for t in titles { p.add(t) }
        for i in done { p.toggle(id: p.todos[i].id) }
        for (i, t) in more.enumerated() {
            p.add(t)
            if i < finished, let last = p.todos.last { p.toggle(id: last.id) }
        }
        return p
    }

    private static var titles: [String] {
        [L("Finish the proposal", "Angebot fertig schreiben"), L("Pay the invoice from the print shop and file the receipt", "Rechnung an die Druckerei überweisen und Beleg gleich ablegen"),
         L("Walk for 20 minutes", "20 Minuten spazieren")]
    }
    private static var dentist: String { L("Call the dentist", "Zahnarzt anrufen") }

    /// Erfundener Verlauf seit Mitte Februar, bei jedem Lauf gleich.
    private static var stepTitles: [String] { [L("Collect the numbers", "Zahlen sammeln"), L("Write the text", "Text schreiben"), L("Have Tom read it", "Tom lesen lassen")] }

    private static func history() -> History {
        let titles = [L("Finish the proposal", "Angebot fertig schreiben"), L("Pay the invoice", "Rechnung überweisen"), L("Walk for 20 minutes", "20 Minuten spazieren"),
                      L("Review Monday’s slides", "Folien für Montag prüfen"), L("Call the dentist", "Zahnarzt anrufen"), L("Write the newsletter", "Newsletter schreiben"),
                      L("Sort the receipts and send them to the accountant before the deadline at the end of the month", "Belege sortieren und abschicken, bevor die Frist am Monatsende abläuft"),
                      L("Follow up on the quote", "Angebot nachfassen"), L("Tidy up the apartment", "Wohnung aufräumen"), L("Print the handouts", "Handzettel drucken")]
        let today = DayPlan.dayKey(Date())
        var seed: UInt32 = 7, days: [DayPlan] = []
        func random(_ n: UInt32) -> Int {
            seed = seed &* 1_103_515_245 &+ 12345
            return Int((seed >> 16) % n)
        }
        for back in 1...310 {
            let day = Days.adding(-back, to: today), weekend = Days.monday(of: day) <= Days.adding(-5, to: day)
            let count = weekend ? max(0, random(4) - 2) : 2 + random(3)
            days.append(DayPlan(day: day, todos: (0..<count).map { i in
                let luck = random(20)
                var todo = Todo(id: "\(day)-\(i)", title: titles[random(10)], done: luck < 16, extra: i > 2, late: luck > 13 && luck < 16)
                // Einige offen gebliebene haben Untertodos, davon ein bis drei erledigt.
                if !todo.done, !todo.extra, back % 2 == 0 { todo.steps = (0..<3).map { Step(id: "\(day)-\(i)-\($0)", title: Self.stepTitles[$0], done: $0 <= back / 2 % 3) } }
                return todo
            }))
        }
        return History(days: days)
    }

    func runDiagnostics() {
        let args = CommandLine.arguments
        // Feste Sprache für Bilder, unabhängig von den Einstellungen.
        if let i = args.firstIndex(of: "--sprache"), i + 1 < args.count, let l = Language(rawValue: args[i + 1]) {
            Language.chosen = l
            languageChanged()
        }
        SoundPlayer.shared.muted = !Set(args).isDisjoint(with: ["--selbsttest", "--themen-test", "--nachbar-test", "--speicher", "--bilder"])
        if args.contains("--demo") {
            replaceForTesting(Self.plan(Self.titles, done: [0], then: [Self.dentist]))
        }
        // Für Bildschirmfotos: Die erste Zeile wird gerade nach unten gezogen.
        if args.contains("--ziehen") {
            later(1) {
                guard let view = self.island.viewForTesting, let id = view.window?.windowNumber else { exit(1) }
                view.expandNow()
                view.list.holdDragForTesting()
                print("fenster \(id)")
                fflush(stdout)
                self.later(4) { exit(0) }
            }
        }
        if args.contains("--rueckblick") {
            replaceForTesting(Self.history())
            past.open(near: .zero, makeKey: false)
        }
        if args.contains("--jubel") { later(1) { self.slowCelebration() } }
        if args.contains("--schritt") { later(1) { self.slowStep() } }
        if args.contains("--langsam") { later(1) { self.slowMotion() } }
        if args.contains("--unten") { later(1) { self.slowLower() } }
        if args.contains("--themen-test") { later(1) { self.runTopicChecks() } }
        if args.contains("--nachbar-test") { later(1) { self.runNeighborChecks() } }
        if args.contains("--selbsttest") { later(1) { self.selfTest() } }
        if args.contains("--bilder") { later(1) { self.printPictures() } }
        if args.contains("--speicher") { later(1) { self.memoryCycle(3) } }
    }

    /// Über einen Timer statt über die Warteschlange: In deren Blöcken käme das Ende einer Bewegung nie an, solange der Test wartet.
    private func later(_ seconds: Double, _ body: @escaping @MainActor () -> Void) {
        Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { _ in MainActor.assumeIsolated(body) }
    }

    /// Erst die Belohnung für ein Todo, dann das Finale, stark verlangsamt, um Einzelbilder aufzunehmen.
    private func slowCelebration() {
        guard let view = island.viewForTesting, let id = view.window?.windowNumber else { exit(1) }
        Celebration.slowdown = 4
        view.staysOpen = true
        print("fenster \(id)")
        fflush(stdout)
        for i in 0..<2 {
            later(0.5 + Double(i) * 18) {
                self.replaceForTesting(Self.plan(Self.titles, done: i > 0 ? [0, 1] : []))
                view.expandNow()
                self.later(1) {
                    let list = view.list, row = list.rects()[i > 0 ? 2 : 0]
                    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                        if let e = NSEvent.mouseEvent(with: type, location: list.convert(NSPoint(x: 18, y: row.midY), to: nil), modifierFlags: [], timestamp: 0,
                                                      windowNumber: id, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { view.window?.sendEvent(e) }
                    }
                    print("start \(i)")
                    fflush(stdout)
                }
            }
        }
        later(36.5) { exit(0) }
    }

    /// Zwei Untertodos werden nacheinander abgehakt, das zweite ist das letzte, stark verlangsamt, um Einzelbilder aufzunehmen.
    private func slowStep() {
        guard let view = island.viewForTesting, let id = view.window?.windowNumber else { exit(1) }
        Celebration.slowdown = 6
        var p = Self.plan(Self.titles)
        for t in Self.stepTitles { p.addStep(t, to: p.todos[0].id) }
        p.toggleStep(id: p.todos[0].steps[0].id)
        replaceForTesting(p)
        view.staysOpen = true
        view.expandNow()
        view.list.openSteps = [p.todos[0].id]
        print("fenster \(id)")
        fflush(stdout)
        for i in 0..<2 {
            later(2 + Double(i) * 11) {
                let list = view.list, row = list.rects()[2 + i]
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    if let e = NSEvent.mouseEvent(with: type, location: list.convert(NSPoint(x: row.minX + 14, y: row.midY), to: nil), modifierFlags: [], timestamp: 0,
                                                  windowNumber: id, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { view.window?.sendEvent(e) }
                }
                print("start \(i)")
                fflush(stdout)
            }
        }
        later(23) { exit(0) }
    }

    /// Der untere Teil von Insel und Widget erscheint und geht wieder, stark verlangsamt, um Einzelbilder aufzunehmen.
    private func slowLower() {
        guard let view = island.viewForTesting, let id = view.window?.windowNumber, let tile = widget.viewForTesting else { exit(1) }
        replaceForTesting(Self.plan(Self.titles, done: [0], then: [Self.dentist]))
        view.staysOpen = true
        view.expandNow()
        print("fenster \(id) \(tile.window?.windowNumber ?? 0)")
        fflush(stdout)
        for i in 0..<2 {
            later(3 + Double(i) * 5) {
                (view.slowdown, view.list.slowdown, tile.list.slowdown) = (10, 10, 10)
                view.list.setLower(i == 0)
                tile.list.setLower(i == 0)
                print("start \(i)")
                fflush(stdout)
            }
        }
        later(13) { exit(0) }
    }

    /// Stark verlangsamtes Auf- und Zuklappen, um Einzelbilder der Bewegung aufzunehmen.
    private func slowMotion() {
        guard let view = island.viewForTesting, let id = view.window?.windowNumber else { exit(1) }
        view.slowdown = 14
        print("fenster \(id)")
        fflush(stdout)
        later(1) { view.expandNow() }
        later(7.5) { view.collapseNow() }
        later(13) { exit(0) }
    }

    /// Öffnet und schließt Liste, Eingabe und Einstellungen mehrmals. Danach läuft die App weiter und kann gemessen werden.
    private func memoryCycle(_ rounds: Int) {
        guard rounds > 0, let view = island.viewForTesting else { print("bereit"); fflush(stdout); return }
        view.expandNow()
        SoundPlayer.shared.tick(.todo)
        view.list.beginEditing(.new)
        settings.open(below: view.window?.frame ?? .zero, makeKey: false)
        replaceForTesting(Self.history())
        past.open(near: .zero, makeKey: false)
        past.viewForTesting?.select(mode: .triangles)
        past.viewForTesting?.select(period: .year)
        addTopic(near: view.window?.frame ?? .zero)
        for t in topics.items { rename(id: t.id, to: "x") }
        for t in topics.items { addProject("y", topic: t.id) }
        later(1) {
            self.replaceForTesting(Topics())
            self.past.close()
            self.replaceForTesting(History())
            view.list.finishEditing(commit: false)
            self.settings.toggle(below: .zero)
            view.collapseNow()
            self.later(1) { self.memoryCycle(rounds - 1) }
        }
    }

    /// Spielt die Bedienung mit künstlichen Mausereignissen durch, in Insel und Widget.
    private func selfTest() {
        // Zeilenweise ausgeben: Nach einem Absturz ist so zu sehen, wie weit es kam.
        setlinebuf(stdout)
        var failed = false
        func check(_ ok: Bool, _ text: String) {
            print((ok ? "ok     " : "FEHLER ") + text)
            if !ok { failed = true }
        }
        func click(_ view: NSView, _ p: NSPoint) {
            guard let window = view.window else { return }
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let e = NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                              context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { window.sendEvent(e) }
            }
        }
        func clickRow(_ list: TodoListView, _ i: Int) {
            let r = list.rects()[i]
            click(list, list.convert(NSPoint(x: r.midX, y: r.midY), to: nil))
        }
        /// Klick auf das (x) am rechten Rand, `count` 2 ist der zweite Klick eines Doppelklicks.
        func clickClose(_ list: TodoListView, _ i: Int, count: Int = 1) {
            guard let window = list.window else { return }
            let r = list.rects()[i], p = list.convert(NSPoint(x: r.maxX - 17, y: r.midY), to: nil)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let e = NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                              context: nil, eventNumber: 0, clickCount: count, pressure: 1) { window.sendEvent(e) }
            }
        }
        func clickMark(_ list: TodoListView, _ i: Int) {
            let r = list.rects()[i]
            click(list, list.convert(NSPoint(x: r.minX + 18, y: r.midY), to: nil))
        }
        /// Zieht Zeile `a` auf Zeile `b`, in kleinen Schritten wie mit der Maus.
        func dragRow(_ list: TodoListView, _ a: Int, _ b: Int) {
            guard let window = list.window else { return }
            let rects = list.rects()
            func send(_ type: NSEvent.EventType, _ y: CGFloat) {
                if let e = NSEvent.mouseEvent(with: type, location: list.convert(NSPoint(x: rects[a].midX, y: y), to: nil), modifierFlags: [],
                                              timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { window.sendEvent(e) }
            }
            send(.leftMouseDown, rects[a].midY)
            for step in 1...10 { send(.leftMouseDragged, rects[a].midY + (rects[b].midY - rects[a].midY) * CGFloat(step) / 10) }
            send(.leftMouseUp, rects[b].midY)
        }
        func type(_ list: TodoListView, _ text: String) {
            (list.field?.currentEditor() as? NSTextView)?.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
        }
        func hiddenCount(_ list: TodoListView) -> Int { (list.window as? ToolPanel)?.hiddenCountForTesting ?? -1 }
        guard let view = island.viewForTesting, let tile = widget.viewForTesting else { print("FEHLER Insel oder Widget fehlt"); exit(1) }
        // Die übrigen Prüfungen brauchen den unteren Teil sofort, das Erscheinen hat eine eigene.
        IslandView.showsLowerForTesting = true
        // Untertodos haben eine eigene Prüfung. Bei den übrigen steht die Maus oft auf Todos, ohne dass sich etwas ändern soll.
        Prefs.shared.showSteps = false
        view.list.hidesLower = false
        tile.list.hidesLower = false
        widget.animated = false
        view.expandNow()
        for (name, list) in [("Insel", view.list), ("Widget", tile.list)] {
            check(list.shownForTesting == [.add, .free, .free, .section(.projects, count: 0, open: false), .section(.past, count: 0, open: false)], "\(name): Der leere Tag zeigt gleich beim ersten Start drei Plätze")
        }
        for (name, list) in [("Insel", view.list), ("Widget", tile.list)] {
            replaceForTesting(DayPlan(day: DayPlan.dayKey(Date())))
            if name == "Insel" { view.expandNow() }
            clickRow(list, 0)
            check(list.editing == .new && list.field?.currentEditor() != nil, "\(name): Klick auf „Neues Todo“ öffnet die Eingabe mit Cursor")
            let hidden = hiddenCount(list)
            for t in ["eins", "zwei"] { type(list, t); list.submit() }
            check(hiddenCount(list) == hidden && list.window?.isKeyWindow == true, "\(name): Zwischen zwei Todos verschwindet das Fenster nicht")
            type(list, "drei")
            list.submit()
            check(list.window?.isKeyWindow == false, "\(name): Nach dem dritten ist die Tastatur wieder frei")
            check(plan.todos.map(\.title) == ["eins", "zwei", "drei"] && list.editing == nil, "\(name): drei Todos nacheinander mit Return eingegeben, danach ist Schluss")
            check(!list.items.contains(.add), "\(name): bei drei offenen gibt es keine Zeile zum Hinzufügen")
            clickMark(list, 1)
            check(plan.todos[1].done && list.todoItems.last == .add, "\(name): Klick auf den Kreis hakt ab, danach ist Platz für genau ein neues")
            clickRow(list, list.todoItems.count - 1)
            type(list, "vier")
            list.submit()
            check(plan.extras.map(\.title) == ["vier"] && list.editing == nil && !plan.canAdd, "\(name): das neue steht als Zusatz unter den dreien")
            clickMark(list, 1)
            let four = !plan.todos[1].done && plan.openCount == 4
            clickMark(list, 4)
            clickMark(list, 4)
            check(four && plan.extras[0].done && plan.openCount == 3 && tile.hint != nil,
                  "\(name): Bei den dreien lässt sich der Haken immer zurücknehmen, beim Zusatz nicht, solange drei offen sind")
            clickMark(list, 1)
            let cheers = list.subviews.contains { $0 is Celebration }
            clickMark(list, 4)
            check(cheers && plan.todos[1].done && !plan.extras[0].done && !list.subviews.contains { $0 is Celebration },
                  "\(name): Abhaken spielt die Belohnung ab, Zurücknehmen nicht")
            list.beginEditing(.existing(plan.todos[0].id))
            list.field?.currentEditor()?.selectAll(nil)
            type(list, "eins neu")
            list.finishEditing(commit: true)
            check(plan.todos[0].title == "eins neu", "\(name): Bearbeiten ändert den Text")
            let before = plan
            clickRow(list, 0)
            let opened = list.editing == .existing(plan.todos[0].id) && plan == before
            type(list, "!")
            clickRow(list, 2)
            check(opened && plan.todos[0].title == "eins neu!" && list.editing == .existing(plan.todos[2].id) && plan.todos[2].done == before.todos[2].done,
                  "\(name): Klick auf den Text bearbeitet ihn mit Cursor am Ende, Klick auf den nächsten übernimmt ihn")
            list.finishEditing(commit: false)
            rename(id: plan.todos[0].id, to: "eins neu")
            list.beginEditing(.existing(plan.todos[0].id))
            type(list, "xxx")
            list.finishEditing(commit: false)
            check(plan.todos[0].title == "eins neu", "\(name): Esc verwirft die Änderung")
            // Reihenfolge jetzt: eins neu, zwei (erledigt), drei, Zusatz: vier. In der Liste steht dazwischen die Überschrift.
            let unsorted = plan, origin = list.window?.frame.origin
            dragRow(list, 0, 2)
            check(plan.base.map(\.title) == ["zwei", "drei", "eins neu"] && plan.openCount == unsorted.openCount && list.editing == nil && list.settledForTesting,
                  "\(name): Ziehen von Platz 1 auf Platz 3 sortiert um, ohne abzuhaken oder zu bearbeiten")
            dragRow(list, 2, 0)
            check(plan == unsorted && list.settledForTesting, "\(name): Zurückziehen stellt die alte Reihenfolge her")
            dragRow(list, 4, 0)
            check(plan == unsorted && list.settledForTesting && list.window?.frame.origin == origin,
                  "\(name): Ein Zusatz bleibt unter den dreien, und das Fenster bewegt sich beim Sortieren nicht")
            clickClose(list, 1, count: 2)
            let afterDouble = plan == unsorted
            clickClose(list, 1)
            check(afterDouble && plan.todos.map(\.id) == unsorted.todos.filter { $0.id != unsorted.todos[1].id }.map(\.id) && list.editing == nil,
                  "\(name): Klick auf das (x) löscht genau dieses Todo, der zweite Klick eines Doppelklicks nichts")
            replaceForTesting(unsorted)
            let titles = list.rowMenu(for: plan.todos[0].id).items.map(\.title)
            check(titles == [L("Edit", "Bearbeiten"), L("Remove", "Entfernen")], "\(name): Rechtsklick bietet Bearbeiten und Entfernen an")
        }
        func wait(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        /// Themen-Widgets: anlegen, füllen, sortieren, markieren, löschen, ausschalten.
        func testTopics() {
            guard let view = island.viewForTesting else { return check(false, "Themen: Insel fehlt") }
            replaceForTesting(Self.plan(["a", "b", "c"]))
            replaceForTesting(Projects(["haupt"]))
            view.staysOpen = true
            view.expandNow()
            let before = (plan, projects)
            func tile(_ i: Int) -> TopicTile? { topics.items.indices.contains(i) ? topicTiles.tileForTesting(topics.items[i].id) : nil }
            click(view, view.plusPointForTesting)
            guard let first = tile(0) else { return check(false, "Themen: (+) legt kein Widget an") }
            let list = first.view.list
            check(list.editing == .title && list.field?.currentEditor() != nil && first.isRaised, "Themen: (+) neben dem Zahnrad öffnet ein neues Widget vorn, mit dem Cursor in der Überschrift")
            check(!first.frame.intersects(view.window?.frame ?? .zero) && NSScreen.screens.contains { $0.frame.contains(first.frame) }, "Themen: Das neue Widget steht frei auf dem Bildschirm")
            list.finishEditing(commit: false)
            check(reached { topics.items.isEmpty && topicTiles.countForTesting == 0 }, "Themen: Ohne Eingabe verschwindet das neue Widget wieder")
            click(view, view.plusPointForTesting)
            guard let made = tile(0) else { return check(false, "Themen: zweites Anlegen") }
            let l = made.view.list
            type(l, "Garten")
            l.submit()
            let goesOn = topics.items[0].title == "Garten" && l.editing == .newProject
            for t in (1...7).map({ "p\($0)" }) { type(l, t); l.submit() }
            l.finishEditing(commit: false)
            wait(0.05)
            check(goesOn && topics.items.first?.projects.items.map(\.title) == (1...7).map { "p\($0)" }, "Themen: Nach der Überschrift lassen sich gleich Projekte nacheinander eintragen")
            check(l.shownForTesting.count == 10 && l.topPanelFitsForTesting && l.settledForTesting && reached { made.frame.height == made.view.preferredSize.height },
                  "Themen: Die ersten fünf stehen auf der blauen Fläche, der Rest darunter")
            // Zeile 0 ist die Überschrift.
            for i in [3, 4, 5] { rightClickRow(l, i) }
            let marked = topics.items[0].projects.marked.map(\.title) == ["p3", "p4", "p5"] && l.settledForTesting
            rightClickRow(l, 5)
            check(marked && topics.items[0].projects.marked.count == 3 && l.topicHint != nil && !view.list.todoItems.contains { if case .suggestion = $0 { true } else { false } },
                  "Themen: Rechtsklick markiert höchstens drei, sie rücken nach oben und stehen nicht bei den Todos")
            dragRow(l, 5, 4)
            let sorted = topics.items[0].projects.items.map(\.title) == ["p3", "p4", "p5", "p2", "p1", "p6", "p7"] && l.settledForTesting
            clickClose(l, 4)
            clickRow(l, 4)
            type(l, " neu")
            l.finishEditing(commit: true)
            check(sorted && topics.items[0].projects.items.map(\.title) == ["p3", "p4", "p5", "p1 neu", "p6", "p7"], "Themen: Projekte lassen sich sortieren, löschen und bearbeiten")
            clickRow(l, 0)
            type(l, " und Hof")
            l.finishEditing(commit: true)
            check(topics.items[0].title == "Garten und Hof" && l.editing == nil, "Themen: Klick auf die Überschrift bearbeitet sie")
            check(plan == before.0 && projects == before.1, "Themen: Todos und die übrigen Projekte bleiben unberührt")
            if let window = view.window {
                // Über die App statt direkt ans Fenster, sonst bekommt der Beobachter für Klicks nichts mit.
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    if let e = NSEvent.mouseEvent(with: type, location: NSPoint(x: 60, y: window.frame.height - 10), modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                                  context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { NSApp.sendEvent(e) }
                }
                check(!made.isRaised, "Themen: Ein Klick woanders legt das Widget auf den Schreibtisch")
            }
            // Untertodos der Projekte, erst im Themen-Widget, dann unter "Projekte & Next".
            Prefs.shared.showSteps = true
            settings.onChange?()
            replaceForTesting(Projects(["haupt", "neben"]))
            view.expandNow()
            view.list.openSection = .projects
            for (name, list) in [("Themen", l), ("Projekte & Next", view.list)] {
                func all() -> [Project] { name == "Themen" ? topics.items[0].projects.items : projects.items }
                func row(_ id: String) -> Int { list.items.firstIndex { if case .project(let p, _) = $0 { p.id == id } else { false } } ?? 0 }
                func at(_ x: CGFloat, _ i: Int) -> NSPoint { list.convert(NSPoint(x: x, y: list.rects()[i].midY), to: nil) }
                func move(_ i: Int) {
                    if let e = NSEvent.mouseEvent(with: .mouseMoved, location: at(60, i), modifierFlags: [], timestamp: 0, windowNumber: list.window?.windowNumber ?? 0,
                                                  context: nil, eventNumber: 0, clickCount: 0, pressure: 0) { list.mouseMoved(with: e) }
                }
                let id = all()[1].id, count = all().count, low = list.preferredHeight, planBefore = plan
                click(list, at(list.bounds.width - ItemView.closeWidth - 10, row(id)))
                let asks = list.editing == .newStep(id)
                for t in ["s1", "s2", "s3"] { type(list, t); list.submit() }
                check(asks && all()[1].steps.map(\.title) == ["s1", "s2", "s3"] && all().count == count && list.editing == nil && list.settledForTesting && list.preferredHeight == low + 3 * 28,
                      "\(name): Drei Untertodos zu einem Projekt nacheinander mit Return, danach ist Schluss")
                check(list.topPanelFitsForTesting, "\(name): Die Fläche der ersten fünf umfasst auch ihre Untertodos")
                let heard = SoundPlayer.shared.playedForTesting.count
                click(list, at(ItemView.stepInset + 14, row(id) + 2))
                let flies = Celebration.isStepRunning(in: list) || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                check(flies && all()[1].steps.map(\.done) == [false, true, false] && SoundPlayer.shared.playedForTesting.dropFirst(heard) == ["step"] && reached { !Celebration.isStepRunning(in: list) } && list.settledForTesting,
                      "\(name): Ein Untertodo lässt sich abhaken, mit Bewegung und Ton")
                rightClickRow(list, row(id) + 1)
                let calm = all()[1].steps.allSatisfy { $0.mark == 0 }
                clickRow(list, row(id) + 3)
                type(list, "!")
                list.finishEditing(commit: true)
                clickClose(list, row(id) + 1)
                check(calm && all()[1].steps.map(\.title) == ["s2", "s3!"] && all().count == count && plan == planBefore, "\(name): Untertodos bearbeiten und löschen, Projekt und Todos bleiben")
                list.openSteps = []
                move(row(id))
                check(reached { list.openSteps == [id] } && (name != "Themen" || reached { made.frame.height == made.view.preferredSize.height && made.view.preferredSize.height == list.preferredHeight + 20 }) && list.settledForTesting,
                      "\(name): Untertodos kommen mit der Maus, und das Widget wächst mit")
                Prefs.shared.showSteps = false
                settings.onChange?()
                let off = !list.items.contains { if case .step = $0 { true } else { false } } && all()[1].steps.count == 2
                Prefs.shared.showSteps = true
                settings.onChange?()
                check(off, "\(name): Ausgeschaltet verschwinden Untertodos und bleiben gespeichert")
                list.openSteps = []
            }
            // Nie mehr als drei offene auf einmal.
            for p in topics.items[0].projects.items where p.steps.isEmpty { addStep("x", to: p.id) }
            for i in 0..<5 {
                let id = topics.items[0].projects.items[i].id
                if let row = l.items.firstIndex(where: { if case .project(let p, _) = $0 { p.id == id } else { false } }),
                   let e = NSEvent.mouseEvent(with: .mouseMoved, location: l.convert(NSPoint(x: 60, y: l.rects()[row].midY), to: nil), modifierFlags: [], timestamp: 0,
                                              windowNumber: l.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 0, pressure: 0) { l.mouseMoved(with: e) }
                _ = reached { l.openSteps.contains(id) }
            }
            check(l.openSteps == Set(topics.items[0].projects.items[2...4].map(\.id)) && l.settledForTesting, "Themen: Es sind nie mehr als drei Projekte mit Untertodos offen")
            l.openSteps = []
            view.list.openSection = nil
            Prefs.shared.showSteps = false
            settings.onChange?()

            func corner(_ tile: TopicTile?) -> NSPoint? { tile.map { NSPoint(x: $0.frame.minX, y: $0.frame.maxY) } }
            _ = reached { made.frame.height == made.view.preferredSize.height }
            let kept = topics, place = corner(made)
            for on in [false, true] {
                Prefs.shared.showTopics = on
                settings.onChange?()
                if !on { check(topicTiles.countForTesting == 0 && !view.offersTopics && view.list.cornerRoom == 82 && topics == kept, "Themen: Ausgeschaltet verschwinden Widget und (+)") }
            }
            check(reached { corner(tile(0)) == place } && place != nil && view.offersTopics && topics == kept, "Themen: Eingeschaltet sind sie an derselben Stelle wieder da")
            click(view, view.plusPointForTesting)
            if let other = tile(1), let one = tile(0) {
                type(other.view.list, "Zweites")
                other.view.list.finishEditing(commit: true)
                check(topics.items.count == 2 && !other.frame.intersects(one.frame), "Themen: Ein zweites Widget verdeckt das erste nicht")
                clickClose(other.view.list, 0)
                check(topics.items.map(\.title) == ["Garten und Hof"] && topicTiles.countForTesting == 1, "Themen: Das (x) löscht ein Thema ohne Projekte sofort")
            } else { check(false, "Themen: zweites Widget fehlt") }
            replaceForTesting(Topics())
            replaceForTesting(Projects())
            view.staysOpen = false
        }
        /// Wartet auf das Ende einer Bewegung statt auf eine feste Zeit: Bei ausgelastetem Rechner dauert sie länger.
        func reached(_ condition: () -> Bool) -> Bool {
            let end = Date().addingTimeInterval(3)
            while !condition(), Date() < end { wait(0.02) }
            return condition()
        }
        func scroll(_ list: TodoListView, _ lines: Int32) {
            guard let e = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: lines, wheel2: 0, wheel3: 0) else { return }
            // Eine gerade gedrückte Umschalttaste rollte sonst zur Seite.
            e.flags = []
            NSEvent(cgEvent: e).map(list.scrollWheel)
        }
        // Projekte & Next, in Insel und Widget. Ist der Rechner ausgelastet, klappte die Insel sonst mitten in der Prüfung zu.
        view.staysOpen = true
        for (name, list) in [("Insel", view.list), ("Widget", tile.list)] {
            let todos = Self.plan(["a", "b", "c"], done: [0])
            replaceForTesting(todos)
            replaceForTesting(Projects())
            if name == "Insel" {
                view.collapseNow()
                check(reached { !view.windowExpanded }, "Insel: klappt vor den Projekten zu")
                view.expandNow()
            }
            let closedHeight = list.window?.frame.height ?? 0, first = list.todoItems.count
            clickRow(list, first)
            clickRow(list, first + 1)
            let hidden = hiddenCount(list)
            for t in ["Kurs", "Website", "Test", "Buch"] { type(list, t); list.submit() }
            check(hiddenCount(list) == hidden && list.window?.isKeyWindow == true, "\(name): Nach einem neuen Projekt bleibt das Fenster stehen")
            type(list, "halb")
            clickClose(list, first + 3)
            check(projects.items.map(\.title) == ["Kurs", "Website", "Buch"] && list.editing == .newProject && list.field?.currentEditor()?.string == "halb"
                  && hiddenCount(list) == hidden && list.field.map { abs($0.frame.midY - list.rects()[first + 4].midY) < 2 } == true,
                  "\(name): Das (x) löscht ein Projekt, die angefangene Eingabe bleibt dabei offen")
            let goesOn = list.editing == .newProject
            list.finishEditing(commit: false)
            check(goesOn && projects.items.map(\.title) == ["Kurs", "Website", "Buch"] && plan == todos,
                  "\(name): Projekte lassen sich nacheinander eintragen, die Todos bleiben unberührt")
            dragRow(list, first + 3, first + 1)
            let sorted = projects.items.map(\.title) == ["Buch", "Kurs", "Website"] && list.settledForTesting
            dragRow(list, first + 1, 0)
            check(sorted && projects.items.map(\.title) == ["Buch", "Kurs", "Website"] && plan == todos, "\(name): Projekte lassen sich umsortieren, aber nicht zu Todos ziehen")
            clickMark(list, first + 1)
            type(list, "!")
            list.finishEditing(commit: true)
            clickClose(list, first + 2)
            check(projects.items.map(\.title) == ["Buch!", "Website"], "\(name): Projekte bearbeiten und löschen, ein Klick ganz links hakt nichts ab")
            clickRow(list, first)
            check(!list.projectsOpen && reached { list.window?.frame.height == closedHeight }, "\(name): Zugeklappt ist die Liste wieder so hoch wie vorher")
        }
        // Ein Doppelklick im Text markiert ein Wort, und die Eingabe bleibt offen: im offenen und im geschlossenen Todo, auch knapp über und unter dem Text.
        for (name, list) in [("Insel", view.list), ("Widget", tile.list)] {
            replaceForTesting(Self.plan(["Kalender und Todo Liste", "b", "c"]))
            if name == "Insel" { view.expandNow() }
            let id = plan.todos[0].id, before = plan, font = Theme.font(13, .medium)
            // Mitten auf dem letzten Buchstaben von "Todo".
            let x = ItemView.titleX + (Draw.width("Kalender und Tod", font: font) + Draw.width("Kalender und Todo", font: font)) / 2
            func press(_ y: CGFloat, count: Int) {
                guard let window = list.window else { return }
                let p = list.convert(NSPoint(x: x, y: list.rects()[0].minY + y), to: nil)
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    if let e = NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                                  context: nil, eventNumber: 0, clickCount: count, pressure: 1) { window.sendEvent(e) }
                }
            }
            func marked() -> String? { list.field?.currentEditor().map { ($0.string as NSString).substring(with: $0.selectedRange) } }
            for open in [true, false] {
                var stays = true, results: [String] = []
                for y in [CGFloat(3), 17, list.rects()[0].height - 3] {
                    if open { list.beginEditing(.existing(id)) } else { list.finishEditing(commit: false) }
                    let start = hiddenCount(list)
                    press(y, count: 1)
                    let first = list.editing == .existing(id)
                    press(y, count: 2)
                    _ = reached { marked() == "Todo" }
                    stays = stays && first && list.editing == .existing(id) && hiddenCount(list) == start
                    results.append(marked() ?? "nichts")
                }
                check(stays && results == ["Todo", "Todo", "Todo"] && plan == before,
                      "\(name): Doppelklick in einem \(open ? "offenen" : "geschlossenen") Todo markiert das Wort, die Eingabe bleibt offen (\(results.joined(separator: ", ")))")
            }
            type(list, "Aufgaben")
            list.finishEditing(commit: true)
            check(plan.todos[0].title == "Kalender und Aufgaben Liste", "\(name): Tippen ersetzt das markierte Wort")
        }
        // Ein Klick woanders in ThreeDo beendet die Eingabe. Leeres verschwindet, Getipptes bleibt.
        for (name, list) in [("Insel", view.list), ("Widget", tile.list)] {
            guard let around = list.superview else { continue }
            replaceForTesting(Self.plan([]))
            replaceForTesting(Projects(["p1", "p2"]))
            for p in projects.items { markProject(id: p.id) }
            if name == "Insel" { view.expandNow() }
            // Jedes Mal neu berechnet: Mit mehr Todos wird das Fenster höher.
            func clickTitle() { click(around, around.convert(NSPoint(x: list.frame.minX + 40, y: list.frame.minY - 8), to: nil)) }
            clickRow(list, 0)
            let opened = list.editing != nil
            clickTitle()
            let byTitle = opened && list.editing == nil
            clickRow(list, 0)
            clickMark(list, 0)
            let byMark = list.editing == nil && plan.todos.isEmpty
            clickRow(list, 0)
            let first = list.editing
            clickRow(list, 1)
            let moves = first != nil && list.editing != nil && list.editing != first
            clickClose(list, 1, count: 2)
            let stays = list.editing != nil
            list.finishEditing(commit: false)
            check(byTitle && byMark && moves && stays && plan.todos.isEmpty && (name != "Insel" || view.expanded),
                  "\(name): Klick auf Titel oder Kreis beendet eine leere Eingabe, Klick auf eine andere Zeile wechselt dorthin \([byTitle, byMark, moves, stays])")
            replaceForTesting(Self.plan(["a", "b", "c"], done: [0], then: ["d"]))
            list.beginEditing(.existing(plan.todos[1].id))
            type(list, "b neu")
            clickRow(list, 3)
            let byHeading = list.editing == nil && plan.todos[1].title.hasSuffix("b neu")
            list.beginEditing(.existing(plan.todos[2].id))
            type(list, "c neu")
            clickTitle()
            check(byHeading && list.editing == nil && plan.todos[2].title.hasSuffix("c neu") && plan.openCount == 3,
                  "\(name): Klick daneben beendet die Eingabe und übernimmt den Text \(byHeading) \(plan.todos.map(\.title))")
            replaceForTesting(Projects())
        }
        // Markierte Projekte: Rechtsklick, höchstens drei, Vorschläge auf freien Plätzen, ausschaltbar.
        func rightClickRow(_ list: TodoListView, _ i: Int) {
            let r = list.rects()[i]
            guard let window = list.window, let e = NSEvent.mouseEvent(with: .rightMouseDown, location: list.convert(NSPoint(x: r.midX, y: r.midY), to: nil), modifierFlags: [],
                                                                       timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { return }
            // Öffnet der Klick ein Menü, wartet die App darin auf jemanden. Hier schließt es sich gleich wieder.
            let closer = NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) { note in
                nonisolated(unsafe) let menu = note.object as? NSMenu
                RunLoop.main.perform(inModes: [.eventTracking, .common]) { MainActor.assumeIsolated { menu?.cancelTrackingWithoutAnimation() } }
            }
            defer { NotificationCenter.default.removeObserver(closer) }
            window.sendEvent(e)
        }
        func suggested(_ list: TodoListView) -> [String] { list.shownForTesting.compactMap { if case .suggestion(let p) = $0 { p.title } else { nil } } }
        for (name, list) in [("Insel", view.list), ("Widget", tile.list)] {
            replaceForTesting(Self.plan(["a", "b", "c"]))
            replaceForTesting(Projects((1...5).map { "p\($0)" }))
            if name == "Insel" { view.expandNow() }
            clickRow(list, list.todoItems.count)
            let first = list.todoItems.count + 1
            for i in [4, 3, 4] { rightClickRow(list, first + i) }
            let marked = projects.items.map(\.title) == ["p5", "p3", "p4", "p1", "p2"] && projects.marked.count == 3 && list.settledForTesting
            rightClickRow(list, first + 4)
            check(marked && projects.marked.count == 3 && tile.hint != nil, "\(name): Rechtsklick markiert höchstens drei Projekte, sie rücken nach oben")
            dragRow(list, first + 3, first)
            dragRow(list, first + 2, first)
            check(projects.items.map(\.title) == ["p4", "p5", "p3", "p1", "p2"] && list.settledForTesting, "\(name): Markierte Projekte lassen sich nur unter sich sortieren")
            list.openSection = nil
            let whenFull = suggested(list)
            replaceForTesting(DayPlan(day: DayPlan.dayKey(Date())))
            check(whenFull.isEmpty && suggested(list) == ["p4", "p5", "p3"] && list.settledForTesting, "\(name): Am leeren Tag stehen die markierten Projekte auf den freien Plätzen")
            clickRow(list, 1)
            let opened = list.editing == .suggestion(projects.items[1].id) && list.field?.stringValue == "" && list.field?.placeholderString?.contains("p5") == true
            type(list, "für p5")
            list.submit()
            let next = list.editing == .suggestion(projects.items[0].id)
            list.finishEditing(commit: false)
            check(opened && next && plan.todos.map(\.title) == ["für p5"] && plan.todos[0].project == projects.items[1].id && suggested(list) == ["p4", "p3"],
                  "\(name): Klick auf einen Vorschlag trägt ein Todo für das Projekt ein, dann kommt der nächste")
            Prefs.shared.markProjects = false
            settings.onChange?()
            let off = suggested(list).isEmpty && list.projects.marked.isEmpty && projects.marked.count == 3 && list.todoItems.contains(.add)
            Prefs.shared.markProjects = true
            settings.onChange?()
            check(off && suggested(list) == ["p4", "p3"], "\(name): Ausgeschaltet verschwinden Markierung und Vorschläge, eingeschaltet kommen sie wieder")
            rightClickRow(list, 1)
            check(suggested(list) == ["p3"] && projects.marked.count == 2, "\(name): Rechtsklick auf einen Vorschlag nimmt die Markierung zurück")
        }
        replaceForTesting(Projects())
        // Lange Projektliste: über den Strich ziehen, alle zeigen.
        for (name, list) in [("Insel", view.list), ("Widget", tile.list)] {
            replaceForTesting(Self.plan(["a", "b", "c"]))
            replaceForTesting(Projects((1...14).map { "p\($0)" }))
            if name == "Insel" { view.expandNow() }
            let first = list.todoItems.count
            clickRow(list, first)
            dragRow(list, first + 8, first + 2)
            let up = projects.items.prefix(4).map(\.title) == ["p1", "p7", "p2", "p3"] && list.items[first + 6] == .line && list.settledForTesting
            dragRow(list, first + 2, first + 8)
            check(up && projects.items.map(\.title) == (1...14).map { "p\($0)" } && list.settledForTesting, "\(name): Projekte lassen sich über den Strich hinweg ziehen, er bleibt nach den ersten fünf")
            func shown() -> Int { list.shownForTesting.count { if case .project = $0 { true } else { false } } }
            let ten = shown(), panel = list.topPanelFitsForTesting
            replaceForTesting(Projects((1...5).map { "p\($0)" }))
            let plain = list.topPanelFitsForTesting && !list.items.contains(.line)
            replaceForTesting(Projects((1...14).map { "p\($0)" }))
            check(panel && plain && list.topPanelFitsForTesting, "\(name): Die Fläche liegt hinter den ersten fünf Projekten, aber erst ab dem sechsten")
            // Der Knopf steht über der Überschrift der Vortage.
            clickRow(list, list.items.count - 2)
            let all = shown()
            clickRow(list, list.items.count - 2)
            check(ten == 10 && all == 14 && shown() == 10, "\(name): Knopf zeigt alle Projekte und wieder nur zehn (\(ten), \(all))")
            clickRow(list, list.items.count - 2)
            replaceForTesting(Projects((1...80).map { "p\($0)" }))
            wait(0.05)
            let bottom = (list.window?.frame.minY ?? 0) - (list.window?.screen?.visibleFrame.minY ?? 0)
            check(shown() > 14 && shown() < 80 && bottom >= 0, "\(name): Auch 80 Projekte bleiben auf dem Bildschirm (\(shown()) zu sehen, unten \(Int(bottom)) frei)")
            if name == "Widget", let window = list.window {
                // Das Widget wandert bei gezeigten Projekten nach oben: Jetzt passen mehr hin, Anzeige und Klick gehören weiter zusammen.
                let origin = window.frame.origin, saved = Prefs.shared.widgetTopLeft
                window.setFrameOrigin(NSPoint(x: origin.x, y: origin.y - 400))
                tile.onMoved?()
                let lower = shown()
                window.setFrameOrigin(NSPoint(x: origin.x, y: window.frame.minY + 300))
                tile.onMoved?()
                check(list.shownForTesting == list.items && shown() > lower, "Widget: Nach dem Verschieben trifft ein Klick das Projekt, das zu sehen ist (\(lower), \(shown()))")
                Prefs.shared.widgetTopLeft = saved
                tile.onLayout?(false)
            }
            list.openSection = nil
        }
        replaceForTesting(Projects())
        // Vortage: offen Gebliebenes ansehen, rollen, nachtragen.
        do {
            let today = DayPlan.dayKey(Date())
            for (name, list) in [("Insel", view.list), ("Widget", tile.list)] {
                replaceForTesting(Self.plan(["a"]))
                replaceForTesting(History(days: (1...20).map { DayPlan(day: Days.adding(-$0, to: today), todos: [Todo(id: "v\($0)", title: "Tag \($0)"), Todo(id: "f\($0)", title: "fertig", done: true)]) }))
                if name == "Insel" {
                    view.collapseNow()
                    _ = reached { !view.windowExpanded }
                    view.expandNow()
                }
                let closedHeight = list.window?.frame.height ?? 0
                clickRow(list, list.todoItems.count)
                clickRow(list, list.items.count - 1)
                let first = list.todoItems.count + 3
                func shown() -> [String] { list.shownForTesting.compactMap { if case .past(let p) = $0 { p.todo.id } else { nil } } }
                check(!list.projectsOpen && list.openSection == .past && shown().first == "v1" && !shown().contains { $0.hasPrefix("f") }
                          && list.shownForTesting.contains { if case .week = $0 { true } else { false } },
                      "\(name): Vortage zeigen nur Offenes mit Trennlinie je Woche und klappen die Projekte zu")
                func late() -> Bool? { savedHistoryForTesting.day(Days.adding(-1, to: today))?.todos.first?.late }
                clickRow(list, first)
                let untouched = late() == false && list.editing == nil
                clickMark(list, first)
                let ticked = late() == true && shown().first == "v1"
                clickMark(list, first)
                let undone = late() == false
                clickMark(list, first)
                check(untouched && ticked && undone && late() == true && plan.todos.count == 1, "\(name): Vortage lassen sich am Kreis nachtragen und das zurücknehmen")
                scroll(list, -100)
                check(shown().last == "v20", "\(name): Vortage lassen sich bis zum ältesten durchrollen")
                clickRow(list, list.todoItems.count + 1)
                check(list.openSection == nil && reached { list.window?.frame.height == closedHeight }, "\(name): Vortage klappen wieder zu")
                clickRow(list, list.todoItems.count + 1)
                check(shown().first == "v2", "\(name): Nachgetragenes ist beim nächsten Aufklappen weg")
                list.openSection = nil
            }
            replaceForTesting(History())
        }
        view.staysOpen = false
        view.expandNow()
        clickRow(view.list, view.list.todoItems.count)
        let wasOpen = view.list.projectsOpen
        view.collapseNow()
        check(wasOpen && reached { !view.windowExpanded } && !view.list.projectsOpen, "Insel: Beim nächsten Öffnen sind die Projekte wieder zugeklappt")
        replaceForTesting(Projects())
        // Schließen: Weggehen mit der Maus und Klick daneben.
        replaceForTesting(DayPlan(day: DayPlan.dayKey(Date())))
        view.expandNow()
        view.list.beginEditing(.new)
        type(view.list, "eins")
        view.list.submit()
        let nextField = view.list.editing == .new
        view.mouseExited(with: NSEvent())
        wait(1.3)
        check(nextField && !view.expanded && view.list.editing == nil && view.window?.isKeyWindow == false,
              "Insel: Nach einem neuen Todo schließt Weggehen mit der Maus die Liste und gibt die Tastatur frei")
        view.expandNow()
        view.list.beginEditing(.new)
        type(view.list, "zwei")
        view.mouseExited(with: NSEvent())
        wait(0.9)
        check(view.expanded && view.list.hasUnfinishedText, "Insel: Angefangener Text hält die Liste offen, wenn die Maus weggeht")
        view.list.clickedOutside()
        check(!view.expanded && plan.todos.map(\.title) == ["eins", "zwei"], "Insel: Klick daneben übernimmt den Text und schließt sofort")
        // Bewegung: Zwischenstände statt Sprung, umkehrbar, am Ende stimmt die Größe.
        /// Wartet, bis die Liste zu ist und das Fenster wieder klein. Dauert das länger als zwei Sekunden, ist es ein Fehler.
        func closed() -> Bool {
            reached {
                !view.windowExpanded && view.visibleHeightForTesting == view.geometry.barHeight
                    && view.window?.frame.size == NSSize(width: view.restWidth, height: view.geometry.barHeight)
            }
        }
        check(closed(), "Insel: Nach dem Zuklappen ist auch das Fenster wieder klein")
        let small = view.visibleHeightForTesting
        view.expandNow()
        wait(0.06)
        let opening = view.visibleHeightForTesting
        view.collapseNow()
        wait(0.02)
        let turned = view.visibleHeightForTesting
        view.expandNow()
        wait(0.6)
        let full = view.visibleHeightForTesting
        view.collapseNow()
        wait(0.05)
        let closing = view.visibleHeightForTesting
        let settled = closed()
        check(settled && small < opening && opening < full && small < turned && turned < full && small < closing && closing < full,
              "Insel: Auf- und Zuklappen läuft fließend und lässt sich mittendrin umkehren (\([small, opening, turned, full, closing].map { Int($0) }))")
        view.expandNow()
        let file = Self.folder.map { PlanFile(url: $0.appendingPathComponent("todos.json")) }
        try? file?.save(plan)
        check(file?.load() == plan, "Speichern und Lesen klappt innerhalb der Sandbox")
        view.collapseNow()
        check(closed(), "Insel klappt wieder zu")
        let kept = plan, left = view.window?.frame.minX
        func rests(_ width: CGFloat) -> Bool { reached { view.window?.frame.width == width && view.window?.frame.minX == left } }
        replaceForTesting(Self.plan(["a", "b", "c"], done: [0]))
        let three = rests(62)
        replaceForTesting(Self.plan(["a", "b", "c"], done: [0], then: ["d"]))
        let four = rests(68)
        toggle(id: plan.todos[3].id)
        let done = plan.todos[3].done && rests(68)
        replaceForTesting(Self.plan(["a", "b", "c"], done: [0]))
        check(three && four && done && rests(62), "Insel: Ein Zusatz macht sie breiter und bleibt auch abgehakt stehen, ohne ihn ist sie wieder schmal")
        // "Projekte & Next" und "Vortage" gehen auch auf, wenn die Maus einen Moment darauf steht.
        view.staysOpen = true
        for (name, list) in [("Insel", view.list), ("Widget", tile.list)] {
            replaceForTesting(Self.plan(["a", "b", "c"]))
            replaceForTesting(Projects((1...6).map { "p\($0)" }))
            if name == "Insel" { view.expandNow() }
            list.openSection = nil
            func move(_ y: CGFloat) {
                if let e = NSEvent.mouseEvent(with: .mouseMoved, location: list.convert(NSPoint(x: 60, y: y), to: nil), modifierFlags: [], timestamp: 0,
                                              windowNumber: list.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 0, pressure: 0) { list.mouseMoved(with: e) }
            }
            func height() -> CGFloat { list.window?.frame.height ?? 0 }
            let closed = height(), first = list.todoItems.count
            move(list.rects()[first].midY)
            move(10)
            wait(0.4)
            let passes = list.openSection == nil
            move(list.rects()[first].midY)
            let opens = reached { list.projectsOpen }
            clickRow(list, first)
            let keeps = list.projectsOpen
            wait(0.6)
            clickRow(list, first)
            move(list.rects()[first].midY + 2)
            wait(0.4)
            let closes = list.openSection == nil && reached { height() == closed }
            move(10)
            move(list.rects()[first].midY)
            let again = reached { list.projectsOpen }
            check(passes && opens && keeps && closes && again,
                  "\(name): Überschriften gehen auf, wenn die Maus darauf steht, ein Klick klappt sie wieder zu \([passes, opens, keeps, closes, again])")
            let tall = height()
            move(list.rects()[list.items.count - 1].midY)
            let switches = reached { list.openSection == .past } && height() == tall
            wait(0.6)
            clickRow(list, first + 1)
            check(switches && list.openSection == nil && reached { height() == closed }, "\(name): Der Wechsel zu den Vortagen lässt die Liste unter der Maus nicht schrumpfen")
            move(10)
            list.beginEditing(.existing(plan.todos[0].id))
            move(list.rects()[first].midY)
            wait(0.4)
            check(list.editing != nil && list.openSection == nil, "\(name): Während der Eingabe klappt beim Drüberfahren nichts auf")
            list.finishEditing(commit: false)
            move(10)
        }
        replaceForTesting(Projects())
        view.staysOpen = false
        view.collapseNow()
        _ = reached { !view.windowExpanded }
        // Untertodos: anlegen, abhaken, bearbeiten, löschen. Zu sehen sind sie nur, solange die Maus da ist.
        Prefs.shared.showSteps = true
        settings.onChange?()
        for (name, list) in [("Insel", view.list), ("Widget", tile.list)] {
            replaceForTesting(Self.plan(["a", "b", "c"]))
            view.staysOpen = true
            if name == "Insel" { view.expandNow() }
            func at(_ x: CGFloat, _ y: CGFloat) -> NSPoint { list.convert(NSPoint(x: x, y: y), to: nil) }
            func move(_ i: Int) {
                if let e = NSEvent.mouseEvent(with: .mouseMoved, location: at(60, list.rects()[i].midY), modifierFlags: [], timestamp: 0,
                                              windowNumber: list.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 0, pressure: 0) { list.mouseMoved(with: e) }
            }
            func steps() -> [String] { list.shownForTesting.compactMap { if case .step(let s, _) = $0 { s.title } else { nil } } }
            func height() -> CGFloat { list.window?.frame.height ?? 0 }
            func leave() {
                if let e = NSEvent.enterExitEvent(with: .mouseExited, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: list.window?.windowNumber ?? 0,
                                                  context: nil, eventNumber: 0, trackingNumber: 0, userData: nil) { list.mouseExited(with: e) }
            }
            let low = height(), ids = plan.todos.map(\.id)
            move(1)
            wait(0.3)
            let quiet = list.openSteps.isEmpty && height() == low
            // Das Dreieck links neben dem (x).
            click(list, at(list.bounds.width - ItemView.closeWidth - 10, list.rects()[1].midY))
            let asks = list.editing == .newStep(ids[1])
            list.submit()
            // Im Widget gleich, in der Insel am Ende der Bewegung.
            let empty = plan.todos[1].steps.isEmpty && list.editing == nil && list.todoItems.count == 3 && (name == "Insel" || height() == low) && reached { height() == low }
            check(quiet && asks && empty, "\(name): Das Dreieck in der Zeile legt ein Untertodo an, leer verschwindet die Zeile wieder \([quiet, asks, empty])")
            click(list, at(list.bounds.width - ItemView.closeWidth - 10, list.rects()[1].midY))
            let hidden = hiddenCount(list)
            for t in ["b1", "b2", "b3"] { type(list, t); list.submit() }
            check(plan.todos[1].steps.map(\.title) == ["b1", "b2", "b3"] && list.editing == nil && steps() == ["b1", "b2", "b3"] && plan.todos.count == 3
                  && hiddenCount(list) == hidden + 1 && list.settledForTesting && Slot.steps(of: plan.todos[1]) == [.open, .open, .open],
                  "\(name): Drei Untertodos nacheinander mit Return, danach ist Schluss")
            clickMark(list, 3)
            let flies = Celebration.isStepRunning(in: list), lands = reached { !Celebration.isStepRunning(in: list) }
            clickMark(list, 3)
            let back0 = !Celebration.isStepRunning(in: list) && !plan.todos[1].steps[1].done
            clickMark(list, 3)
            clickMark(list, 2)
            clickMark(list, 2)
            check((flies || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion) && lands && back0 && !Celebration.isStepRunning(in: list) && list.settledForTesting,
                  "\(name): Ein abgehaktes Untertodo fliegt in sein Todo, beim Zurücknehmen bewegt sich nichts \([flies, lands, back0])")
            clickRow(list, 4)
            let edits = list.editing == .existing(plan.todos[1].steps[2].id) || list.editing == .existing(plan.todos[1].steps[1].id)
            type(list, "!")
            list.finishEditing(commit: true)
            check(edits && plan.todos[1].steps.map(\.done) == [false, true, false] && plan.todos[1].steps[2].title == "b3!" && !plan.todos[1].done && plan.openCount == 3,
                  "\(name): Untertodos abhaken und bearbeiten, das Todo darüber bleibt offen")
            let levels = (0..<3).map { _ in
                let r = list.rects()[2]
                if let window = list.window, let e = NSEvent.mouseEvent(with: .rightMouseDown, location: at(r.minX + 14, r.midY), modifierFlags: [], timestamp: 0,
                                                                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { window.sendEvent(e) }
                return "\(plan.todos[1].steps[0].mark)\(plan.pinned?.title ?? "-")"
            }
            check(levels == ["1-", "2b1", "0-"] && plan.todos[1].mark == 0, "\(name): Rechtsklick auf das Dreieck eines Untertodos schaltet seinen Fokus weiter \(levels)")
            // Zeilen: a, b, b1, b2, b3!, c. Weiter als bis an den Rand ihrer Gruppe kommt eine Zeile nicht.
            let sides = plan.todos[1].steps
            dragRow(list, 2, 4)
            let down = plan.todos[1].steps == [sides[1], sides[2], sides[0]] && steps() == ["b2", "b3!", "b1"] && list.openSteps == [ids[1]] && list.settledForTesting
            dragRow(list, 4, 0)
            let up = plan.todos[1].steps == sides && steps() == ["b1", "b2", "b3!"] && list.settledForTesting
            check(down && up && plan.todos.map(\.id) == ids && list.editing == nil, "\(name): Untertodos lassen sich durch Ziehen umsortieren und bleiben bei ihrem Todo \([down, up])")
            clickClose(list, 2, count: 2)
            let safe = plan.todos[1].steps.count == 3
            clickClose(list, 2)
            check(safe && plan.todos[1].steps.map(\.title) == ["b2", "b3!"] && plan.todos.count == 3 && list.items.contains(.addStep(ids[1])),
                  "\(name): Das (x) löscht nur das Untertodo, danach ist wieder Platz")
            leave()
            let gone = reached { list.openSteps.isEmpty && steps().isEmpty && height() == low }
            move(1)
            let back = reached { steps() == ["b2", "b3!"] && height() == low + 3 * 28 }
            check(gone && back, "\(name): Untertodos gehen mit der Maus und kommen mit ihr wieder \([gone, back])")
            addStep("c1", to: ids[2])
            // Zeilen: a, b, b2, b3, neu, c.
            let place = list.rects()[5]
            move(5)
            let below = reached { list.openSteps == [ids[1], ids[2]] } && list.rects()[5] == place
            move(0)
            let above = reached { list.openSteps.isEmpty && height() == low }
            check(below && above, "\(name): Das Todo unter der Maus rückt nicht weg, wenn darüber Untertodos offen sind \([below, above])")
            move(1)
            _ = reached { list.openSteps == [ids[1]] }
            dragRow(list, 5, 0)
            check(plan.todos.map(\.title) == ["c", "a", "b"] && list.openSteps.isEmpty && list.settledForTesting && plan.todos[2].steps.count == 2 && reached { height() == low },
                  "\(name): Beim Sortieren nimmt ein Todo seine Untertodos mit")
            list.beginEditing(.newStep(ids[1]))
            type(list, "halb")
            leave()
            wait(0.6)
            let keeps = list.editing == .newStep(ids[1])
            list.finishEditing(commit: true)
            check(keeps && plan.todos[2].steps.map(\.title) == ["b2", "b3!", "halb"] && reached { list.openSteps.isEmpty }, "\(name): Eine Eingabe hält die Untertodos offen, danach gehen sie zu")
            move(2)
            _ = reached { !list.openSteps.isEmpty }
            Prefs.shared.showSteps = false
            settings.onChange?()
            let off = steps().isEmpty && list.plan.todos.allSatisfy(\.steps.isEmpty) && plan.todos[2].steps.count == 3 && list.settledForTesting
            Prefs.shared.showSteps = true
            settings.onChange?()
            check(off && list.plan == plan, "\(name): Ausgeschaltet verschwinden Untertodos und bleiben gespeichert")
            clickMark(list, 2)
            check(plan.todos[2].done && !list.items.contains(.addStep(ids[1])) && Slot.steps(of: plan.todos[2]).isEmpty, "\(name): Ein abgehaktes Todo ist wieder ein ganzes Dreieck")
            leave()
            _ = reached { list.openSteps.isEmpty }
        }
        Prefs.shared.showSteps = false
        settings.onChange?()
        view.staysOpen = false
        view.collapseNow()
        _ = reached { !view.windowExpanded }
        // Im Widget erscheint der untere Teil wie in der Insel erst mit der Maus. Ist die Maus ganz weg, klappt dort auch Aufgeklapptes zu, wie beim Schließen der Insel.
        do {
            replaceForTesting(Self.plan(["a", "b", "c"]))
            let list = tile.list
            widget.animated = true
            // Langsamer, damit die Zwischenschritte auch bei ausgelastetem Rechner zu sehen sind.
            list.slowdown = 3
            list.hidesLower = true
            list.setLower(true)
            list.setLower(false)
            func event(_ type: NSEvent.EventType, _ y: CGFloat) -> NSEvent? {
                type == .mouseMoved
                    ? NSEvent.mouseEvent(with: type, location: list.convert(NSPoint(x: 60, y: y), to: nil), modifierFlags: [], timestamp: 0,
                                         windowNumber: list.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)
                    : NSEvent.enterExitEvent(with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: list.window?.windowNumber ?? 0,
                                             context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)
            }
            func move(_ y: CGFloat) { if let e = event(.mouseMoved, y) { list.mouseMoved(with: e) } }
            func leave() { if let e = event(.mouseExited, 0) { list.mouseExited(with: e); tile.mouseExited(with: e) } }
            func frame() -> NSRect { list.window?.frame ?? .zero }
            tile.invalidate()
            let low = 38 + list.preferredHeight + 12
            let quiet = list.items == list.todoItems + [.peek] && reached { frame().height == low }
            let top = frame().maxY
            move(list.rects()[3].midY)
            var between = false
            let shown = reached { between = between || (frame().height > low && frame().height < low + 46); return list.showsLower && frame().height == low + 46 }
                && between && frame().maxY == top && list.shownForTesting.count == 5
            check(quiet && shown, "Widget: Unter den Todos steht nur ein Pfeil, mit der Maus darauf erscheint der untere Teil (\(low), \(frame().height))")
            clickRow(list, 4)
            let past = list.openSection == .past
            leave()
            wait(0.5)
            let waits = list.openSection == .past
            let gone = reached { !list.showsLower && list.openSection == nil && frame().height == low } && frame().maxY == top
            check(past && waits && gone, "Widget: Ist die Maus weg, stehen dort wieder nur die Todos")
            move(list.rects()[3].midY)
            _ = reached { list.showsLower }
            _ = reached { frame().height == low + 46 }
            clickRow(list, 3)
            _ = reached { frame().height == 38 + list.preferredHeight + 12 }
            clickRow(list, list.items.firstIndex { if case .addProject = $0 { true } else { false } } ?? 0)
            let typing = list.editing == .newProject
            leave()
            wait(1.1)
            let keeps = list.editing == .newProject && list.openSection == .projects
            list.finishEditing(commit: false)
            check(typing && keeps && reached { !list.showsLower && frame().height == low }, "Widget: Eine Eingabe hält den unteren Teil offen, danach geht er zu")
            list.hidesLower = false
            list.slowdown = 1
            widget.animated = false
            tile.invalidate()
            _ = reached { frame().height == 38 + list.preferredHeight + 12 }
        }
        replaceForTesting(kept)
        view.expandNow()
        click(view, view.gearPointForTesting)
        check(settings.isOpen && view.list.openSection == nil, "Zahnrad öffnet die Einstellungen und klappt \"Vortage\" nicht auf")

        // Der untere Teil erscheint erst, wenn die Maus dorthin kommt, und geht wieder, wenn sie zu den Todos zurückkehrt.
        do {
            replaceForTesting(Self.plan(["a", "b", "c"]))
            view.staysOpen = true
            view.expandNow()
            let list = view.list
            list.hidesLower = true
            list.setLower(true)
            list.setLower(false)
            func move(_ y: CGFloat) {
                if let e = NSEvent.mouseEvent(with: .mouseMoved, location: list.convert(NSPoint(x: 60, y: y), to: nil), modifierFlags: [], timestamp: 0,
                                              windowNumber: list.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 0, pressure: 0) { list.mouseMoved(with: e) }
            }
            func height() -> CGFloat { list.window?.frame.height ?? 0 }
            let low = view.geometry.barHeight + 2 + list.preferredHeight + 6
            let quiet = list.items == list.todoItems + [.peek] && reached { height() == low }
            move(list.rects()[3].midY)
            let shown = reached { list.showsLower && height() == low + 52 } && list.shownForTesting.count == 5
            wait(0.4)
            let rests = list.openSection == nil
            clickRow(list, 4)
            let past = list.openSection == .past
            move(10)
            wait(0.7)
            let keeps = list.openSection == .past && list.showsLower
            move(list.rects()[4].midY)
            clickRow(list, 4)
            let still = list.openSection == nil && list.showsLower
            move(10)
            let gone = reached { !list.showsLower && height() == low } && list.shownForTesting.count == 4
            check(quiet && shown && rests && plan.todos.count == 3, "Insel: Unter den Todos steht nur ein Pfeil, mit der Maus darauf erscheint der untere Teil")
            check(past && keeps && still && gone, "Insel: Aufgeklapptes bleibt stehen, sonst geht der untere Teil wieder, sobald die Maus oben ist")
            list.hidesLower = false
            view.staysOpen = false
        }

        // Zugeklappt stehen die Knöpfe rechts neben "Vortage", aufgeklappt darunter.
        replaceForTesting(Self.plan(["a", "b", "c"]))
        view.expandNow()
        func gearInList() -> CGFloat { view.list.convert(view.gearPointForTesting, from: nil).y }
        func lastRow() -> NSRect { view.list.rects().last ?? .zero }
        let beside = gearInList() == lastRow().midY && lastRow().maxX < view.list.convert(view.pastPointForTesting, from: nil).x - 14
        var below = true
        for section in [ListItem.Section.projects, .past] {
            view.list.openSection = section
            below = below && gearInList() - 14 >= lastRow().maxY && lastRow().width == view.list.bounds.width
        }
        view.list.openSection = nil
        let low = view.geometry.barHeight + 2 + view.list.preferredHeight + 12
        check(beside && below && gearInList() == lastRow().midY && reached { view.window?.frame.height == low },
              "Insel: Die Knöpfe stehen neben \"Vortage\", aufgeklappt unter der Liste")
        // Das Finale kommt nur beim letzten der drei, die Belohnung bei jedem.
        for (name, list) in [("Insel", view.list), ("Widget", tile.list)] {
            replaceForTesting(Self.plan(["a", "b", "c"], done: [0]))
            if name == "Insel" { view.expandNow() }
            func layers() -> Int { list.subviews.first { $0 is Celebration }?.layer?.sublayers?.count ?? 0 }
            let player = SoundPlayer.shared, heard = player.playedForTesting.count
            _ = reached { player.isReadyForTesting }
            let instant = player.instantForTesting
            clickMark(list, 1)
            let second = layers()
            clickMark(list, 2)
            check(player.playedForTesting.dropFirst(heard) == ["todo", "finale"] && !player.isIdleForTesting, "\(name): Ton beim Abhaken, beim dritten Todo das Finale")
            check(player.instantForTesting == instant + 2, "\(name): Beide Töne beginnen direkt im Klick")
            check(second > 0 && layers() > second && reached { layers() > second } && plan.isMainDone, "\(name): Beim dritten Todo folgt das Finale (\(second), \(layers()) Ebenen)")
            check({ let end = Date().addingTimeInterval(5); while layers() > 0, Date() < end { wait(0.05) }; return layers() == 0 }(), "\(name): Danach ist die Animation wieder abgebaut")
            // Haken zurücknehmen beendet den Ton, statt einen neuen zu spielen.
            clickMark(list, 2)
            check(player.isIdleForTesting && player.playedForTesting.count == heard + 2 && plan.openCount == 1, "\(name): Haken zurücknehmen ist still")
        }
        check(settings.focusDemo?.isRunningForTesting == true && settings.projectDemo?.isRunningForTesting == true, "Einstellungen: Die Erklärungen zum Rechtsklick laufen")

        // Töne: Auswahl spielt vor, Schalter macht alles still.
        if let choice = settings.soundForTesting.choice, let toggle = settings.soundForTesting.toggle {
            let player = SoundPlayer.shared, before = Prefs.shared.soundProfile
            var fits = Prefs.shared.soundOn
            for (i, profile) in SoundProfile.allCases.enumerated() {
                click(choice, choice.convert(NSPoint(x: choice.rect(i).midX, y: choice.bounds.midY), to: nil))
                fits = fits && Prefs.shared.soundProfile == profile && choice.selected == i && player.playedForTesting.last == "preview" && !player.isIdleForTesting
            }
            check(fits, "Töne: Jeder der fünf Klänge lässt sich wählen und spielt sich vor")
            toggle.performClick(nil)
            let silent = !Prefs.shared.soundOn && player.isIdleForTesting, count = player.playedForTesting.count
            replaceForTesting(Self.plan(["a"], done: []))
            self.toggle(id: plan.todos[0].id)
            click(choice, choice.convert(NSPoint(x: choice.rect(0).midX, y: choice.bounds.midY), to: nil))
            check(silent && player.playedForTesting.count == count && Prefs.shared.soundProfile == SoundProfile.allCases.last, "Töne: ausgeschaltet bleibt alles still")
            toggle.performClick(nil)
            var step = Self.plan(["a"], done: [])
            step.addStep("b", to: step.todos[0].id)
            replaceForTesting(step)
            toggleStep(id: step.todos[0].steps[0].id)
            check(Prefs.shared.soundOn && player.playedForTesting.last == "step" && reached { player.isIdleForTesting }, "Töne: Untertodo klingt, danach ist der Ton wieder weg")
            check(reached { player.isReadyForTesting }, "Töne: Nach dem Einschalten liegen alle drei wieder bereit")
            player.close()
            let files = (try? FileManager.default.contentsOfDirectory(atPath: FileManager.default.temporaryDirectory.path)) ?? []
            check(!files.contains { $0.hasPrefix("ton") }, "Töne: Beim Beenden bleibt keine Datei liegen")
            Prefs.shared.soundProfile = before
            player.prepare()
        } else { check(false, "Töne: Auswahl fehlt in den Einstellungen") }

        // Rechtsklick auf den Kreis: lila, angeheftet, aus. In Insel, breitem und kleinem Widget.
        func rightClick(_ view: NSView, _ p: NSPoint) {
            guard let window = view.window, let e = NSEvent.mouseEvent(with: .rightMouseDown, location: p, modifierFlags: [], timestamp: 0,
                                                                     windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { return }
            window.sendEvent(e)
        }
        for name in ["Insel", "Widget", "kleines Widget"] {
            replaceForTesting(Self.plan(["a", "b", "c"]))
            if name == "Insel" { view.expandNow() }
            tile.wide = name != "kleines Widget"
            let list = name == "Insel" ? view.list : tile.list
            let levels = (0..<3).map { _ in
                if tile.wide {
                    let r = list.rects()[1]
                    rightClick(list, list.convert(NSPoint(x: r.minX + 18, y: r.midY), to: nil))
                } else { rightClick(tile, tile.convert(NSPoint(x: 60, y: 58), to: nil)) }
                return plan.todos[1].mark
            }
            check(levels == [1, 2, 0] && plan.openCount == 3, "\(name): Rechtsklick auf den Kreis schaltet den Fokus weiter \(levels)")
        }
        tile.wide = true
        view.collapseNow()
        _ = closed()
        let bare = view.window?.frame ?? .zero
        for _ in 0..<2 { cycleMark(id: plan.todos[1].id) }
        rename(id: plan.todos[1].id, to: "Ein Task mit längerem Namen für den Streifen")
        if let window = view.window, let screen = window.screen {
            func owner(_ x: CGFloat, _ y: CGFloat) -> Bool {
                let point = NSPoint(x: window.frame.minX + x, y: screen.frame.maxY - y)
                var top = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
                // Eine fremde Insel darüber zählt nicht, es geht um das, was unter ihr kommt.
                while top > 0, top != window.windowNumber,
                      let info = (CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(top)) as? [[CFString: Any]])?.first,
                      let level = info[kCGWindowLayer] as? Int, level > window.level.rawValue {
                    top = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: top)
                }
                return top == window.windowNumber
            }
            let h = view.geometry.barHeight
            check(view.tabWidthForTesting == bare.width && window.frame.minX == bare.minX && window.frame.width > bare.width + 100 && window.frame.height == h + 20,
                  "Angeheftet: Der Task steht unter den Dreiecken, in der Menüleiste bleibt die Insel gleich breit")
            check(reached { owner(20, 10) && owner(bare.width + 60, h + 8) } && !owner(bare.width + 60, 10),
                  "Angeheftet: Klicks neben den Dreiecken gehen weiter an die Menüleiste")
        }
        toggle(id: plan.todos[1].id)
        check(closed(), "Angeheftet: Abhaken räumt den Streifen weg")
        // Der Fokus-Check fragt auch bei angeheftetem Task, der Task bleibt darunter stehen.
        for _ in 0..<2 { cycleMark(id: plan.todos[2].id) }
        func pinFits() -> Bool {
            view.drawnTabForTesting == view.tabWidthForTesting
                && reached { view.window?.frame.size == NSSize(width: view.restWidth, height: view.geometry.barHeight + 20) }
        }
        let calm = !view.asksFocus && pinFits()
        // Gerade wurde etwas abgehakt: Erst die zweite Prüfung fragt.
        for m in [91.0, 200] { passTimeForTesting(minutes: m) }
        check(calm && view.asksFocus && pinFits(), "Angeheftet: Der Fokus-Check fragt trotzdem, der Task bleibt darunter stehen")
        answerFocus()
        cycleMark(id: plan.todos[2].id)
        _ = closed()
        // Anheften, sofort lösen und wieder anheften, noch während sich die Insel bewegt.
        let quick = plan.todos[2].id
        for _ in 0..<2 { cycleMark(id: quick) }
        wait(0.05)
        cycleMark(id: quick)
        wait(0.05)
        for _ in 0..<2 { cycleMark(id: quick) }
        let tall = view.geometry.barHeight + 20
        wait(0.6)
        let shownAgain = reached { view.visibleHeightForTesting == tall && view.window?.frame.height == tall }
        cycleMark(id: quick)
        check(shownAgain && closed(), "Angeheftet: Schnelles Umschalten endet immer im richtigen Zustand")

        // Fokus: Zeiten eingeben, Frage erscheint, Klick beantwortet sie und öffnet die Liste.
        func enter(_ i: Int, _ text: String) {
            settings.minutesForTesting[i].stringValue = text
            settings.controlTextDidEndEditing(Notification(name: NSControl.textDidEndEditingNotification))
        }
        // Fragen: hinzufügen, entfernen, jedes Mal eine andere, weg nach der ersten Eingabe.
        // Sprache: wechselt sofort überall, auch die mitgelieferten Fragen, und wieder zurück.
        func language(_ i: Int) {
            if let c = settings.languageForTesting { click(c, c.convert(NSPoint(x: c.rect(i).midX, y: c.bounds.midY), to: nil)) }
            // Der Wechsel baut alles neu auf und kommt erst nach dem Klick dran. Ist der Rechner ausgelastet, dauert das.
            _ = reached { Language.current == Language.allCases[i] }
            wait(0.1)
        }
        Prefs.shared.questions = Questions.standard()
        let standard = Prefs.shared.questions
        language(1)
        let german = Language.current == .german && Prefs.shared.questions == Questions.standard(.german) && settings.isOpen
            && ListItem.Section.past.title == "Vortage" && island.viewForTesting?.list.question.map(Questions.standard(.german).contains) == true
        language(0)
        check(german && Language.current == .english && Prefs.shared.questions == standard && settings.isOpen,
              "Sprache: wechselt sofort, die mitgelieferten Fragen gehen mit, die Einstellungen bleiben offen")
        guard let view = island.viewForTesting, let tile = widget.viewForTesting else { print("FEHLER Insel oder Widget fehlt nach dem Sprachwechsel"); exit(1) }
        view.list.hidesLower = false
        tile.list.hidesLower = false
        let questionsBefore = Prefs.shared.questions
        if let field = settings.newQuestionForTesting, let rows = settings.questionListForTesting {
            field.stringValue = " Was zählt heute? "
            settings.controlTextDidEndEditing(Notification(name: NSControl.textDidEndEditingNotification, object: field))
            let added = Prefs.shared.questions == questionsBefore + ["Was zählt heute?"] && rows.questions == Prefs.shared.questions && field.stringValue.isEmpty
            rows.scrollToEnd()
            let last = rows.rect(rows.questions.count - 1)
            click(rows, rows.convert(NSPoint(x: last.midX, y: last.midY), to: nil))
            let keptByText = Prefs.shared.questions.count == questionsBefore.count + 1
            click(rows, rows.convert(NSPoint(x: last.maxX - 18, y: last.midY), to: nil))
            // Tastenkürzel ohne Menüleiste: Cmd+A markiert alles.
            field.stringValue = "abc"
            field.window?.makeKey()
            field.window?.makeFirstResponder(field)
            field.currentEditor()?.selectedRange = NSRange(location: 3, length: 0)
            if let window = field.window, let press = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: window.windowNumber,
                                                                       context: nil, characters: "a", charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0) { NSApp.sendEvent(press) }
            check(field.currentEditor()?.selectedRange == NSRange(location: 0, length: 3), "Einstellungen: Die üblichen Tastenkürzel wirken in den Eingabefeldern")
            field.abortEditing()
            field.stringValue = ""
            field.window?.makeFirstResponder(nil)
            check(added && keptByText && Prefs.shared.questions == questionsBefore, "Fragen: lassen sich in den Einstellungen hinzufügen und mit (x) entfernen")
        } else { check(false, "Fragen: Einstellungen fehlen") }
        replaceForTesting(DayPlan(day: DayPlan.dayKey(Date())))
        view.collapseNow()
        _ = closed()
        view.expandNow()
        let one = view.list.question
        view.collapseNow()
        _ = closed()
        view.expandNow()
        check(one != nil && view.list.question != one && view.list.showsQuestion && tile.list.question == view.list.question,
              "Fragen: Die leere Liste zeigt jedes Mal eine andere, Insel und Widget dieselbe")
        view.list.beginEditing(.new)
        type(view.list, "eins")
        view.list.submit()
        let whileTyping = view.list.showsQuestion && view.list.editing == .new
        view.list.finishEditing(commit: false)
        check(whileTyping && !view.list.showsQuestion && view.list.settledForTesting && view.list.rects()[0].minY == 0,
              "Fragen: bleibt beim Eintippen stehen und verschwindet danach")
        enter(0, "200")
        let swapped = Prefs.shared.focusFirst == 90...200 && focus.first == 90...200
        enter(0, "abc")
        let kept2 = Prefs.shared.focusFirst == 90...200
        enter(1, "45")
        enter(0, "45")
        enter(1, "90")
        check(swapped && kept2 && Prefs.shared.focusFirst == 45...90, "Fokus: Zeiten lassen sich einstellen, Vertauschtes und Unlesbares schadet nicht")
        replaceForTesting(Self.plan(["a", "b", "c"], done: [0]))
        view.collapseNow()
        _ = closed()
        passTimeForTesting(minutes: 91)
        let shown = view.asksFocus && reached { view.window?.frame.size == NSSize(width: view.restWidth, height: view.geometry.barHeight) }
        view.mouseEntered(with: NSEvent())
        wait(0.3)
        let waits = !view.expanded
        click(view, NSPoint(x: 20, y: 10))
        check(shown && waits && view.expanded && !view.asksFocus && !focus.isAsking, "Fokus: Die Frage bleibt stehen, bis ein Klick sie wegnimmt und die Liste öffnet")
        view.mouseExited(with: NSEvent())
        view.collapseNow()
        passTimeForTesting(minutes: 91)
        let asking = focus.isAsking
        toggle(id: plan.todos[1].id)
        check(asking && !focus.isAsking && !view.asksFocus, "Fokus: Abhaken nimmt die Frage weg")
        check(closed(), "Fokus: Danach ist die Insel wieder so klein wie vorher")

        // Tageswechsel: Der Tag kommt in den Verlauf und lässt sich fortsetzen, wenn er noch einmal beginnt.
        let today = DayPlan.dayKey(Date()), yesterday = Days.adding(-1, to: today)
        let finished = Self.plan(["a", "b"], done: [0])
        replaceForTesting(finished)
        // Im Fokus bleibt ein Todo stehen und zählt so lange nicht zu den Vortagen.
        var focused = Self.plan(["a", "b", "c"])
        focused.addStep("b1", to: focused.todos[1].id)
        focused.cycleMark(id: focused.todos[0].id)
        for _ in 0..<2 { focused.cycleMark(id: focused.todos[1].steps[0].id) }
        // Ein erledigtes Untertodo bleibt im Verlauf, kommt aber nicht mit in den neuen Tag.
        var withDone = focused
        withDone.addStep("b2", to: focused.todos[1].id)
        withDone.toggleStep(id: withDone.todos[1].steps[1].id)
        replaceForTesting(withDone)
        rollForTesting(to: Days.adding(1, to: today))
        let stays = plan.todos == Array(focused.todos.prefix(2)) && plan.pinned?.title == "b1" && view.list.past.map(\.todo.title) == ["c"]
            && savedHistoryForTesting.day(today) == withDone
        remove(id: plan.todos[0].id)
        let returns = view.list.past.map(\.todo.title) == ["a", "c"]
        rollForTesting(to: today)
        check(stays && returns, "Tageswechsel: Was im Fokus ist, bleibt stehen, entfernt steht es wieder bei den Vortagen \([stays, returns])")
        replaceForTesting(History())
        replaceForTesting(finished)
        rollForTesting(to: Days.adding(1, to: today))
        let rolled = plan.todos.isEmpty && savedHistoryForTesting.day(today) == finished
        rollForTesting(to: today)
        check(rolled && plan == finished, "Tageswechsel hebt den Tag im Verlauf auf und beginnt leer, eine Rückkehr setzt ihn fort")
        view.expandNow()
        view.list.beginEditing(.existing(plan.todos[1].id))
        view.list.field?.stringValue = "b geändert"
        rollForTesting(to: Days.adding(1, to: today))
        check(savedHistoryForTesting.day(today)?.todos[1].title == "b geändert" && view.list.editing == nil, "Tageswechsel: Ein gerade bearbeiteter Text wird übernommen")
        rollForTesting(to: today)
        view.collapseNow()
        let folder = Self.folder.map { HistoryFile(url: $0.appendingPathComponent("verlauf.json")) }
        try? folder?.save(Self.history())
        check(folder?.load() == Self.history(), "Verlauf: Speichern und Lesen klappt innerhalb der Sandbox")

        replaceForTesting(History(days: [
            DayPlan(day: yesterday, todos: [Todo(id: "x", title: "offen"), Todo(id: "y", title: "am Tag erledigt", done: true)]),
            DayPlan(day: Days.adding(-20, to: today), todos: [Todo(id: "z", title: "alt")]),
        ]))
        view.expandNow()
        click(view, view.pastPointForTesting)
        guard past.isOpen, let window = past.viewForTesting else { print("FEHLER Knopf öffnet den Rückblick nicht"); exit(1) }
        func saved(_ id: String) -> Todo? { savedHistoryForTesting.days.flatMap(\.todos).first { $0.id == id } }
        func clickMark(_ id: String) { if let p = window.list.markForTesting(id) { click(window, p) } }
        clickMark("x")
        let late = saved("x")
        clickMark("x")
        clickMark("y")
        check(late?.done == true && late?.late == true && saved("x")?.done == false && saved("y")?.done == true && saved("y")?.late == false,
              "Rückblick: Klick trägt ein offenes Todo nach und nimmt das zurück, am Tag Erledigtes bleibt stehen")
        clickMark(finished.todos[1].id)
        check(plan.todos[1].done && !plan.todos[1].late, "Rückblick: Heutiges wird ganz normal abgehakt")
        check(window.list.headingsForTesting.first?.hasPrefix(L("This week", "Diese Woche")) == true && !window.forward.isEnabled, "Rückblick: beginnt mit dieser Woche")
        func press(_ button: NSView) { click(window, button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)) }
        press(window.back)
        let week = window.list.headingsForTesting.first?.hasPrefix(L("Last week", "Letzte Woche")) == true && window.offset == -1 && window.forward.isEnabled
        for _ in 0..<9 { press(window.back) }
        check(week && !window.back.isEnabled && window.offset < -1 && window.offset > -9, "Rückblick: Der Pfeil führt in die Vorwochen, bis zum ersten Todo")
        func pick(_ choice: ChoiceView, _ i: Int) { click(window, choice.convert(NSPoint(x: choice.rect(i).midX, y: choice.bounds.midY), to: nil)) }
        pick(window.modes, 1)
        check(window.mode == .triangles && window.offset == 0 && window.mosaic.items.map(\.todo.id) == ["x", "y"] + plan.todos.map(\.id),
              "Rückblick: Die letzten sieben Tage als Dreiecke, das älteste zuerst")
        click(window, window.mosaic.centerForTesting(0))
        check(saved("x")?.late == true && window.mosaic.items[0].todo.late, "Rückblick: Klick auf ein blaues Dreieck trägt das Todo nach")
        pick(window.tiles, 1)
        check(window.period == .week, "Rückblick: Felder wählen den Zeitraum")
        press(window.closeButton)
        check(!past.isOpen, "Rückblick: (x) schließt das Fenster")

        // Widget mit den Dreiecken: Zeitraum wechseln, nachgetragenes erscheint, Klick öffnet den Rückblick.
        guard let mini = triangles.view else { print("FEHLER Dreiecke-Widget fehlt"); exit(1) }
        let periodBefore = Prefs.shared.trianglesPeriod
        func choose(_ i: Int) { click(mini, mini.choice.convert(NSPoint(x: mini.choice.rect(i).midX, y: 12), to: nil)) }
        choose(4)
        let year = mini.period == .year && Prefs.shared.trianglesPeriod == .year && mini.mosaic.items.count >= 2
        choose(0)
        check(year && mini.period == .days && mini.mosaic.items.first?.todo.late == true && mini.mosaic.items.count == 2 + plan.todos.count,
              "Dreiecke-Widget: wechselt den Zeitraum und zeigt dieselben Todos wie der Rückblick")
        // Die Mitte eines Dreiecks ist nur gefüllt, wenn das Todo erledigt ist.
        replaceForTesting(Self.plan(["a", "b", "c"], done: [1]))
        func fillsOnlyDone(_ view: MosaicView) -> Bool {
            guard Set(view.items.map(\.todo.done)).count == 2, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return false }
            view.cacheDisplay(in: view.bounds, to: rep)
            let scale = CGFloat(rep.pixelsWide) / view.bounds.width
            return view.items.indices.allSatisfy { i in
                let c = view.mosaic.corners(i), x = (c[0].x + c[1].x + c[2].x) / 3, y = (c[0].y + c[1].y + c[2].y) / 3
                return ((rep.colorAt(x: Int(x * scale), y: Int(y * scale))?.alphaComponent ?? 0) > 0.5) == view.items[i].todo.done
            }
        }
        check(fillsOnlyDone(mini.mosaic), "Dreiecke-Widget: Offene Todos sind nur ein Rahmen, erledigte gefüllt")
        // Untertodos sind auch hier die Seiten des Dreiecks, außer sie sind ausgeschaltet.
        if let i = mini.mosaic.items.firstIndex(where: { !$0.todo.done }) {
            let c = mini.mosaic.mosaic.corners(i), middle = CGPoint(x: (c[0].x + c[1].x + c[2].x) / 3, y: (c[0].y + c[1].y + c[2].y) / 3)
            /// Die Farbe jeder Seite: grün, pink oder blau. Gemessen wird rund um die Mitte der Seite, wo die Linie am deutlichsten ist.
            func colors() -> String {
                guard let rep = mini.mosaic.bitmapImageRepForCachingDisplay(in: mini.mosaic.bounds) else { return "" }
                mini.mosaic.cacheDisplay(in: mini.mosaic.bounds, to: rep)
                let scale = CGFloat(rep.pixelsWide) / mini.mosaic.bounds.width
                return (0..<3).map { k in
                    let side = CGPoint(x: (c[k].x + c[(k + 1) % 3].x) / 2, y: (c[k].y + c[(k + 1) % 3].y) / 2)
                    let line = stride(from: 0.8, through: 1.1, by: 0.02).compactMap { t in
                        rep.colorAt(x: Int((middle.x + (side.x - middle.x) * t) * scale), y: Int((middle.y + (side.y - middle.y) * t) * scale))?.usingColorSpace(.sRGB)
                    }.max { $0.alphaComponent < $1.alphaComponent }
                    guard let line, line.alphaComponent > 0.5 else { return "-" }
                    let (r, g, b) = (line.redComponent, line.greenComponent, line.blueComponent)
                    return g > r && g > b ? "g" : r > b ? "p" : "b"
                }.joined()
            }
            let id = mini.mosaic.items[i].todo.id
            let changed = DayPlan(day: plan.day, todos: plan.todos.map { todo in
                var todo = todo
                if todo.id == id { todo.steps = [Step(title: "1", done: true), Step(title: "2"), Step(title: "3", done: true)] }
                return todo
            })
            Prefs.shared.showSteps = true
            replaceForTesting(changed)
            let on = colors()
            let found = (0..<3).map { side in
                mini.mosaic.hoverForTesting(i, side: side)
                return mini.mosaic.hoveredStep?.step.title ?? "-"
            }
            check(found == ["1", "2", "3"], "Dreiecke-Widget: Jede Seite zeigt beim Überfahren ihr eigenes Untertodo \(found)")
            mini.mosaic.mouseExited(with: NSEvent())
            check(mini.mosaic.hoveredStep == nil && mini.mosaic.hovered == nil, "Dreiecke-Widget: Ohne Maus ist das Untertodo wieder weg")
            let small = WidgetView(frame: NSRect(x: 0, y: 0, width: 170, height: 170))
            small.wide = false
            small.plan = changed
            small.hoverForTesting(1)
            let pointed = small.hovered
            small.hoverForTesting(nil)
            check(pointed == (changed.base + changed.extras)[1].id && small.hovered == nil, "Kleines Widget: Die Maus auf einem Kreis zeigt sein Todo, daneben nicht")
            Prefs.shared.showSteps = false
            settings.onChange?()
            let off = colors()
            check(on == "gpg" && off == "bbb", "Dreiecke-Widget: Untertodos färben ihre Seite, offen pink und erledigt grün, ausgeschaltet nicht (\(on), \(off))")
            Prefs.shared.showSteps = true
            replaceForTesting(DayPlan(day: plan.day, todos: plan.todos.map { todo in
                var todo = todo
                if todo.id == id { todo.steps = (1...3).map { Step(title: "\($0)", done: true) } }
                return todo
            }))
            let all = colors()
            check(all == "ggg" && fillsOnlyDone(mini.mosaic), "Dreiecke-Widget: Sind nur die Untertodos erledigt, bleibt das Dreieck ein Rahmen (\(all))")
            Prefs.shared.showSteps = false
            replaceForTesting(Self.plan(["a", "b", "c"], done: [1]))
        }
        click(mini, NSPoint(x: 85, y: 80))
        check(past.isOpen && past.viewForTesting?.mode == .triangles && past.viewForTesting?.period == .days, "Dreiecke-Widget: Klick öffnet den Rückblick im selben Zeitraum")
        check(past.viewForTesting.map { fillsOnlyDone($0.mosaic) } == true, "Rückblick: Offene Todos sind nur ein Rahmen, erledigte gefüllt")
        past.close()
        Prefs.shared.trianglesPeriod = periodBefore
        triangles.enabled = false
        check(triangles.view == nil, "Dreiecke-Widget: lässt sich ausschalten")
        testTopics()
        topicChecks(check)
        neighborChecks(check)
        Prefs.shared.showSteps = true
        print(failed ? "ENDE MIT FEHLERN" : "ENDE OHNE FEHLER")
        exit(failed ? 1 : 0)
    }

    /// Gibt die Ansichten als PNG (Base64) aus. In Dateien außerhalb ihres eigenen Ordners darf die App nicht schreiben.
    private func printPictures() {
        func picture(_ name: String, _ view: NSView?) {
            guard let view, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: rep)
            if let png = rep.representation(using: .png, properties: [:]) { print("\(name) \(png.base64EncodedString())") }
        }
        guard let view = island.viewForTesting, let tile = widget.viewForTesting else { exit(1) }
        view.animated = false
        widget.animated = false
        let titles = Self.titles
        let states: [(String, DayPlan)] = [
            ("leer", Self.plan([])),
            ("voll", Self.plan(titles)),
            ("platz", Self.plan(titles, done: [0])),
            ("zusatz", Self.plan(titles, done: [0, 2], then: [Self.dentist])),
            ("fertig", Self.plan(titles, done: [0, 1, 2])),
            ("haken", Self.plan(titles, done: [0, 1, 2], then: [Self.dentist])),
            ("haken2", Self.plan(titles, done: [0, 1, 2], then: [Self.dentist, L("Water the plants", "Blumen gießen")])),
            ("zusatz-fertig", Self.plan(titles, done: [0], then: [Self.dentist], finished: 1)),
            ("zusatz-trio", Self.plan(titles, done: [0, 1, 2], then: [Self.dentist, "x", "y"], finished: 3)),
            ("zusatz-trio2", Self.plan(titles, done: [0], then: [Self.dentist, "x", "y", "z", "w"], finished: 4)),
            ("zusatz3", Self.plan(titles, done: [0, 1, 2], then: [Self.dentist, L("Water the plants", "Blumen gießen"), L("Buy bread", "Brot kaufen")])),
        ]
        for (name, state) in states {
            replaceForTesting(state)
            view.collapseNow()
            picture("\(name)-ruhe", view)
            view.expandNow()
            picture("\(name)-insel", view)
            if name == "voll" {
                view.list.hoverForTesting(1)
                picture("x-insel", view)
                view.list.hoverForTesting(2, onClose: true)
                picture("x-heiss", view)
                view.list.hoverForTesting(nil)
            }
            tile.wide = true
            picture("\(name)-widget", tile)
            tile.wide = false
            picture("\(name)-klein", tile)
        }
        do {
            Prefs.shared.showSteps = true
            var p = Self.plan(titles, done: [2])
            for t in Self.stepTitles { p.addStep(t, to: p.todos[0].id) }
            p.toggleStep(id: p.todos[0].steps[0].id)
            p.addStep(L("Find the login", "Zugang suchen"), to: p.todos[1].id)
            for marks in 0..<3 {
                if marks > 0 { p.cycleMark(id: p.todos[0].id) }
                replaceForTesting(p)
                view.collapseNow()
                picture("schritte\(marks)-ruhe", view)
                view.expandNow()
                picture("schritte\(marks)-insel", view)
                tile.wide = false
                picture("schritte\(marks)-klein", tile)
            }
            var f = Self.plan(titles)
            for t in Self.stepTitles { f.addStep(t, to: f.todos[0].id) }
            f.addStep(L("Find the login", "Zugang suchen"), to: f.todos[1].id)
            f.toggleStep(id: f.todos[0].steps[0].id)
            f.cycleMark(id: f.todos[1].steps[0].id)
            for _ in 0..<2 { f.cycleMark(id: f.todos[0].steps[1].id) }
            replaceForTesting(f)
            view.collapseNow()
            picture("fokus-schritt-ruhe", view)
            view.expandNow()
            view.list.openSteps = Set(f.todos.prefix(2).map(\.id))
            picture("fokus-schritt-insel", view)
            view.list.openSteps = []
            tile.hoverForTesting(0)
            picture("fokus-schritt-klein", tile)
            replaceForTesting(p)
            tile.hoverForTesting(0)
            picture("schritte-klein-maus", tile)
            var many = p
            for i in 0..<5 { many.add("\(i)") }
            replaceForTesting(many)
            picture("schritte-klein-viele", tile)
            replaceForTesting(p)
            tile.hoverForTesting(2)
            picture("schritte-klein-ohne", tile)
            tile.hoverForTesting(nil)
            view.list.openSteps = [p.todos[0].id]
            view.list.onHeight?(true)
            view.list.hoverForTesting(1)
            picture("schritte-auf", view)
            view.list.openSteps = [p.todos[1].id]
            view.list.onHeight?(true)
            view.list.hoverForTesting(1)
            picture("schritte-auf2", view)
            tile.wide = true
            tile.list.openSteps = [p.todos[1].id]
            tile.list.onHeight?(true)
            picture("schritte-widget", tile)
            tile.list.openSteps = []
            view.list.openSteps = []
            replaceForTesting(Self.plan(titles))
            view.list.hoverForTesting(1)
            picture("schritte-knopf", view)
            view.list.beginEditing(.newStep(plan.todos[1].id))
            picture("schritte-eingabe", view)
            view.list.finishEditing(commit: false)
            view.list.openSteps = []
            view.list.hoverForTesting(nil)
        }
        for (name, state) in [("voll", Self.plan(titles)), ("zusatz", Self.plan(titles, done: [0], then: [Self.dentist]))] {
            replaceForTesting(state)
            view.collapseNow()
            view.asksFocus = true
            picture("fokus-\(name)", view)
            view.asksFocus = false
        }
        replaceForTesting(Projects([L("Redesign the website", "Website neu gestalten"), L("Plan the summer trip", "Sommerreise planen"), L("Learn to bake bread", "Brot backen lernen")], since: Days.adding(-3, to: plan.day)))
        view.expandNow()
        picture("projekte-ruhe", view)
        view.list.setLower(true)
        picture("projekte-zu", view)
        view.list.openSection = .projects
        view.list.hoverForTesting(view.list.items.count - 4)
        picture("projekte-auf", view)
        view.list.hoverForTesting(nil)
        tile.wide = true
        tile.list.setLower(true)
        picture("widget-unten", tile)
        tile.list.openSection = .projects
        picture("projekte-widget", tile)
        do {
            let before = plan
            for i in [2, 1] { markProject(id: projects.items[i].id) }
            view.list.hoverForTesting(nil)
            picture("projekte-lila", view)
            view.list.openSection = nil
            view.list.setLower(false)
            replaceForTesting(DayPlan(day: before.day))
            picture("vorschlag-insel", view)
            view.list.beginEditing(.suggestion(projects.items[0].id))
            picture("vorschlag-eingabe", view)
            view.list.finishEditing(commit: false)
            tile.list.openSection = nil
            picture("vorschlag-widget", tile)
            replaceForTesting(before)
            view.list.openSection = .projects
            tile.list.openSection = .projects
        }
        replaceForTesting(Projects((1...14).map { L("Project", "Projekt") + " \($0)" + ($0 == 2 ? L(" with a rather long name behind it", " mit einem ziemlich langen Namen dahinter") : "") }, since: Days.adding(-40, to: plan.day)))
        picture("projekte-lang", view)
        view.list.toggleAll()
        picture("projekte-alle", view)
        for i in [2, 1] { markProject(id: projects.items[i].id) }
        picture("projekte-alle-lila", view)
        picture("projekte-alle-lila-widget", tile)
        replaceForTesting(Self.history())
        view.list.openSection = .past
        tile.list.openSection = .past
        if case .past(let p)? = view.list.items.last(where: { if case .past = $0 { true } else { false } }) { toggle(day: p.day, id: p.todo.id) }
        picture("vortage-insel", view)
        picture("vortage-widget", tile)
        replaceForTesting(History())
        picture("vortage-leer", tile)
        tile.list.openSection = nil
        view.collapseNow()
        for wide in [true, false] {
            tile.wide = wide
            tile.asksFocus = true
            picture("fokus-widget-\(wide)", tile)
        }
        tile.asksFocus = false
        do {
            var p = Self.plan(Self.titles, done: [2])
            p.cycleMark(id: p.todos[1].id)
            for _ in 0..<2 { p.cycleMark(id: p.todos[0].id) }
            replaceForTesting(p)
            view.collapseNow()
            picture("pin-ruhe", view)
            view.asksFocus = true
            picture("pin-frage", view)
            view.asksFocus = false
            view.expandNow()
            picture("pin-insel", view)
            tile.wide = false
            picture("pin-klein", tile)
            let demo = FocusDemo(frame: NSRect(x: 0, y: 0, width: 308, height: FocusDemo.height))
            for i in 0..<4 {
                if i > 0 { demo.step() }
                picture("demo-\(i)", demo)
            }
            let second = ProjectDemo(frame: NSRect(x: 0, y: 0, width: 308, height: ProjectDemo.height))
            for i in 0..<5 {
                if i > 0 { second.step() }
                picture("projektdemo-\(i)", second)
            }
        }
        do {
            topicTiles.animated = false
            func names(_ n: Int) -> Projects {
                Projects([L("Plant the hedge", "Hecke pflanzen"), L("Repair the fence and paint it before the winter comes", "Zaun reparieren und streichen, bevor der Winter kommt"), L("Order seeds", "Samen bestellen"),
                          L("Build a raised bed", "Hochbeet bauen"), L("Clean the shed", "Schuppen aufräumen"), L("Compare mowers", "Rasenmäher vergleichen"), L("Rain barrel", "Regentonne")].prefix(n).map { $0 }, since: Days.adding(-3, to: plan.day))
            }
            replaceForTesting(Topics([Topic(id: "bild", title: L("Garden", "Garten"), projects: names(7))]))
            let tile = topicTiles.tileForTesting("bild")
            picture("thema", tile?.view)
            tile?.view.list.setLower(true)
            picture("thema-auf", tile?.view)
            for p in topics.items[0].projects.items.prefix(3) { markProject(id: p.id) }
            picture("thema-lila", tile?.view)
            tile?.view.list.hoverForTesting(0, onClose: true)
            picture("thema-maus", tile?.view)
            tile?.view.list.hoverForTesting(nil)
            markProject(id: topics.items[0].projects.items[3].id)
            picture("thema-hinweis", tile?.view)
            topicTiles.show(hint: nil)
            let some = topics.items[0].projects.items
            for t in Self.stepTitles { for p in [some[0], some[3], some[6]] { addStep(t, to: p.id) } }
            addStep(Self.stepTitles[0], to: some[1].id)
            for i in [0, 3] { toggleStep(id: topics.items[0].projects.items[i].steps[0].id) }
            for s in topics.items[0].projects.items[6].steps { toggleStep(id: s.id) }
            tile?.view.list.openSteps = [some[0].id, some[1].id, some[3].id]
            tile?.layout()
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            picture("thema-schritte", tile?.view)
            tile?.view.list.openSteps = []
            picture("thema-schritte-zu", tile?.view)
            tile?.view.list.hoverForTesting(1)
            picture("thema-schritte-maus", tile?.view)
            tile?.view.list.hoverForTesting(5)
            picture("thema-schritte-neu", tile?.view)
            tile?.view.list.hoverForTesting(nil)
            tile?.view.list.beginEditing(.title)
            picture("thema-eingabe", tile?.view)
            tile?.view.list.finishEditing(commit: false)
            replaceForTesting(Topics([Topic(id: "bild", title: L("Garden", "Garten"), projects: names(2))]))
            picture("thema-kurz", tile?.view)
            var many = names(7)
            for i in 8...14 { many.add(L("Project", "Projekt") + " \(i)", on: plan.day) }
            replaceForTesting(Topics([Topic(id: "bild", title: L("Garden", "Garten"), projects: many), Topic(title: L("New year", "Neues Jahr"), projects: names(3))]))
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            picture("thema-lang", tile?.view)
            remove(id: topics.items[0].projects.items[4].id)
        }
        settings.open(below: view.window?.frame ?? .zero, makeKey: false)
        picture("einstellungen", settings.viewForTesting)
        replaceForTesting(Topics())
        replaceForTesting(Self.plan(titles, done: [0], then: [Self.dentist]))
        replaceForTesting(Self.history())
        past.open(near: .zero, makeKey: false)
        if let window = past.viewForTesting {
            picture("rueck-tage", window)
            window.step(-1)
            picture("rueck-woche", window)
            window.select(mode: .triangles)
            picture("rueck-7", window)
            window.select(period: .month)
            window.mosaic.hoverForTesting(12)
            picture("rueck-monat", window)
            window.mosaic.hoverForTesting(nil)
            window.select(period: .quarter)
            picture("rueck-quartal", window)
            window.select(period: .year)
            picture("rueck-jahr", window)
        }
        if let mini = triangles.view {
            let before = mini.period
            for p in Period.allCases {
                mini.period = p
                picture("mini-\(p.rawValue)", mini)
            }
            mini.period = .month
            mini.mosaic.hoverForTesting(12)
            picture("mini-maus", mini)
            for p in [Period.days, .month] {
                mini.period = p
                let open = mini.mosaic.items.indices.filter { !mini.mosaic.items[$0].todo.steps.isEmpty }
                for side in 0..<3 {
                    if let i = open.first { mini.mosaic.hoverForTesting(i, side: side) }
                    picture("mini-seite-\(p.rawValue)-\(side)", mini)
                }
            }
            mini.period = before
            replaceForTesting(History())
            replaceForTesting(DayPlan(day: plan.day))
            picture("mini-leer", mini)
        }
        exit(0)
    }
}
