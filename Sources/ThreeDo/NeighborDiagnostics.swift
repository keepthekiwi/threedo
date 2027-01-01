import AppKit
import ThreeDoCore

/// Prüfungen, ob die Insel einer anderen App ausweicht. Den Nachbarn spielt ein durchsichtiges Fenster der Testfassung.
/// Sie laufen mit "--nachbar-test --unsichtbar --auch-verdeckt", ohne dass etwas zu sehen ist.
extension AppDelegate {
    func neighborChecks(_ check: (Bool, String) -> Void) {
        func reached(_ condition: () -> Bool) -> Bool {
            let end = Date().addingTimeInterval(4)
            while !condition(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
            return condition()
        }
        guard let screen = NSScreen.screens.first?.frame, let own = Bundle.main.bundleIdentifier, island.viewForTesting != nil else {
            return check(false, "Nachbar: Insel fehlt")
        }
        let follows = island.followNeighbor
        let other = ToolPanel(level: .screenSaver, behavior: [.canJoinAllSpaces, .stationary, .ignoresCycle])
        other.alphaValue = 0
        other.ignoresMouseEvents = true
        func neighbor(maxX: CGFloat) {
            other.setFrame(NSRect(x: screen.minX + 100, y: screen.maxY - 34, width: maxX - screen.minX - 100, height: 34), display: true)
            other.orderFrontRegardless()
        }
        // Zehnmal so oft wie sonst nachsehen, also alle 0,2 bis 0,3 Sekunden.
        Neighbor.paceForTesting = 0.1
        island.followNeighbor = true
        island.setNeighborForTesting(nil)
        let home = island.viewForTesting?.window?.frame ?? .zero
        defer {
            other.orderOut(nil)
            Neighbor.paceForTesting = 1
            Neighbor.lookupFailsForTesting = false
            island.setNeighborForTesting(Prefs.shared.neighbor)
            island.followNeighbor = follows
        }

        let near = home.maxX + 150, far = near + 100, full = screen.maxX - home.width
        neighbor(maxX: near)
        island.setNeighborForTesting(own)
        guard let view = island.viewForTesting, let window = view.window else { return check(false, "Nachbar: Insel fehlt") }
        view.animated = false
        view.staysOpen = true
        /// In der ersten Reihe rechts neben `x`.
        func beside(_ x: CGFloat) -> Bool { window.frame.origin == NSPoint(x: x + IslandPlacement.gap, y: home.minY) }
        func below() -> Bool { window.frame == home.offsetBy(dx: 0, dy: -view.geometry.barHeight) }

        check(reached { beside(near) }, "Nachbar: Die Insel sitzt rechts daneben")
        neighbor(maxX: far)
        check(reached { beside(far) }, "Nachbar: Wird er breiter, rückt die Insel mit")
        // Die Meldung, dass der Bildschirm wieder an ist, bleibt aus.
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.screensDidSleepNotification, object: NSWorkspace.shared)
        neighbor(maxX: near)
        check(reached { beside(near) }, "Nachbar: Auch ohne Meldung vom Aufwachen rückt die Insel mit")

        // Endet irgendein Programm, meldet macOS den Nachbarn kurz als nicht gestartet.
        Neighbor.lookupFailsForTesting = true
        let moved = { () -> Bool in
            let end = Date().addingTimeInterval(0.7)
            while Date() < end {
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
                if !beside(near) { return true }
            }
            return false
        }()
        Neighbor.lookupFailsForTesting = false
        check(!moved, "Nachbar: Findet macOS ihn kurz nicht, bleibt die Insel stehen")

        neighbor(maxX: full)
        check(reached(below), "Nachbar: Ist rechts kein Platz mehr, hängt die Insel darunter")
        view.expandNow()
        let top = window.frame.maxY
        check(view.windowExpanded && top == home.maxY - view.geometry.barHeight && window.frame.minX == home.minX && window.frame.height > 100,
              "Nachbar: Die Liste klappt auch in der zweiten Reihe auf")
        neighbor(maxX: near)
        RunLoop.main.run(until: Date().addingTimeInterval(0.7))
        view.list.onHeight?(false)
        check(window.frame.maxY == top && window.frame.minX == home.minX, "Nachbar: Eine offene Liste bleibt stehen")
        view.collapseNow()
        check(reached { beside(near) }, "Nachbar: Danach sitzt die Insel wieder rechts daneben")
        other.orderOut(nil)
        check(reached { window.frame == home }, "Nachbar: Ist er weg, steht die Insel wieder an ihrem alten Platz")
    }

    func runNeighborChecks() {
        setlinebuf(stdout)
        var failed = false
        neighborChecks { ok, text in
            print((ok ? "ok     " : "FEHLER ") + text)
            if !ok { failed = true }
        }
        print(failed ? "ENDE MIT FEHLERN" : "ENDE OHNE FEHLER")
        exit(failed ? 1 : 0)
    }
}
