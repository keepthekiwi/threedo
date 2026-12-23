import AppKit

/// Findet die Insel einer anderen App (`Prefs.neighbor`), damit ThreeDo rechts daneben sitzt.
///
/// Gelesen werden nur Größe und Ort, dafür braucht es keine Freigabe. macOS meldet Änderungen an fremden Fenstern
/// nicht von selbst, deshalb schaut ThreeDo alle zwei Sekunden nach. Das geschieht nur, solange diese App läuft
/// und der Bildschirm an ist.
@MainActor
final class Neighbor: NSObject {
    private let bundleID = Prefs.shared.neighbor
    /// Der Name des Nachbarn für die Einstellungen. `nil`, wenn keiner angegeben oder installiert ist.
    static var name: String? {
        Prefs.shared.neighbor.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }?.deletingPathExtension().lastPathComponent
    }
    private(set) var frames: [CGRect] = []
    var onChange: (() -> Void)?
    var enabled = false {
        didSet { if enabled != oldValue { restart() } }
    }
    private var pid: pid_t?
    private var asleep = false
    private var timer: Timer?

    override init() {
        super.init()
        guard bundleID != nil else { return }
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(appsChanged(_:)), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        center.addObserver(self, selector: #selector(appsChanged(_:)), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        center.addObserver(self, selector: #selector(screensSlept), name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(screensWoke), name: NSWorkspace.screensDidWakeNotification, object: nil)
    }

    @objc private func appsChanged(_ note: Notification) {
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        if let bundleID, app?.bundleIdentifier == bundleID { restart() }
    }
    @objc private func screensSlept() { asleep = true; restart() }
    @objc private func screensWoke() { asleep = false; restart() }

    private func restart() {
        timer?.invalidate()
        timer = nil
        if asleep { return }
        pid = enabled ? bundleID.flatMap { id in NSRunningApplication.runningApplications(withBundleIdentifier: id).first { !$0.isTerminated }?.processIdentifier } : nil
        measure()
        guard pid != nil else { return }
        let timer = Timer(timeInterval: 2, target: self, selector: #selector(measure), userInfo: nil, repeats: true)
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    @objc func measure() {
        var found: [CGRect] = []
        if let pid, let primary = NSScreen.screens.first,
           let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] {
            for info in list where info[kCGWindowOwnerPID] as? pid_t == pid {
                // Nur die Insel selbst, nicht ihr Widget oder ihre Einstellungen.
                guard info[kCGWindowLayer] as? Int == NSWindow.Level.screenSaver.rawValue,
                      let raw = info[kCGWindowBounds] as? NSDictionary, let r = CGRect(dictionaryRepresentation: raw) else { continue }
                // Diese Schnittstelle zählt y von oben, die Fenster von unten.
                found.append(CGRect(x: r.minX, y: primary.frame.maxY - r.maxY, width: r.width, height: r.height))
            }
        }
        guard found != frames else { return }
        frames = found
        onChange?()
    }
}
