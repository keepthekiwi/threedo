import AppKit
import ThreeDoCore

/// "Zuletzt gelöscht": Ein Klick auf einen Eintrag stellt ihn an seinen alten Platz zurück.
@MainActor
final class TrashMenu: NSObject {
    weak var actions: TodoActions?

    /// Hängt das Untermenü an. Ohne Gelöschtes gibt es keins.
    func append(to menu: NSMenu, at index: Int) {
        guard let list = build() else { return }
        let item = NSMenuItem(title: L("Recently deleted", "Zuletzt gelöscht"), action: nil, keyEquivalent: "")
        item.submenu = list
        menu.insertItem(item, at: min(max(index, 0), menu.items.count))
    }

    func build() -> NSMenu? {
        guard let actions, case let deleted = actions.deleted, !deleted.isEmpty else { return nil }
        let menu = NSMenu(), today = DayPlan.dayKey(Date())
        menu.autoenablesItems = false
        for (deleted, obstacle) in deleted {
            let item = NSMenuItem(title: Self.title(deleted, obstacle, today: today), action: #selector(restoreClicked(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = deleted.id
            item.isEnabled = obstacle == nil
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let empty = NSMenuItem(title: L("Delete all for good", "Alles endgültig löschen"), action: nil, keyEquivalent: ""), confirm = NSMenu()
        let count = deleted.count
        let yes = NSMenuItem(title: L("Delete \(count) \(count == 1 ? "entry" : "entries")", "\(count) \(count == 1 ? "Eintrag" : "Einträge") löschen"), action: #selector(emptyClicked), keyEquivalent: "")
        yes.target = self
        confirm.addItem(yes)
        empty.submenu = confirm
        menu.addItem(empty)
        return menu
    }

    /// Zum Beispiel: Thema „Garten“ mit 8 Projekten · vor 2 Tagen
    static func title(_ deleted: Deleted, _ obstacle: Deleted.Obstacle?, today: String) -> String {
        func short(_ text: String) -> String { text.count > 40 ? text.prefix(39).trimmingCharacters(in: .whitespaces) + "…" : text }
        let what: String
        switch deleted.content {
        case .todo(let todo): what = L("To-do “\(short(todo.title))”", "Todo „\(short(todo.title))“")
        case .project(let project, _): what = L("Project “\(short(project.title))”", "Projekt „\(short(project.title))“")
        case .step(let step, _): what = L("Sub-to-do “\(short(step.title))”", "Untertodo „\(short(step.title))“")
        case .topic(let topic):
            let n = topic.projects.items.count, name = topic.title.isEmpty ? L("Untitled", "Ohne Titel") : short(topic.title)
            what = L("Topic “\(name)” with \(n) \(n == 1 ? "project" : "projects")", "Thema „\(name)“ mit \(n) \(n == 1 ? "Projekt" : "Projekten")")
        }
        let days = Days.count(from: deleted.day, to: today)
        let when = days < 1 ? L("today", "heute") : days == 1 ? L("yesterday", "gestern") : L("\(days) days ago", "vor \(days) Tagen")
        let why: String? = switch obstacle {
        case .todosFull: L("three are already open", "es sind schon drei offen")
        case .topicsFull: L("there are already three topics", "es gibt schon drei Themen")
        case .stepsFull: L("there are already three", "es gibt schon drei")
        case .ownerMissing: L("its to-do or project is gone", "das Todo oder Projekt dazu fehlt")
        case nil: nil
        }
        return what + " · " + when + (why.map { " (\($0))" } ?? "")
    }

    @objc private func restoreClicked(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { actions?.restore(deleted: id) }
    }

    @objc private func emptyClicked() { actions?.emptyTrash() }
}
