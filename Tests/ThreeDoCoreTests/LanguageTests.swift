import Testing
@testable import ThreeDoCore

@Suite struct LanguageTests {
    private let today = "2026-12-23"

    @Test func deutscheTexte() {
        Language.$scoped.withValue(.german) {
            #expect(Days.short("2026-12-21") == "21. Dezember" && Days.brief("2026-12-21") == "Mo 21.12.")
            #expect(Days.weekTitle(today, today: today) == "Diese Woche · KW 52")
            #expect(Period.week.title(today: today, offset: -1) == "KW 51 · 14. – 20. Dezember")
            #expect(Period.week.title(today: today, offset: 1) == "KW 53 · 28. Dezember 2026 – 3. Januar 2027")
            #expect(Period.quarter.title(today: today, offset: 0) == "4. Quartal 2026")
            #expect(Project(title: "a", since: "2026-12-20").age(today: today) == "3 Tage")
            #expect(PlanSummary.headline(DayPlan(day: today)) == "Noch nichts geplant")
        }
        #expect(PlanSummary.headline(DayPlan(day: today)) == "Nothing planned yet")
    }

    @Test func fragenWechselnMit() {
        let german = Questions.standard(.german), english = Questions.standard(.english)
        #expect(german.count == english.count)
        #expect(Questions.translated([german[2], "Eigene?", german[0]], to: .english) == [english[2], "Eigene?", english[0]])
        #expect(Questions.translated(english, to: .english) == english)
    }
}
