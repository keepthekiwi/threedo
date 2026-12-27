import AppKit
import ThreeDoCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, TodoActions {
    let island = IslandController()
    let widget = WidgetController()
    let settings = SettingsController()
    let past = HistoryController()
    let triangles = TrianglesController()
    let topicTiles = TopicsController()
    private(set) var focus = FocusWatch()
    private var focusTimer: Timer?
    private var file: PlanFile?
    private var historyFile: HistoryFile?
    private var projectsFile: ProjectsFile?
    private(set) var projects = Projects()
    private var topicsFile: TopicsFile?
    private(set) var topics = Topics()
    /// Seit dem Aufklappen der "Vortage" Nachgetragenes. Es bleibt so lange stehen.
    private var justDone: Set<String> = []
    /// Nur in der Testfassung, die nichts speichert.
    private var historyForTesting = History()
    private var terminated: DispatchSourceSignal?
    private(set) var plan = DayPlan(day: DayPlan.dayKey(Date()))

    /// Die Testfassung hat eine eigene Kennung und damit eigene Daten.
    static let isTestBuild = Bundle.main.bundleIdentifier?.hasSuffix(".test") ?? true

    /// Im eigenen Ordner der Sandbox, je Fassung ein anderer.
    static var folder: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("ThreeDo")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Nie zweimal laufen.
        if let id = Bundle.main.bundleIdentifier, NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 {
            NSApp.terminate(nil)
            return
        }
        if !Self.isTestBuild, let folder = Self.folder {
            let file = PlanFile(url: folder.appendingPathComponent("todos.json"))
            self.file = file
            historyFile = HistoryFile(url: folder.appendingPathComponent("verlauf.json"))
            if let saved = file.load() { plan = saved }
            projectsFile = ProjectsFile(url: folder.appendingPathComponent("projekte.json"))
            projects = projectsFile?.load() ?? Projects()
            if projects.fillDates(DayPlan.dayKey(Date())) { try? projectsFile?.save(projects) }
            topicsFile = TopicsFile(url: folder.appendingPathComponent("themen.json"))
            topics = topicsFile?.load()?.withoutEmpty ?? Topics()
        }
        Language.chosen = Prefs.shared.language
        island.actions = self
        widget.actions = self
        let source = { [weak self] () -> (History, DayPlan) in
            guard let self else { return (History(), DayPlan(day: "")) }
            return (self.history, self.plan)
        }
        past.source = source
        triangles.source = source
        triangles.actions = self
        topicTiles.actions = self
        topicTiles.otherFrames = { [weak self] in [self?.widget.settingsAnchor, self?.triangles.frame].compactMap { $0 } }
        past.onToggle = { [weak self] in self?.toggle(day: $0, id: $1) }
        settings.onQuit = { [weak self] in self?.quit() }
        settings.onChange = { [weak self] in self?.applyPrefs() }
        settings.onLanguage = { [weak self] in self?.languageChanged() }
        settings.onQuestions = { [weak self] in self?.nextQuestion() }
        settings.onFocusChange = { [weak self] in self?.restartFocus() }
        rollDay()
        nextQuestion()
        publishProjects()
        publishPast()
        publish()
        applyPrefs()
        restartFocus()

        // macOS meldet den neuen Tag um Mitternacht und nach dem Aufwachen. Ein eigener Wecker ist nicht nötig.
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(dayChanged), name: .NSCalendarDayChanged, object: nil)
        center.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)

        // Auch wenn ein Skript die App beendet, etwa beim Einrichten einer neuen Fassung, geht keine Eingabe verloren.
        signal(SIGTERM, SIG_IGN)
        let terminated = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        terminated.setEventHandler { MainActor.assumeIsolated { NSApp.terminate(nil) } }
        terminated.resume()
        self.terminated = terminated

        if Self.isTestBuild { runDiagnostics() }
        SoundPlayer.shared.prepare()
    }

    /// Erneuter Start der App im Finder öffnet die Einstellungen.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !settings.isOpen, let anchor = island.settingsAnchor ?? widget.settingsAnchor { settings.open(below: anchor) }
        return false
    }

    /// Eine angefangene Eingabe wird beim Beenden übernommen.
    func applicationWillTerminate(_ notification: Notification) {
        settings.close()
        SoundPlayer.shared.close()
        island.enabled = false
        widget.enabled = false
        topicTiles.enabled = false
        // Ist das Speichern vorhin gescheitert, etwa weil die Festplatte voll war, ist dies der letzte Versuch.
        try? file?.save(plan)
        try? projectsFile?.save(projects)
        // Wer nie ein Thema angelegt hat, bekommt auch keine Datei dafür.
        if topicsChangedOnce { try? topicsFile?.save(topics.withoutEmpty) }
    }

    private func applyPrefs() {
        let prefs = Prefs.shared
        island.followNeighbor = prefs.followNeighbor
        // Beim Einschalten rücken früher markierte Projekte wieder nach oben.
        if prefs.markProjects, projects.groupMarked() { projectsChanged() } else { publishProjects() }
        publishPlan()
        // Untertodos ein oder aus gilt auch für die Dreiecke.
        past.refresh()
        triangles.refresh()
        island.enabled = prefs.showIsland
        widget.enabled = prefs.showWidget
        triangles.enabled = prefs.showTriangles
        if prefs.markProjects, topics.groupMarked() { topicsChanged() } else { publishTopics() }
        island.offersTopics = prefs.showTopics
        // Nach den anderen Widgets, damit ein Ersatzplatz sie nicht verdeckt.
        topicTiles.enabled = prefs.showTopics
        // Der Schalter für die Nachbarschaft wirkt nur bei eingeschalteter Insel.
        island.followNeighbor = prefs.followNeighbor
        syncFocus()
    }

    /// Baut alles Sichtbare in der neuen Sprache auf. Die Einstellungen kümmern sich um sich selbst.
    func languageChanged() {
        past.close()
        island.enabled = false
        widget.enabled = false
        triangles.enabled = false
        topicTiles.enabled = false
        clearHint()
        nextQuestion()
        applyPrefs()
    }

    // MARK: Plan

    func toggle(id: String) { tick(id, animated: true) }

    /// `animated`: Dort, wo geklickt wurde, läuft die Bewegung zum Haken.
    private func tick(_ id: String, animated: Bool) {
        guard rollDay() else { return }
        // Hat der Klick selbst den neuen Tag eingeläutet, gibt es das Todo nicht mehr.
        guard plan.todos.contains(where: { $0.id == id }) else { return }
        if plan.toggle(id: id) {
            if plan.todos.contains(where: { $0.id == id && $0.done }) {
                focus.didTick(at: Date())
                SoundPlayer.shared.tick(plan.completesThree(id) ? .finale(.short) : .todo, animated: animated)
            } else { SoundPlayer.shared.stop() }
            changed()
        } else { show(hint: L("Three are already open", "Es sind schon drei offen")) }
    }

    /// Ohne Blick auf den Kalender, wie `rename`: Über Mitternacht gehört der Text noch zum alten Tag.
    func addStep(_ title: String, to id: String) {
        if plan.addStep(title, to: id) { changed() } else if projects.addStep(title, to: id) { projectsChanged() } else if topics.change(project: id, { $0.addStep(title, to: id) }) { topicsChanged() }
    }

    func toggleStep(id: String) {
        guard rollDay() else { return }
        guard plan.toggleStep(id: id) else { return toggleProjectStep(id) }
        if plan.step(id)?.done == true {
            focus.didTick(at: Date())
            SoundPlayer.shared.tick(.step, animated: true)
        } else { SoundPlayer.shared.stop() }
        changed()
    }

    /// Bei Projekten zählt der Haken nicht für die Frage "Fokus?", denn dort geht es um die drei des Tages.
    private func toggleProjectStep(_ id: String) {
        let done: Bool
        if projects.toggleStep(id: id) {
            done = projects.step(id)?.done == true
            projectsChanged()
        } else if topics.change(project: id, { $0.toggleStep(id: id) }) {
            done = topics.items.contains { $0.projects.step(id)?.done == true }
            topicsChanged()
        } else { return }
        if done { SoundPlayer.shared.tick(.step, animated: true) } else { SoundPlayer.shared.stop() }
    }

    func cycleMark(id: String) {
        guard rollDay() else { return }
        if plan.cycleMark(id: id) { changed() }
    }

    func add(_ title: String, project: String?) {
        guard rollDay() else { return }
        if plan.add(title, project: project) { changed() } else { show(hint: L("Three are already open", "Es sind schon drei offen")) }
    }

    func rename(id: String, to title: String) {
        if projects.rename(id: id, to: title) { projectsChanged() } else if topics.rename(id: id, to: title) { topicsChanged() } else if plan.rename(id: id, to: title) { changed() }
    }

    func move(id: String, onto target: String) {
        let grouped = Prefs.shared.markProjects
        if projects.move(id: id, onto: target, grouped: grouped) { projectsChanged() } else if topics.change(project: id, { $0.move(id: id, onto: target, grouped: grouped) }) { topicsChanged() } else if plan.move(id: id, onto: target) { changed() }
    }

    func remove(id: String) {
        if projects.contains(id) {
            projects.remove(id: id)
            return projectsChanged()
        }
        if topics.remove(id: id) {
            if !topics.contains(id) { Prefs.shared.setTopicTopLeft(id, nil) }
            return topicsChanged()
        }
        plan.remove(id: id)
        changed()
        // Kam es aus den Vortagen mit, steht es jetzt wieder dort.
        publishPast()
    }

    // MARK: Projekte

    func addProject(_ title: String, topic: String?) {
        if let topic {
            if topics.addProject(title, to: topic, on: DayPlan.dayKey(Date())) { topicsChanged() }
        } else if projects.add(title, on: DayPlan.dayKey(Date())) { projectsChanged() }
    }

    func markProject(id: String) {
        // Ein neuer Tag beginnt mit den Vorschlägen, auch wenn der Klick ihn erst einläutet.
        rollDay()
        let full = L("Three are already marked", "Drei sind schon markiert")
        if projects.toggleMark(id: id) { projectsChanged() } else if projects.contains(id) {
            show(hint: full)
        } else if topics.change(project: id, { $0.toggleMark(id: id) }) { topicsChanged() } else if let topic = topics.owner(of: id) {
            show(hint: full, topic: topic)
        }
    }

    // MARK: Themen

    private var topicsChangedOnce = false

    /// Das neue Widget ist gleich bereit für seine Überschrift. Bleibt es leer, verschwindet es wieder.
    func addTopic(near frame: NSRect) {
        guard Prefs.shared.showTopics else { return }
        let id = topics.add()
        topicTiles.reservePlace(for: id, near: frame)
        publishTopics()
        topicTiles.beginNew(id)
    }

    private func topicsChanged() {
        topicsChangedOnce = true
        publishTopics()
        do { try topicsFile?.save(topics.withoutEmpty) } catch { show(hint: L("Could not save", "Speichern fehlgeschlagen")) }
    }

    private func publishTopics() {
        topicTiles.day = plan.day
        let shown = Prefs.shared.markProjects ? topics : topics.unmarked
        topicTiles.topics = Prefs.shared.showSteps ? shown : shown.withoutSteps
    }

    private func projectsChanged() {
        publishProjects()
        do { try projectsFile?.save(projects) } catch { show(hint: L("Could not save", "Speichern fehlgeschlagen")) }
    }

    private func publishProjects() {
        var shown = Prefs.shared.markProjects ? projects : projects.unmarked
        if !Prefs.shared.showSteps { shown = shown.withoutSteps }
        island.projects = shown
        widget.projects = shown
    }

    func openSettings(below frame: NSRect) { settings.toggle(below: frame) }
    func openHistory(near frame: NSRect) {
        rollDay()
        past.toggle(near: frame)
    }
    func openHistory(near frame: NSRect, period: Period) {
        rollDay()
        past.open(near: frame, period: period)
    }
    func quit() { NSApp.terminate(nil) }

    private func changed() {
        publish()
        save()
    }

    private func publish() {
        publishPlan()
        past.refresh()
        triangles.refresh()
        focus.planChanged(plan, at: Date())
        syncFocus()
    }

    private func publishPlan() {
        let shown = Prefs.shared.showSteps ? plan : plan.withoutSteps
        island.plan = shown
        widget.plan = shown
        topicTiles.day = plan.day
    }

    /// Eine andere Frage für die leere Liste, in Insel und Widget dieselbe.
    func nextQuestion() {
        let question = Questions.next(after: island.question, in: Prefs.shared.questions)
        island.question = question
        widget.question = question
    }

    // MARK: Fokus

    /// Beginnt die Zeit von vorn, mit den Werten aus den Einstellungen.
    private func restartFocus() {
        let prefs = Prefs.shared
        focus.first = prefs.focusFirst
        focus.again = prefs.focusAgain
        if prefs.focusOn { focus.start(at: Date()) } else { focus.stop() }
        syncFocus()
    }

    /// Klick auf "Fokus?".
    func answerFocus() {
        focus.answer(at: Date())
        syncFocus()
    }

    @objc private func checkFocus() {
        rollDay()
        focus.check(plan, at: Date())
        syncFocus()
    }

    /// Bringt Anzeige und Wecker auf den Stand. Es gibt höchstens einen Wecker, und macOS darf ihn um bis zu eine
    /// Minute verschieben, um ihn mit anderem zu bündeln. Das schont den Akku.
    private func syncFocus() {
        island.asksFocus = focus.isAsking
        widget.asksFocus = focus.isAsking && !Prefs.shared.showIsland
        guard focusTimer?.fireDate != focus.due else { return }
        focusTimer?.invalidate()
        focusTimer = nil
        guard let due = focus.due else { return }
        let timer = Timer(fireAt: due, interval: 0, target: self, selector: #selector(checkFocus), userInfo: nil, repeats: false)
        timer.tolerance = 60
        RunLoop.main.add(timer, forMode: .common)
        focusTimer = timer
    }

    // MARK: Verlauf

    private var history: History { historyFile.map { $0.load() ?? History() } ?? historyForTesting }

    private func save(_ history: History) throws {
        if let historyFile { try historyFile.save(history) } else { historyForTesting = history }
    }

    /// Klick im Rückblick oder in "Vortage": heute wie in der Liste, an vergangenen Tagen als Nachtrag.
    func toggle(day: String, id: String) {
        guard rollDay() else { return }
        guard day != plan.day else { return tick(id, animated: false) }
        var history = history
        guard history.toggleLate(day: day, id: id) else { return }
        do { try save(history) } catch { return show(hint: L("Could not save", "Speichern fehlgeschlagen")) }
        if history.day(day)?.todos.contains(where: { $0.id == id && $0.done }) == true { SoundPlayer.shared.tick(.todo, animated: false) } else { SoundPlayer.shared.stop() }
        justDone.insert(id)
        publishPast()
        past.refresh()
        triangles.refresh()
    }

    func refreshPast() {
        rollDay()
        justDone = []
        publishPast()
    }

    /// Im Speicher bleibt nur, was offen ist, nicht der ganze Verlauf.
    private func publishPast() {
        let past = history.leftOpen(before: plan.day, keeping: justDone, current: Set(plan.todos.map(\.id)))
        island.past = past
        widget.past = past
    }

    private func save() {
        do { try file?.save(plan) } catch { show(hint: L("Could not save", "Speichern fehlgeschlagen")) }
    }

    /// `false`, wenn der alte Tag noch dasteht, weil er sich nicht aufheben ließ. Neues gehört dann nicht hinein.
    @discardableResult
    private func rollDay() -> Bool { roll(to: DayPlan.dayKey(Date())) }

    /// Ein neuer Tag: Der bisherige kommt in den Verlauf, erst danach beginnt die Liste neu,
    /// nur mit dem, was im Fokus ist. Lässt er sich nicht aufheben, bleibt er stehen, damit nichts verloren geht. Der nächste Klick versucht es wieder.
    @discardableResult
    private func roll(to today: String) -> Bool {
        guard plan.day != today else { return true }
        // Wer über Mitternacht einen Text bearbeitet, behält seine Änderung.
        if let list = TodoListView.typing {
            switch list.editing {
            case .existing(let id)? where plan.todos.contains { $0.id == id } || plan.step(id) != nil: list.finishEditing(commit: true)
            case .newStep?: list.finishEditing(commit: true)
            default: break
            }
        }
        let before = history
        var after = before
        after.record(plan)
        if after != before {
            do { try save(after) } catch {
                show(hint: L("Could not save", "Speichern fehlgeschlagen"))
                return false
            }
        }
        // Beginnt derselbe Kalendertag noch einmal, etwa auf einer Reise nach Westen, geht es mit ihm weiter.
        if let same = after.day(today) { plan = same } else { plan.roll(to: today) }
        restartFocus()
        nextQuestion()
        changed()
        publishPast()
        return true
    }

    @objc nonisolated private func dayChanged() {
        // Die Meldung zum neuen Tag kann auf einem Hintergrund-Thread eintreffen.
        DispatchQueue.main.async { MainActor.assumeIsolated { _ = self.rollDay() } }
    }

    @objc private func didWake() {
        rollDay()
        focus.didWake(at: Date())
        syncFocus()
    }

    @objc private func screensChanged() {
        island.rebuild()
        widget.layout()
        triangles.layout()
        topicTiles.screensChanged()
    }

    /// Mit `topic` erscheint der Hinweis nur im Widget dieses Themas.
    private func show(hint: String, topic: String? = nil) {
        if let topic { topicTiles.show(hint: hint, in: topic) } else {
            island.hint = hint
            widget.hint = hint
        }
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(clearHint), object: nil)
        perform(#selector(clearHint), with: nil, afterDelay: 2.5)
    }

    @objc private func clearHint() {
        island.hint = nil
        widget.hint = nil
        topicTiles.show(hint: nil)
    }

    /// Nur für Prüfungen.
    func replaceForTesting(_ plan: DayPlan) {
        self.plan = plan
        changed()
    }
    func replaceForTesting(_ projects: Projects) {
        self.projects = projects
        projectsChanged()
    }
    func replaceForTesting(_ topics: Topics) {
        self.topics = topics
        topicsChanged()
    }
    func replaceForTesting(_ history: History) {
        historyForTesting = history
        publishPast()
        triangles.refresh()
    }
    func passTimeForTesting(minutes: Double) {
        focus.check(plan, at: Date().addingTimeInterval(minutes * 60))
        syncFocus()
    }
    func rollForTesting(to day: String) { roll(to: day) }
    var savedHistoryForTesting: History { history }
}
