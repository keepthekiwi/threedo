import Foundation

public typealias PlanFile = JSONFile<DayPlan>
public typealias HistoryFile = JSONFile<History>
public typealias ProjectsFile = JSONFile<Projects>

/// Liest und schreibt den Plan oder den Verlauf als kleine JSON-Datei.
public struct JSONFile<Value: Codable & Sendable>: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    /// Der gespeicherte Stand oder `nil`, wenn es noch keinen gibt.
    /// Eine unlesbare Datei wird zur Seite gelegt, nicht überschrieben: Darin könnten noch Todos stehen.
    public func load() -> Value? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        if let data = try? Data(contentsOf: url), let value = try? JSONDecoder().decode(Value.self, from: data) { return value }
        let aside = url.deletingPathExtension().appendingPathExtension("defekt-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(4)).json")
        try? FileManager.default.moveItem(at: url, to: aside)
        return nil
    }

    /// Schreibt in einem Zug: Entweder steht der neue Stand vollständig da oder weiter der alte.
    public func save(_ value: Value) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(value).write(to: url, options: .atomic)
    }
}
