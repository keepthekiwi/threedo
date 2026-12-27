import Foundation
import Testing
@testable import ThreeDoCore

struct SoundTests {
    @Test(arguments: SoundProfile.allCases) func klingtSauber(_ profile: SoundProfile) {
        func peak(_ kind: SoundKind) -> Float {
            let s = Synth.render(kind, profile), all = Array(s.left) + Array(s.right)
            #expect(s.left.count == s.right.count && all.allSatisfy(\.isFinite))
            #expect(s.left[0] == 0 && abs(s.left.last ?? 1) < 0.001 && abs(s.right.last ?? 1) < 0.001)
            return all.map(abs).max() ?? 0
        }
        let step = peak(.step), todo = peak(.todo), finale = peak(.finale(.short))
        // Das Untertodo ist leiser als das Todo, das Finale am kräftigsten. Nichts übersteuert.
        #expect(0.1 < step && step < todo && todo < finale && finale <= 0.851)
    }

    @Test func wavHatDieRichtigeLaenge() {
        let sound = Stereo(count: 2)
        (sound.left[1], sound.right[1]) = (1, -1)
        let data = Synth.wav(sound)
        #expect(data.count == 52 && data.prefix(4) == Data("RIFF".utf8) && Array(data.suffix(4)) == [0xFF, 0x7F, 0x01, 0x80])
    }

    @Test func finaleNurBeimLetztenDerDrei() {
        var p = DayPlan(day: "2026-12-27", todos: ["a", "b"].map { Todo(id: $0, title: $0) })
        for id in ["a", "b"] { p.toggle(id: id) }
        #expect(!p.completesThree("b"))
        p.add("c")
        let c = p.todos[2].id
        #expect(!p.completesThree(c))
        p.toggle(id: c)
        #expect(p.completesThree(c))
        p.add("Zusatz")
        p.toggle(id: p.todos[3].id)
        #expect(!p.completesThree(p.todos[3].id))
    }
}
