/// Fragen über der leeren Liste, die beim Planen des Tages helfen.
public enum Questions {
    private static let english = [
        "Which 3 things will move me forward today?",
        "Which 3 things are urgent?",
        "Which 3 things have been waiting for ages?",
        "Which 3 things would change how I feel right now?",
        "Which 3 things would my role model do today?",
        "Which 3 things fit the 80/20 rule?",
        "Which 3 things will move my open projects forward?",
    ]
    private static let german = [
        "Welche 3 Dinge bringen mich heute voran?",
        "Welche 3 Dinge sind dringend?",
        "Welche 3 Dinge liegen schon lange da?",
        "Welche 3 Dinge verschieben meinen jetzigen Zustand?",
        "Welche 3 Dinge würde mein Vorbild heute machen?",
        "Welche 3 Dinge passen zu 80/20?",
        "Welche 3 Dinge gehen in offene Projekte ein?",
    ]
    public static func standard(_ language: Language = .current) -> [String] { language == .english ? english : german }

    /// Übersetzt die mitgelieferten Fragen einer Auswahl. Eigene Fragen bleiben, wie sie sind.
    public static func translated(_ all: [String], to language: Language) -> [String] {
        let target = standard(language), source = standard(language == .english ? .german : .english)
        return all.map { q in source.firstIndex(of: q).map { target[$0] } ?? q }
    }

    /// Zufällig eine andere als zuletzt. `nil`, wenn es keine gibt.
    public static func next(after last: String?, in all: [String]) -> String? {
        all.filter { $0 != last }.randomElement() ?? all.first
    }

    /// Hängt eine Frage an. Leeres und Doppeltes ändert nichts.
    public static func adding(_ raw: String, to all: [String]) -> [String] {
        guard let text = DayPlan.clean(raw), !all.contains(text) else { return all }
        return all + [text]
    }
}
