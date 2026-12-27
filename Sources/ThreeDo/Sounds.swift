import AppKit
import AudioToolbox
import ThreeDoCore

/// Spielt die Töne beim Abhaken über den Dienst von macOS für Systemtöne. Der läuft außerhalb der App: Hier bleibt kein
/// Audiosystem im Speicher. Damit ein Ton sofort mit dem Klick kommt, liegen die drei des gewählten Klangs fertig bereit,
/// denn Berechnen und Laden dauern zusammen spürbar lange.
@MainActor
final class SoundPlayer {
    static let shared = SoundPlayer()

    /// Nur für Prüfungen: alles wie sonst, aber lautlos.
    var muted = false
    private(set) var playedForTesting: [String] = []
    var isIdleForTesting: Bool { !isBusy }
    var isReadyForTesting: Bool { stock.count == Self.names.count }
    /// So viele Töne begannen direkt im Klick, ohne auf Berechnen oder Laden zu warten.
    private(set) var instantForTesting = 0

    private nonisolated static let names = ["step", "todo", "finale"]
    private struct Recipe: Equatable, Sendable { let profile: SoundProfile, moves: Bool, muted: Bool }
    /// Was bereitliegt, und eine Nummer dazu. Ergebnisse mit einer älteren Nummer gelten nicht mehr.
    private var recipe: Recipe?
    private var batch = 0
    private var stock: [String: SystemSoundID] = [:]

    /// Zählt mit jedem Ton und jedem Stopp hoch. Was zu einer älteren Nummer gehört, gilt nicht mehr.
    private var turn = 0
    private var isBusy = false
    private var isPreview = false
    private var playing: SystemSoundID?
    /// Dieser Ton soll klingen, sobald er fertig ist.
    private var awaited: String?
    /// Einer nach dem anderen, damit Dateien nie gleichzeitig geschrieben und gelesen werden.
    private static let studio = DispatchQueue(label: "ton", qos: .userInitiated)
    /// Was noch ansteht. Beim Wechsel des Klangs fällt es weg, statt den nächsten Ton aufzuhalten.
    private var jobs: [DispatchWorkItem] = []
    private var single: DispatchWorkItem?

    /// Immer dieselben Namen: Nach einem Absturz bleibt nichts liegen, was sich ansammelt.
    private nonisolated static func file(_ name: String) -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("ton-\(name).wav") }

    // MARK: Bereitlegen

    /// Legt die Töne bereit, falls sich etwas geändert hat, und räumt sie weg, wenn der Ton aus ist.
    func prepare() {
        guard Prefs.shared.soundOn else { return clear() }
        let now = Recipe(profile: Prefs.shared.soundProfile, moves: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, muted: muted)
        // macOS räumt den Ordner für kurzlebige Dateien ab und zu auf.
        guard now != recipe || !stock.keys.allSatisfy({ FileManager.default.fileExists(atPath: Self.file($0).path) }) else { return }
        clear()
        recipe = now
        let kinds: [SoundKind] = [.step, .todo, .finale(now.moves ? Celebration.finale : .short)]
        for (name, kind) in zip(Self.names, kinds) { make(name, kind) }
    }

    /// `kind` fehlt: Die Datei gibt es schon, sie wird nur neu geladen.
    private func make(_ name: String, _ kind: SoundKind? = nil) {
        guard let recipe else { return }
        let batch = batch
        let job = DispatchWorkItem { @Sendable in
            if let kind { Self.write(kind, recipe.profile, muted: recipe.muted, to: Self.file(name)) }
            let id = Self.load(Self.file(name))
            DispatchQueue.main.async { MainActor.assumeIsolated { self.received(name, id, batch) } }
        }
        jobs = jobs.suffix(Self.names.count) + [job]
        Self.studio.async(execute: job)
    }

    private func received(_ name: String, _ id: SystemSoundID?, _ batch: Int) {
        guard batch == self.batch else {
            if let id { AudioServicesDisposeSystemSoundID(id) }
            return
        }
        guard let id else {
            // Beim nächsten Mal von vorn.
            recipe = nil
            if awaited == name { stop() }
            return
        }
        if awaited == name {
            awaited = nil
            start(id)
            make(name)
        } else {
            if let old = stock.updateValue(id, forKey: name) { AudioServicesDisposeSystemSoundID(old) }
        }
    }

    private func clear() {
        batch += 1
        recipe = nil
        for job in jobs { job.cancel() }
        jobs = []
        for id in stock.values { AudioServicesDisposeSystemSoundID(id) }
        stock = [:]
        Self.studio.async { for name in Self.names { try? FileManager.default.removeItem(at: Self.file(name)) } }
    }

    /// Beim Beenden: nichts bleibt liegen.
    func close() {
        stop()
        clear()
        Self.studio.sync {}
    }

    // MARK: Spielen

    /// Ton zum Haken, sofort mit dem Klick. Das Finale trifft danach die Schläge der Bewegung. Ein neuer Ton löst den
    /// vorigen ab, so wie die neue Bewegung die alte.
    func tick(_ kind: SoundKind, animated: Bool = true) {
        guard Prefs.shared.soundOn else { return }
        prepare()
        let name: String
        switch kind {
        case .step: name = "step"
        case .todo: name = "todo"
        case .finale:
            // Ohne Bewegung ist das Finale kürzer als das, das bereitliegt.
            if !animated, recipe?.moves == true { return play(.finale(.short)) }
            name = "finale"
        case .preview: return play(kind)
        }
        begin(name)
        guard let id = stock.removeValue(forKey: name) else { return awaited = name }
        instantForTesting += 1
        start(id)
        make(name)
    }

    /// Ein Ton, der nicht bereitliegt. Er wird erst berechnet und danach weggeräumt.
    func play(_ kind: SoundKind) {
        let name = "\(kind)".prefix { $0 != "(" }.description
        begin(name)
        if case .preview = kind { isPreview = true }
        let turn = turn, profile = Prefs.shared.soundProfile, muted = muted
        let job = DispatchWorkItem { @Sendable in
            let file = Self.file("einmal")
            Self.write(kind, profile, muted: muted, to: file)
            let id = Self.load(file)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard turn == self.turn, let id else {
                        if let id { AudioServicesDisposeSystemSoundID(id) }
                        if turn == self.turn { self.stop() }
                        return Self.tidy()
                    }
                    self.start(id)
                }
            }
        }
        single = job
        Self.studio.async(execute: job)
    }

    private func begin(_ name: String) {
        stop()
        playedForTesting.append(name)
        isBusy = true
    }

    private func start(_ id: SystemSoundID) {
        playing = id
        let turn = turn
        // Das Ende meldet macOS auf einem Hintergrund-Thread.
        AudioServicesPlaySystemSoundWithCompletion(id) { @Sendable in
            DispatchQueue.main.async { MainActor.assumeIsolated { if Self.shared.turn == turn { Self.shared.stop() } } }
        }
    }

    func stop() {
        turn += 1
        (isBusy, isPreview, awaited) = (false, false, nil)
        single?.cancel()
        single = nil
        guard let playing else { return }
        self.playing = nil
        AudioServicesDisposeSystemSoundID(playing)
        Self.tidy()
    }

    func stopPreview() { if isPreview { stop() } }

    private static func tidy() { studio.async { try? FileManager.default.removeItem(at: file("einmal")) } }

    // MARK: Dateien

    private nonisolated static func write(_ kind: SoundKind, _ profile: SoundProfile, muted: Bool, to file: URL) {
        autoreleasepool {
            var sound = Synth.render(kind, profile)
            if muted { sound = sound.silent }
            try? Synth.wav(sound).write(to: file)
        }
    }

    /// Der Dienst nimmt nur Dateien und braucht sie, bis der Ton begonnen hat. Sie liegen im eigenen Ordner der Sandbox.
    private nonisolated static func load(_ file: URL) -> SystemSoundID? {
        var id: SystemSoundID = 0
        guard AudioServicesCreateSystemSoundID(file as CFURL, &id) == kAudioServicesNoError else { return nil }
        // Der eigene Schalter zählt, nicht der für Toneffekte der Bedienoberfläche in den Systemeinstellungen.
        var isUI: UInt32 = 0
        AudioServicesSetProperty(kAudioServicesPropertyIsUISound, UInt32(MemoryLayout<SystemSoundID>.size), &id, UInt32(MemoryLayout<UInt32>.size), &isUI)
        return id
    }
}
