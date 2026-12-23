/// Die Sprache der Oberfläche. Standard ist Englisch, umgestellt wird in den Einstellungen.
public enum Language: String, CaseIterable, Sendable {
    case english = "en", german = "de"

    /// Gewählt wird nur auf dem Haupt-Thread, beim Start und in den Einstellungen.
    nonisolated(unsafe) public static var chosen = Language.english
    /// Nur für Tests: gilt für einen Abschnitt, ohne andere Tests zu stören.
    @TaskLocal public static var scoped: Language?
    public static var current: Language { scoped ?? chosen }

    public var name: String { self == .english ? "English" : "Deutsch" }
}

/// Der Text in der gewählten Sprache. Beide Fassungen stehen an der Stelle, an der sie gebraucht werden.
public func L(_ english: String, _ german: String) -> String { Language.current == .english ? english : german }
