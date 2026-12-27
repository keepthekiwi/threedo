import AppKit
import AudioToolbox
import ThreeDoCore

/// Spielt die Töne beim Abhaken über den Dienst von macOS für Systemtöne. Der läuft außerhalb der App: Hier bleibt kein
/// Audiosystem im Speicher. Ein Ton entsteht erst, wenn er gebraucht wird, und ist danach wieder weg.
@MainActor
final class SoundPlayer {
    static let shared = SoundPlayer()

    /// Nur für Prüfungen: alles wie sonst, aber lautlos.
    var muted = false
    private(set) var playedForTesting: [String] = []
    var isIdleForTesting: Bool { !isBusy }

    /// Zählt mit jedem Ton und jedem Stopp hoch. Was zu einer älteren Nummer gehört, gilt nicht mehr.
    private var turn = 0
    private var isBusy = false
    private var isPreview = false
    private var playing: SystemSoundID?
    private var timer: Timer?
    /// Einer nach dem anderen, denn alle Töne nutzen dieselbe Datei.
    private static let studio = DispatchQueue(label: "ton", qos: .userInitiated)
    private nonisolated static let file = FileManager.default.temporaryDirectory.appendingPathComponent("ton.wav")

    /// Ton zum Haken. `animated`: Er wartet auf den Moment, in dem die Bewegung aufschlägt.
    func tick(_ kind: SoundKind, animated: Bool) {
        guard Prefs.shared.soundOn else { return }
        let moves = animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        var kind = kind, delay = moves ? Celebration.hit : 0
        switch kind {
        case .step: delay = moves ? Celebration.snaps : 0
        case .finale: kind = .finale(moves ? Celebration.finale : .short)
        case .todo, .preview: break
        }
        play(kind, after: delay)
    }

    /// Ein neuer Ton löst den vorigen ab, so wie die neue Bewegung die alte. Berechnet wird er im Hintergrund, während die
    /// Bewegung schon läuft.
    func play(_ kind: SoundKind, after delay: Double = 0) {
        stop()
        playedForTesting.append("\(kind)".prefix { $0 != "(" }.description)
        isBusy = true
        if case .preview = kind { isPreview = true }
        let due = Date(timeIntervalSinceNow: delay), turn = turn, profile = Prefs.shared.soundProfile, muted = muted
        Self.studio.async {
            autoreleasepool {
                var sound = Synth.render(kind, profile)
                if muted { sound = sound.silent }
                try? Synth.wav(sound).write(to: Self.file)
            }
            // Freigegebene große Puffer hielte macOS sonst als Reserve im Speicher der App.
            malloc_zone_pressure_relief(nil, 0)
            DispatchQueue.main.async { MainActor.assumeIsolated { self.schedule(at: due, turn) } }
        }
    }

    func stop() {
        turn += 1
        (isBusy, isPreview) = (false, false)
        timer?.invalidate()
        timer = nil
        guard let playing else { return }
        self.playing = nil
        AudioServicesDisposeSystemSoundID(playing)
        try? FileManager.default.removeItem(at: Self.file)
    }

    func stopPreview() { if isPreview { stop() } }

    private func schedule(at due: Date, _ turn: Int) {
        guard turn == self.turn else {
            // Inzwischen gestoppt. Kommt schon ein neuer Ton, gehört die Datei ihm.
            if !isBusy { try? FileManager.default.removeItem(at: Self.file) }
            return
        }
        guard let id = load() else { return stop() }
        playing = id
        let timer = Timer(fire: due, interval: 0, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.start(id, turn) } }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func start(_ id: SystemSoundID, _ turn: Int) {
        timer = nil
        // Das Ende meldet macOS auf einem Hintergrund-Thread.
        AudioServicesPlaySystemSoundWithCompletion(id) { @Sendable in
            DispatchQueue.main.async { MainActor.assumeIsolated { if Self.shared.turn == turn { Self.shared.stop() } } }
        }
    }

    /// Der Dienst nimmt nur Dateien. Sie liegt im eigenen Ordner der Sandbox und wird nach dem Abspielen gelöscht.
    /// Der Name ist immer derselbe: Nach einem Absturz bleibt höchstens eine liegen, und der nächste Ton ersetzt sie.
    private func load() -> SystemSoundID? {
        var id: SystemSoundID = 0
        guard AudioServicesCreateSystemSoundID(Self.file as CFURL, &id) == kAudioServicesNoError else {
            try? FileManager.default.removeItem(at: Self.file)
            return nil
        }
        // Der eigene Schalter zählt, nicht der für Toneffekte der Bedienoberfläche in den Systemeinstellungen.
        var isUI: UInt32 = 0
        AudioServicesSetProperty(kAudioServicesPropertyIsUISound, UInt32(MemoryLayout<SystemSoundID>.size), &id, UInt32(MemoryLayout<UInt32>.size), &isUI)
        return id
    }
}
