import Foundation
import ThreeDoCore

/// Einstellungen. Die Grenze von drei Todos gehört absichtlich nicht dazu.
@MainActor
final class Prefs {
    static let shared = Prefs()
    private let d = UserDefaults.standard

    /// Englisch, solange nichts gewählt ist.
    var language: Language {
        get { d.string(forKey: "language").flatMap(Language.init) ?? .english }
        set { d.set(newValue.rawValue, forKey: "language") }
    }
    var showIsland: Bool {
        get { d.object(forKey: "showIsland") as? Bool ?? true }
        set { d.set(newValue, forKey: "showIsland") }
    }
    var showWidget: Bool {
        get { d.object(forKey: "showWidget") as? Bool ?? true }
        set { d.set(newValue, forKey: "showWidget") }
    }
    /// Das kleine Widget mit den Dreiecken.
    var showTriangles: Bool {
        get { d.object(forKey: "showTriangles") as? Bool ?? true }
        set { d.set(newValue, forKey: "showTriangles") }
    }
    var trianglesPeriod: Period {
        get { (d.object(forKey: "trianglesPeriod") as? Int).flatMap(Period.init) ?? .week }
        set { d.set(newValue.rawValue, forKey: "trianglesPeriod") }
    }
    var trianglesTopLeft: NSPoint? {
        get { point("triangles") }
        set { setPoint("triangles", newValue) }
    }
    var widgetWide: Bool {
        get { d.object(forKey: "widgetWide") as? Bool ?? true }
        set { d.set(newValue, forKey: "widgetWide") }
    }
    /// Kennung einer anderen App mit einer Insel am oberen Rand, zum Beispiel "com.example.app". Ohne Angabe gibt es keinen Nachbarn.
    var neighbor: String? { d.string(forKey: "neighbor") }
    /// Rechts neben der Insel des Nachbarn bleiben und mitrücken, wenn sie breiter oder schmaler wird.
    var followNeighbor: Bool {
        get { d.object(forKey: "followNeighbor") as? Bool ?? true }
        set { d.set(newValue, forKey: "followNeighbor") }
    }
    /// "Fokus?" fragen, wenn lange nichts abgehakt wurde.
    var focusOn: Bool {
        get { d.object(forKey: "focusOn") as? Bool ?? true }
        set { d.set(newValue, forKey: "focusOn") }
    }
    /// Minuten bis zur Prüfung.
    var focusFirst: ClosedRange<Int> {
        get { range("focusFirst", 45...90) }
        set { d.set([newValue.lowerBound, newValue.upperBound], forKey: "focusFirst") }
    }
    /// Minuten bis zur Prüfung, nachdem "Fokus?" angeklickt wurde.
    var focusAgain: ClosedRange<Int> {
        get { range("focusAgain", 40...60) }
        set { d.set([newValue.lowerBound, newValue.upperBound], forKey: "focusAgain") }
    }
    /// Projekte lassen sich mit Rechtsklick markieren und stehen dann auf freien Todo-Plätzen.
    var markProjects: Bool {
        get { d.object(forKey: "markProjects") as? Bool ?? true }
        set { d.set(newValue, forKey: "markProjects") }
    }
    /// Untertodos zu den drei Todos des Tages. Ausgeschaltet bleiben vorhandene gespeichert.
    var showSteps: Bool {
        get { d.object(forKey: "showSteps") as? Bool ?? true }
        set { d.set(newValue, forKey: "showSteps") }
    }
    /// Themen-Widgets und der (+)-Knopf neben dem Zahnrad. Ausgeschaltet bleiben vorhandene Themen gespeichert.
    var showTopics: Bool {
        get { d.object(forKey: "showTopics") as? Bool ?? true }
        set { d.set(newValue, forKey: "showTopics") }
    }
    /// Kennungen der Themen, deren Widgets einzeln ausgeblendet sind.
    var hiddenTopics: Set<String> {
        get { Set(d.stringArray(forKey: "hiddenTopics") ?? []) }
        set { d.set(newValue.sorted(), forKey: "hiddenTopics") }
    }
    /// Töne beim Abhaken.
    var soundOn: Bool {
        get { d.object(forKey: "soundOn") as? Bool ?? true }
        set { d.set(newValue, forKey: "soundOn") }
    }
    var soundProfile: SoundProfile {
        get { d.string(forKey: "soundProfile").flatMap(SoundProfile.init) ?? .glow }
        set { d.set(newValue.rawValue, forKey: "soundProfile") }
    }
    /// Wo das Widget eines Themas steht.
    func topicTopLeft(_ id: String) -> NSPoint? { point("topic-\(id)-") }
    func setTopicTopLeft(_ id: String, _ p: NSPoint?) { setPoint("topic-\(id)-", p) }
    /// Fragen über der leeren Liste. Eine leere Auswahl zeigt keine.
    var questions: [String] {
        get { d.stringArray(forKey: "questions") ?? Questions.standard() }
        set { d.set(newValue, forKey: "questions") }
    }
    private func range(_ key: String, _ standard: ClosedRange<Int>) -> ClosedRange<Int> {
        guard let v = d.array(forKey: key) as? [Int], v.count == 2 else { return standard }
        return FocusWatch.range(v[0], v[1])
    }
    var widgetTopLeft: NSPoint? {
        get { point("widget") }
        set { setPoint("widget", newValue) }
    }
    private func point(_ key: String) -> NSPoint? {
        guard let x = d.object(forKey: key + "X") as? Double, let y = d.object(forKey: key + "Y") as? Double,
              x.isFinite, y.isFinite else { return nil }
        return NSPoint(x: x, y: y)
    }
    private func setPoint(_ key: String, _ p: NSPoint?) {
        d.set(p.map { Double($0.x) }, forKey: key + "X")
        d.set(p.map { Double($0.y) }, forKey: key + "Y")
    }
}
