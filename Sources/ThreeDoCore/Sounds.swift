import Foundation

/// Fünf Klänge für das Abhaken. Sie werden bei Bedarf berechnet, Audiodateien gibt es nicht.
public enum SoundProfile: String, CaseIterable, Sendable {
    case glow, updraft, shimmer, wave, pulse
}

/// Wann im Finale die fünf Reihen des großen Dreiecks landen und wann es aufleuchtet, in Sekunden nach dem Klick.
public struct FinaleTiming: Sendable {
    public let rows: [Double]
    public let glow: Double
    public init(rows: [Double], glow: Double) { (self.rows, self.glow) = (rows, glow) }
    /// Ohne Animation, etwa bei reduzierter Bewegung.
    public static let short = FinaleTiming(rows: (0..<5).map { 0.35 + Double($0) * 0.15 }, glow: 1.12)
}

public enum SoundKind: Sendable {
    /// Ein Untertodo, ein Todo, das letzte der drei.
    case step, todo, finale(FinaleTiming)
    /// Alles nacheinander, zum Aussuchen in den Einstellungen.
    case preview(FinaleTiming)
}

struct Note {
    enum Voice {
        /// Weicher Ton mit wenigen Obertönen, trägt auch den Bass.
        case soft
        /// Glockig-warm wie ein E-Piano. `index` ist die Helligkeit am Anfang.
        case keys(ratio: Double, index: Double)
        /// Fläche aus verstimmten Sägezähnen hinter einem Filter, das sich öffnet.
        case pad(open: Double)
        /// Dieselben Sägezähne, kurz gezupft.
        case pluck(open: Double)
        /// Rauschen, das wie Wind ansteigt.
        case air
    }
    var start: Double
    let voice: Voice
    /// Halbtöne über dem Grundton.
    var pitch = 0.0
    var gain: Double
    var attack = 0.02
    /// So lange bleibt der Ton stehen, danach klingt er mit `fall` aus.
    var hold = 0.0
    var fall = 0.4
    /// Beginnt so viele Halbtöne tiefer und gleitet hinauf.
    var glide = 0.0
}

/// Die Noten. Alles greift ineinander: Jeder Ton klingt noch, wenn der nächste kommt. Im Finale spannt sich der Bogen
/// über die vierte und fünfte Stufe, und beim Aufleuchten löst er sich in den Grundakkord auf.
extension SoundProfile {
    func notes(_ kind: SoundKind) -> [Note] {
        switch kind {
        case .step: return step
        case .todo: return todo
        case .finale(let timing): return todo.map { note in var n = note; n.gain *= 0.8; return n } + finale(timing)
        case .preview(let timing):
            func later(_ notes: [Note], _ seconds: Double) -> [Note] { notes.map { note in var n = note; n.start += seconds; return n } }
            return step + later(todo, 1.1) + later(notes(.finale(timing)), 2.6)
        }
    }

    private var step: [Note] {
        switch self {
        case .updraft: [Note(start: 0, voice: .pad(open: 5), pitch: 12, gain: 0.13, attack: 0.05, hold: 0.06, fall: 0.22, glide: 5),
                        Note(start: 0.03, voice: .soft, pitch: 19, gain: 0.07, attack: 0.05, fall: 0.3)]
        case .glow: [Note(start: 0, voice: .keys(ratio: 1, index: 0.9), pitch: 16, gain: 0.15, attack: 0.012, fall: 0.4)]
        case .shimmer: [Note(start: 0, voice: .keys(ratio: 3, index: 0.35), pitch: 12, gain: 0.12, attack: 0.015, fall: 0.45),
                        Note(start: 0.06, voice: .soft, pitch: 24, gain: 0.04, attack: 0.06, fall: 0.4)]
        case .wave: [Note(start: 0, voice: .soft, pitch: 12, gain: 0.17, attack: 0.02, fall: 0.25, glide: 3)]
        case .pulse: [Note(start: 0, voice: .pluck(open: 9), pitch: 12, gain: 0.34, attack: 0.005, fall: 0.24)]
        }
    }

    private var todo: [Note] {
        switch self {
        case .updraft:
            [(0.0, 0.0), (0.03, 7), (0.07, 12), (0.12, 16)].map { Note(start: $0, voice: .pad(open: 7), pitch: $1, gain: 0.15, attack: 0.05, hold: 0.16, fall: 0.32, glide: 5) }
                + [Note(start: 0.16, voice: .soft, pitch: 24, gain: 0.08, attack: 0.08, fall: 0.5), Note(start: 0, voice: .air, gain: 0.03, attack: 0.2, fall: 0.16)]
        case .glow:
            [(0.0, 0.0, 0.16), (0.045, 7, 0.13), (0.1, 14, 0.13), (0.17, 16, 0.17)].map { Note(start: $0, voice: .keys(ratio: 1, index: 1.3), pitch: $1, gain: $2, attack: 0.01, fall: 0.6) }
        case .shimmer:
            [(0.0, 7.0), (0.07, 12), (0.15, 16), (0.24, 21)].map { Note(start: $0, voice: .keys(ratio: 3, index: 0.45), pitch: $1, gain: 0.12, attack: 0.012, fall: 0.6) }
                + [Note(start: 0.1, voice: .pad(open: 3), pitch: 0, gain: 0.08, attack: 0.15, hold: 0.2, fall: 0.4)]
        case .wave:
            [(0.0, 4.0), (0.11, 12)].map { Note(start: $0, voice: .soft, pitch: $1, gain: 0.2, attack: 0.02, fall: 0.35, glide: 4) }
                + [Note(start: 0, voice: .soft, pitch: -12, gain: 0.14, attack: 0.03, fall: 0.3)]
        case .pulse:
            [(0.0, 0.0), (0.08, 7), (0.16, 14)].map { Note(start: $0, voice: .pluck(open: 9), pitch: $1, gain: 0.28, attack: 0.005, fall: 0.26) }
                + [Note(start: 0, voice: .soft, pitch: -12, gain: 0.2, attack: 0.008, fall: 0.22)]
        }
    }

    private func finale(_ t: FinaleTiming) -> [Note] {
        guard t.rows.count == 5 else { return [] }
        let begin = t.rows[0] - 0.2, turn = t.rows[2], end = t.glow
        // Jede Fläche beginnt etwas vor ihrem Schlag und überlappt mit der nächsten.
        func pads(_ voice: (Double) -> Note.Voice, _ gain: Double) -> [Note] {
            let parts: [([Double], Double, Double, Double, Double)] = [([5, 9, 12, 16], begin, turn, 0.55, 5), ([7, 11, 14, 19], turn - 0.1, end, 0.75, 7), ([0, 7, 12, 14, 16, 19], end - 0.06, end + 0.9, 1, 12)]
            return parts.flatMap { chord, from, to, level, open in
                chord.map { Note(start: from, voice: voice(open), pitch: $0, gain: gain * level, attack: min(0.35, (to - from) * 0.4), hold: to - from - 0.1, fall: level == 1 ? 0.75 : 0.18) }
            }
        }
        func lead(_ voice: Note.Voice, _ gain: Double, fall: Double, glide: Double = 0, attack: Double = 0.015) -> [Note] {
            let rise = zip(t.rows, [9.0, 12, 14, 19, 23]).enumerated().map { Note(start: $1.0, voice: voice, pitch: $1.1, gain: gain * (0.7 + 0.07 * Double($0)), attack: attack, fall: fall, glide: glide) }
            let top = [12.0, 19, 24, 28].enumerated().map { Note(start: end + Double($0) * 0.045, voice: voice, pitch: $1, gain: gain, attack: attack, fall: fall * 1.8, glide: glide) }
            return rise + top
        }
        func bass(_ gain: Double) -> [Note] {
            [(begin, turn, -7.0), (turn, end, -5), (end, end + 0.8, -12)].map { Note(start: $0, voice: .soft, pitch: $2, gain: gain, attack: 0.05, hold: $1 - $0 - 0.1, fall: $2 == -12 ? 0.6 : 0.12) }
        }
        let wind = Note(start: 0.1, voice: .air, gain: 0.07, attack: end - 0.1, fall: 0.35)
        switch self {
        case .updraft: return pads({ .pad(open: $0) }, 0.075) + lead(.soft, 0.1, fall: 0.4, attack: 0.04) + bass(0.13) + [wind]
        case .glow: return pads({ .pad(open: $0 * 0.4) }, 0.05) + lead(.keys(ratio: 1, index: 1.4), 0.17, fall: 0.6) + bass(0.12)
        case .shimmer: return pads({ .pad(open: $0 * 0.5) }, 0.045) + lead(.keys(ratio: 3, index: 0.5), 0.13, fall: 0.7) + lead(.soft, 0.03, fall: 0.6, attack: 0.08).map { note in var n = note; n.pitch += 12; return n } + bass(0.1)
        case .wave: return pads({ _ in .soft }, 0.05) + lead(.soft, 0.17, fall: 0.35, glide: 3) + bass(0.15)
        case .pulse:
            // Zwischen den Reihen läuft ein Puls aus Akkordtönen weiter und trägt bis zum Aufleuchten.
            let beat = (t.rows[1] - t.rows[0]) / 2
            let run = (0..<Int((end - t.rows[0]) / beat + 0.3)).map { i -> Note in
                let time = t.rows[0] + Double(i) * beat, chord = time < turn - 0.01 ? [5.0, 12, 9, 16] : [7.0, 14, 11, 19]
                return Note(start: time, voice: .pluck(open: 4 + 8 * time / end), pitch: chord[i % 4], gain: 0.11 + 0.08 * time / end, attack: 0.005, fall: 0.18)
            }
            return pads({ .pad(open: $0 * 0.6) }, 0.07) + lead(.pluck(open: 10), 0.26, fall: 0.32) + run + bass(0.17) + [wind]
        }
    }

    /// Grundton in Hertz.
    private var root: Double {
        switch self {
        case .updraft: 261.63
        case .glow: 293.66
        case .shimmer: 349.23
        case .wave: 329.63
        case .pulse: 261.63
        }
    }

    /// Raum: Hall, dazu ein Echo, das zwischen links und rechts wandert.
    fileprivate var room: (hall: Float, echo: Float, delay: Double) {
        switch self {
        case .updraft: (0.32, 0, 0)
        case .glow: (0.24, 0.1, 0.27)
        case .shimmer: (0.42, 0.14, 0.31)
        case .wave: (0.22, 0.26, 0.22)
        case .pulse: (0.2, 0.24, 0.19)
        }
    }

    fileprivate func frequency(_ pitch: Double) -> Double { root * pow(2, pitch / 12) }
}

/// Werte eines Kanals in eigenem Speicher direkt vom System. Ein gewöhnliches Array käme nach dem Freigeben als Reserve
/// in der App zu liegen: gemessen rund 7 MB für die drei Töne.
public final class Samples: RandomAccessCollection, MutableCollection, @unchecked Sendable {
    private let base: UnsafeMutablePointer<Float>, bytes: Int
    public private(set) var count: Int
    public var startIndex: Int { 0 }
    public var endIndex: Int { count }

    /// Alles null.
    init(count: Int) {
        self.count = count
        bytes = Swift.max(count, 1) * MemoryLayout<Float>.stride
        base = Samples.pages(bytes).bindMemory(to: Float.self, capacity: Swift.max(count, 1))
    }

    deinit { munmap(base, bytes) }

    public subscript(i: Int) -> Float {
        get { precondition(i >= 0 && i < count); return base[i] }
        set { precondition(i >= 0 && i < count); base[i] = newValue }
    }

    func shorten(to count: Int) { self.count = Swift.min(self.count, count) }

    static func pages(_ bytes: Int) -> UnsafeMutableRawPointer {
        guard let p = mmap(nil, bytes, PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE, -1, 0), p != MAP_FAILED else { fatalError("Kein Speicher für den Ton") }
        return p
    }
}

/// Zwei Kanäle.
public struct Stereo: Sendable {
    public let left, right: Samples
    /// Nur für Prüfungen: gleich lang, aber lautlos.
    public var silent: Stereo { Stereo(count: left.count) }
    init(count: Int) { (left, right) = (Samples(count: count), Samples(count: count)) }
}

public enum Synth {
    public static let rate = 44_100.0

    /// Werte von -1 bis 1.
    public static func render(_ kind: SoundKind, _ profile: SoundProfile) -> Stereo {
        let notes = profile.notes(kind)
        let end = notes.map { $0.start + $0.attack + $0.hold + $0.fall * 5 }.max() ?? 0
        var out = Stereo(count: Int((end + 0.7) * rate))
        for note in notes { add(note, profile, to: &out) }
        let room = profile.room
        if room.echo > 0 { echo(&out, room.echo, room.delay) }
        hall(&out, room.hall)
        finish(&out)
        return out
    }

    private static func add(_ note: Note, _ profile: SoundProfile, to out: inout Stereo) {
        let first = Int(note.start * rate), frequency = profile.frequency(note.pitch)
        let rise = note.attack * rate, stay = rise + note.hold * rate
        let count = min(Int(stay + note.fall * 5 * rate), out.left.count - first)
        let fall = Float(exp(-1 / (note.fall * rate))), gain = Float(note.gain)
        var level: Float = 1
        /// Weich hinauf in einer halben Kosinuswelle, dann stehen, dann ausklingen.
        func envelope(_ i: Int) -> Float {
            let x = Double(i)
            if x < rise { return Float(0.5 - 0.5 * cos(.pi * x / rise)) }
            if x > stay { level *= fall }
            return level
        }
        // Der Ton gleitet in etwa 60 Millisekunden auf seine Höhe.
        var bend = pow(2, -note.glide / 12) - 1
        let settle = exp(-1 / (0.06 * rate))

        switch note.voice {
        case .soft:
            var a = 0.0, b = 0.0
            let turn = 2 * Double.pi * frequency / rate
            for i in 0..<count {
                let e = envelope(i) * gain
                // Links und rechts minimal verstimmt, das macht den Ton breit und lebendig.
                let l = sin(a), r = sin(b)
                out.left[first + i] += Float(l + 0.18 * l * abs(l)) * e
                out.right[first + i] += Float(r + 0.18 * r * abs(r)) * e
                a += turn * (1 + bend) * 0.9988
                b += turn * (1 + bend) * 1.0012
                bend *= settle
            }
        case .keys(let ratio, let index):
            var a = 0.0, b = 0.0, m = 0.0, bright = index
            let turn = 2 * Double.pi * frequency / rate, dim = exp(-1 / (note.fall * 0.45 * rate))
            for i in 0..<count {
                let e = envelope(i) * gain, mod = sin(m) * bright
                out.left[first + i] += Float(sin(a + mod)) * e
                out.right[first + i] += Float(sin(b + mod * 0.9)) * e
                a += turn * 0.999
                b += turn * 1.001
                m += turn * ratio
                bright *= dim
            }
        case .pad(let open), .pluck(let open):
            var isPluck = false
            if case .pluck = note.voice { isPluck = true }
            let tune = [0.993, 1.0035, 0.9975, 1.007], step = tune.map { frequency / rate * $0 }
            var phase = [0.13, 0.58, 0.37, 0.82], l1: Float = 0, l2: Float = 0, r1: Float = 0, r2: Float = 0, cut: Float = 0
            let close = exp(-1 / (note.fall * 0.5 * rate)), swell = max(stay, 1)
            var shine = 1.0
            for i in 0..<count {
                // Das Filter öffnet sich bei der Fläche langsam und schließt sich beim Ausklingen.
                if i % 32 == 0 {
                    let amount = isPluck ? shine : min(1, Double(i) / swell) * shine
                    let hertz = min(9_000, frequency * (1 + (open - 1) * amount))
                    cut = Float(1 - exp(-2 * .pi * hertz / rate))
                }
                if isPluck || Double(i) > stay { shine *= close }
                var v = (Float(0), Float(0), Float(0), Float(0))
                func saw(_ k: Int) -> Float {
                    let s = step[k] * (1 + bend)
                    var p = phase[k], y = 2 * p - 1
                    // Geglätteter Sprung, sonst klirrt es.
                    if p < s { let x = p / s; y -= x + x - x * x - 1 } else if p > 1 - s { let x = (p - 1) / s; y -= x * x + x + x + 1 }
                    p += s
                    phase[k] = p >= 1 ? p - 1 : p
                    return Float(y)
                }
                v = (saw(0), saw(1), saw(2), saw(3))
                let e = envelope(i) * gain
                l1 += cut * (0.55 * v.0 + 0.35 * v.1 + 0.1 * v.3 - l1); l2 += cut * (l1 - l2)
                r1 += cut * (0.55 * v.3 + 0.35 * v.2 + 0.1 * v.0 - r1); r2 += cut * (r1 - r2)
                out.left[first + i] += l2 * e
                out.right[first + i] += r2 * e
                bend *= settle
            }
        case .air:
            var seed: UInt32 = 7, l1: Float = 0, l2: Float = 0, r1: Float = 0, r2: Float = 0
            func noise() -> Float { seed = seed &* 1_664_525 &+ 1_013_904_223; return Float(seed >> 8) / 8_388_608 - 1 }
            for i in 0..<count {
                let x = min(1, Double(i) / max(rise, 1)), high = Float(0.03 + 0.3 * x * x), low = high * 0.3, e = envelope(i) * gain
                let a = noise(), b = noise()
                l1 += high * (a - l1); l2 += low * (l1 - l2)
                r1 += high * (b - r1); r2 += low * (r1 - r2)
                out.left[first + i] += (l1 - l2) * e
                out.right[first + i] += (r1 - r2) * e
            }
        }
    }

    private static func echo(_ out: inout Stereo, _ amount: Float, _ seconds: Double) {
        let d = Int(seconds * rate)
        guard out.left.count > d else { return }
        var l = [Float](repeating: 0, count: d), r = l, softL: Float = 0, softR: Float = 0, at = 0
        for i in out.left.indices {
            let (a, b) = (l[at], r[at])
            // Jede Wiederholung wechselt die Seite und wird dumpfer.
            softL += 0.35 * (b - softL)
            softR += 0.35 * (a - softR)
            l[at] = out.left[i] + softL * 0.42
            r[at] = softR * 0.42 + out.right[i] * 0.3
            out.left[i] += a * amount
            out.right[i] += b * amount * 1.3
            at = at + 1 == d ? 0 : at + 1
        }
    }

    /// Hall nach dem bekannten Freeverb: acht Kammfilter nebeneinander, dann vier Allpässe hintereinander, je Kanal.
    private static func hall(_ out: inout Stereo, _ amount: Float) {
        func wet(_ input: Samples, _ spread: Int) -> Samples {
            let sum = Samples(count: input.count)
            for size in [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617] {
                var line = [Float](repeating: 0, count: size + spread), soft: Float = 0, at = 0
                for i in input.indices {
                    let y = line[at]
                    soft = y * 0.65 + soft * 0.35
                    line[at] = input[i] * 0.03 + soft * 0.87
                    sum[i] += y
                    at = at + 1 == line.count ? 0 : at + 1
                }
            }
            for size in [556, 441, 341, 225] {
                var line = [Float](repeating: 0, count: size + spread), at = 0
                for i in sum.indices {
                    let y = line[at], x = sum[i]
                    line[at] = x + y * 0.5
                    sum[i] = y - x
                    at = at + 1 == line.count ? 0 : at + 1
                }
            }
            return sum
        }
        let left = wet(out.left, 0), right = wet(out.right, 23), scale = amount * 4
        for i in left.indices {
            out.left[i] = out.left[i] * (1 - amount * 0.4) + (left[i] * 0.8 + right[i] * 0.2) * scale
            out.right[i] = out.right[i] * (1 - amount * 0.4) + (right[i] * 0.8 + left[i] * 0.2) * scale
        }
    }

    /// Am Ende sanft auf null, damit nichts knackt. Übersteuern kann es auch nicht.
    private static func finish(_ out: inout Stereo) {
        // Was man nicht mehr hört, fällt weg.
        let heard = out.left.indices.last { abs(out.left[$0]) > 0.002 || abs(out.right[$0]) > 0.002 } ?? 0
        let count = min(out.left.count, heard + 1), fade = min(count, Int(0.3 * rate))
        out.left.shorten(to: count)
        out.right.shorten(to: count)
        for i in 0..<fade {
            let g = Float(i) / Float(fade)
            out.left[count - 1 - i] *= g
            out.right[count - 1 - i] *= g
        }
        let peak = max(out.left.reduce(0) { max($0, abs($1)) }, out.right.reduce(0) { max($0, abs($1)) })
        guard peak > 0.85 else { return }
        for i in 0..<count {
            out.left[i] *= 0.85 / peak
            out.right[i] *= 0.85 / peak
        }
    }

    /// Als WAV-Datei mit 16 Bit.
    public static func wav(_ sound: Stereo) -> Data {
        let size = 44 + sound.left.count * 4, base = Samples.pages(size)
        var at = 0
        func text(_ s: String) { for c in s.utf8 { put(c) } }
        func put<T: FixedWidthInteger>(_ v: T) {
            base.storeBytes(of: v.littleEndian, toByteOffset: at, as: T.self)
            at += MemoryLayout<T>.size
        }
        let bytes = UInt32(sound.left.count * 4)
        text("RIFF")
        put(36 + bytes)
        text("WAVEfmt ")
        put(UInt32(16)); put(UInt16(1)); put(UInt16(2))
        put(UInt32(rate)); put(UInt32(rate) * 4); put(UInt16(4)); put(UInt16(16))
        text("data")
        put(bytes)
        for i in sound.left.indices {
            put(Int16(max(-1, min(1, sound.left[i])) * 32_767))
            put(Int16(max(-1, min(1, sound.right[i])) * 32_767))
        }
        return Data(bytesNoCopy: base, count: size, deallocator: .unmap)
    }
}
