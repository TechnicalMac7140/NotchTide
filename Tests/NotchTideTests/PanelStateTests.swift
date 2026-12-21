import XCTest
@testable import NotchTide

/// Page rules: swipe only walks the pages the user keeps on.
@MainActor
final class PanelStateTests: XCTestCase {
    func testStepUsesEnabledPagesOnly() {
        let state = PanelState()
        state.apply(pages: [.duo, .music])
        state.mode = .music

        state.step(1)
        XCTAssertEqual(state.mode, .duo)
    }

    func testStepWrapsBackwards() {
        let state = PanelState()
        state.apply(pages: [.music, .calendar])
        state.mode = .music

        state.step(-1)
        XCTAssertEqual(state.mode, .calendar)
    }

    func testDisablingCurrentPageMovesToFirstEnabled() {
        let state = PanelState()
        state.mode = .timer

        state.apply(pages: [.music, .calendar])
        XCTAssertEqual(state.mode, .music)
        XCTAssertEqual(state.enabledModes, [.music, .calendar])
    }

    func testEmptyPageListKeepsOnePage() {
        let state = PanelState()
        state.mode = .calendar

        state.apply(pages: [])
        XCTAssertEqual(state.enabledModes, [.duo])
        XCTAssertEqual(state.mode, .duo)
    }

    func testStepFromDisabledPageStartsAtFirst() {
        let state = PanelState()
        state.apply(pages: [.music, .timer])
        state.mode = .calendar

        state.step(1)
        XCTAssertEqual(state.mode, .music)
    }

    func testFirstOpeningPrefersDuoWithMusic() {
        let state = PanelState()
        state.resetMode(hasTrack: true)
        XCTAssertEqual(state.mode, .duo)

        state.resetMode(hasTrack: false)
        XCTAssertEqual(state.mode, .calendar)
    }
}

/// Calendar day selection: grid layout and events of the chosen day.
final class CalendarModelTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        calendar.locale = Locale(identifier: "fr_FR")
        calendar.firstWeekday = 2
        return calendar
    }()

    private func noon(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date()
    }

    private func midnight(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.startOfDay(for: noon(year, month, day))
    }

    func testGridStartsOnMondayFirst() {
        let grid = CalendarModel.gridDays(for: noon(2026, 12, 15), calendar: calendar)
        // 1 December 2026 is a Tuesday: one empty slot before it.
        let dates = grid.compactMap { $0 }
        XCTAssertEqual(grid.count, 32)
        XCTAssertNil(grid[0])
        XCTAssertEqual(dates.count, 31)
        XCTAssertEqual(calendar.component(.day, from: dates.first ?? Date()), 1)
        XCTAssertEqual(calendar.component(.day, from: dates.last ?? Date()), 31)
    }

    func testGridStartsOnSundayWhenThatIsFirst() {
        var sunday = calendar
        sunday.firstWeekday = 1
        let grid = CalendarModel.gridDays(for: noon(2026, 12, 15), calendar: sunday)
        // Tuesday 1 December: two empty slots (Sunday and Monday) before it.
        XCTAssertEqual(grid.prefix(2).compactMap { $0 }.count, 0)
        XCTAssertEqual(grid.compactMap { $0 }.count, 31)
    }

    func testTodayKeepsTheTodayList() {
        let today = noon(2026, 12, 21)
        let todayEvent = SystemModel.UpcomingEvent(title: "Dentiste", start: noon(2026, 12, 21))
        let other = SystemModel.UpcomingEvent(title: "Réunion", start: noon(2026, 12, 17))

        let picked = CalendarModel.events(
            on: today,
            today: today,
            todayEvents: [todayEvent],
            monthEvents: [midnight(2026, 12, 17): [other]],
            calendar: calendar
        )

        XCTAssertEqual(picked, [todayEvent])
        XCTAssertEqual(
            CalendarModel.title(for: today, today: today, calendar: calendar),
            "Aujourd'hui"
        )
    }

    func testAnotherDayUsesTheMonthEvents() {
        let today = noon(2026, 12, 21)
        let event = SystemModel.UpcomingEvent(title: "Réunion", start: noon(2026, 12, 17))
        let month = [midnight(2026, 12, 17): [event]]

        let picked = CalendarModel.events(
            on: midnight(2026, 12, 17),
            today: today,
            todayEvents: [],
            monthEvents: month,
            calendar: calendar
        )
        let empty = CalendarModel.events(
            on: midnight(2026, 12, 18),
            today: today,
            todayEvents: [],
            monthEvents: month,
            calendar: calendar
        )

        XCTAssertEqual(picked, [event])
        XCTAssertTrue(empty.isEmpty)
    }
}
