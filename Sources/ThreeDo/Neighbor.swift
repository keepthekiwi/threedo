import AppKit

/// Findet die Insel einer anderen App (`Prefs.neighbor`), damit ThreeDo rechts daneben sitzt.
///
/// Gelesen werden nur Größe und Ort, dafür braucht es keine Freigabe. macOS meldet Änderungen an fremden Fenstern
/// nicht von selbst, deshalb schaut ThreeDo alle zwei Sekunden nach. Läuft diese App nicht oder ist der Bildschirm aus,
/// reicht es alle zehn Sekunden. Ganz hört es nie auf: Bliebe eine Meldung von macOS aus, fände ThreeDo den Nachbarn sonst
/// nicht wieder.
@MainActor
final class Neighbor: NSObject {
    private let bundleID: String?
    /// Der Name des Nachbarn für die Einstellungen. `nil`, wenn keiner angegeben oder installiert ist.
    static var name: String? {
        Prefs.shared.neighbor.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }?.deletingPathExtension().lastPathComponent
    }
    private(set) var frames: [CGRect] = []
    var onChange: (() -> Void)?
    var enabled = false {
        didSet { if enabled != oldValue { look() } }
    }
    /// Nur für Prüfungen: schaut öfter nach, damit sie nicht lange warten.
    static var paceForTesting = 1.0
    /// Nur für Prüfungen: macOS findet die App gerade nicht, obwohl sie läuft.
    static var lookupFailsForTesting = false
    private var pid: pid_t?
    private var timer: Timer?
    private var apps: NSKeyValueObservation?

    init(bundleID: String? = Prefs.shared.neighbor) {
        self.bundleID = bundleID
        super.init()
        guard bundleID != nil else { return }
        // Die Meldungen machen es nur schneller, verlassen wird sich auf keine.
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(look), name: NSWorkspace.screensDidWakeNotification, object: nil)
        // Für Apps ohne Dock-Symbol schickt macOS keine Meldung über Start und Ende. Die Liste der laufenden Apps enthält sie.
        // Wichtig nach dem Anmelden: Da startet der Nachbar oft erst nach ThreeDo.
        apps = NSWorkspace.shared.observe(\.runningApplications) { [weak self] _, _ in
            Task { @MainActor in self?.appsChanged() }
        }
    }

    private func appsChanged() {
        if enabled, neighborPID != pid { look() }
    }
    private var neighborPID: pid_t? {
        Self.lookupFailsForTesting ? nil : bundleID.flatMap { id in NSRunningApplication.runningApplications(withBundleIdentifier: id).first { !$0.isTerminated }?.processIdentifier }
    }

    /// Sieht nach, wo der Nachbar ist, und legt fest, wann das wieder geschieht.
    @objc private func look() {
        guard enabled, bundleID != nil else {
            timer?.invalidate()
            timer = nil
            pid = nil
            return measure()
        }
        let dark = CGDisplayIsAsleep(CGMainDisplayID()) != 0
        if !dark {
            // Endet irgendein Programm, findet macOS den Nachbarn für einen Augenblick nicht, obwohl er läuft.
            // Weg ist er erst, wenn auch seine Fenster weg sind. Sonst spränge die Insel jedes Mal hin und her.
            let current = neighborPID
            if current != nil || islands(of: pid).isEmpty { pid = current }
            measure()
        }
        let pause: TimeInterval = (dark || pid == nil ? 10 : 2) * Self.paceForTesting
        guard timer?.timeInterval != pause else { return }
        timer?.invalidate()
        let timer = Timer(timeInterval: pause, target: self, selector: #selector(look), userInfo: nil, repeats: true)
        timer.tolerance = pause / 2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func measure() {
        let found = islands(of: pid)
        guard found != frames else { return }
        frames = found
        onChange?()
    }

    private func islands(of pid: pid_t?) -> [CGRect] {
        guard let pid, let primary = NSScreen.screens.first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] else { return [] }
        return list.compactMap { info in
            // Nur die Insel selbst, nicht ihr Widget oder ihre Einstellungen.
            guard info[kCGWindowOwnerPID] as? pid_t == pid, info[kCGWindowLayer] as? Int == NSWindow.Level.screenSaver.rawValue,
                  let raw = info[kCGWindowBounds] as? NSDictionary, let r = CGRect(dictionaryRepresentation: raw) else { return nil }
            // Diese Schnittstelle zählt y von oben, die Fenster von unten.
            return CGRect(x: r.minX, y: primary.frame.maxY - r.maxY, width: r.width, height: r.height)
        }
    }
}
