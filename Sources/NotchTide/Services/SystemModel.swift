import AppKit
import Combine
import EventKit
import IOKit.ps

@MainActor
final class SystemModel: ObservableObject {
    enum CalendarAccess {
        case pending
        case granted
        case denied
    }

    struct Battery: Equatable {
        var level: Int
        var charging: Bool
    }

    struct UpcomingEvent: Equatable, Identifiable {
        var title: String
        var start: Date
        var isAllDay: Bool = false

        var id: String { "\(start.timeIntervalSinceReferenceDate)-\(title)" }
    }

    @Published private(set) var battery: Battery?
    @Published private(set) var nextEvent: UpcomingEvent?
    @Published private(set) var todayEvents: [UpcomingEvent] = []
    /// Events of the current month, grouped by the start of their day.
    @Published private(set) var monthEvents: [Date: [UpcomingEvent]] = [:]
    @Published private(set) var calendarAccess: CalendarAccess = .pending

    /// Days of this month that hold an event: the grid marks them with a dot.
    var eventDays: Set<Int> {
        let calendar = Calendar.current
        return Set(monthEvents.keys.map { calendar.component(.day, from: $0) })
    }

    /// Events of the day picked in the grid. Today keeps only what is left;
    /// another day lists all its events.
    func events(on day: Date) -> [UpcomingEvent] {
        CalendarModel.events(on: day, todayEvents: todayEvents, monthEvents: monthEvents)
    }

    private let store = EKEventStore()
    private var timer: Timer?

    init() {
        refreshBattery()
        requestCalendarAccess()

        let timer = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshBattery()
                self?.refreshEvents()
            }
        }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func refreshBattery() {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef]
        else {
            battery = nil
            return
        }

        for source in sources {
            guard let raw = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any]
            else { continue }
            guard (raw["Type"] as? String) == "InternalBattery" else { continue }

            let level = raw["Current Capacity"] as? Int ?? 0
            let charging = raw["Is Charging"] as? Bool ?? false
            battery = Battery(level: level, charging: charging)
            return
        }

        battery = nil
    }

    private func requestCalendarAccess() {
        // EventKit needs a real app bundle and a usage description.
        guard Bundle.main.bundleIdentifier != nil,
              Bundle.main.object(forInfoDictionaryKey: "NSCalendarsFullAccessUsageDescription") != nil
        else {
            calendarAccess = .denied
            return
        }

        Task {
            do {
                let granted = try await store.requestFullAccessToEvents()
                calendarAccess = granted ? .granted : .denied
            } catch {
                calendarAccess = .denied
            }
            refreshEvents()
        }
    }

    private func refreshEvents() {
        guard calendarAccess == .granted else { return }

        let calendar = Calendar.current
        let now = Date()
        let startOfToday = calendar.startOfDay(for: now)

        // Next appointment in the coming 24 hours, for the info column.
        if let end = calendar.date(byAdding: .day, value: 1, to: now) {
            let predicate = store.predicateForEvents(withStart: now, end: end, calendars: nil)
            let next = store.events(matching: predicate)
                .filter { !$0.isAllDay }
                .sorted { $0.startDate < $1.startDate }
                .first
            nextEvent = next.map { UpcomingEvent(title: $0.title ?? "Événement", start: $0.startDate) }
        }

        // All of today, for the calendar page.
        if let endOfToday = calendar.date(byAdding: .day, value: 1, to: startOfToday) {
            let predicate = store.predicateForEvents(withStart: startOfToday, end: endOfToday, calendars: nil)
            // Finished events drop out: the calendar page only lists what is left today.
            todayEvents = store.events(matching: predicate)
                .filter { $0.isAllDay || ($0.endDate ?? $0.startDate) > now }
                .sorted { $0.startDate < $1.startDate }
                .prefix(3)
                .map(Self.upcoming)
        }

        // The whole month, grouped by day: the grid marks busy days and the
        // list shows the events of the day the user picks.
        if let startOfMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)),
           let startOfNextMonth = calendar.date(byAdding: .month, value: 1, to: startOfMonth) {
            let predicate = store.predicateForEvents(withStart: startOfMonth, end: startOfNextMonth, calendars: nil)
            var grouped: [Date: [UpcomingEvent]] = [:]
            for event in store.events(matching: predicate).sorted(by: { $0.startDate < $1.startDate }) {
                let day = calendar.startOfDay(for: event.startDate)
                grouped[day, default: []].append(Self.upcoming(event))
            }
            monthEvents = grouped.mapValues { Array($0.prefix(3)) }
        }
    }

    private static func upcoming(_ event: EKEvent) -> UpcomingEvent {
        UpcomingEvent(title: event.title ?? "Événement", start: event.startDate, isAllDay: event.isAllDay)
    }
}

/// Day selection rules for the calendar page, kept pure for the tests.
enum CalendarModel {
    /// Grid slots for the month of `date`: empty slots first, then each day.
    static func gridDays(for date: Date, calendar: Calendar = .current) -> [Date?] {
        guard let start = calendar.date(from: calendar.dateComponents([.year, .month], from: date)),
              let range = calendar.range(of: .day, in: .month, for: date)
        else { return [] }

        let weekday = calendar.component(.weekday, from: start)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        let days = range.compactMap { day in
            calendar.date(byAdding: .day, value: day - 1, to: start)
        }
        return Array(repeating: nil, count: leading) + days
    }

    /// Today takes the list already filtered by SystemModel; any other day
    /// takes its events from the month, grouped by the start of the day.
    static func events(
        on day: Date,
        today: Date = Date(),
        todayEvents: [SystemModel.UpcomingEvent],
        monthEvents: [Date: [SystemModel.UpcomingEvent]],
        calendar: Calendar = .current
    ) -> [SystemModel.UpcomingEvent] {
        if calendar.isDate(day, inSameDayAs: today) { return todayEvents }
        return monthEvents[calendar.startOfDay(for: day)] ?? []
    }

    /// Heading of the events list: "Aujourd'hui" or the full date.
    static func title(for day: Date, today: Date = Date(), calendar: Calendar = .current) -> String {
        if calendar.isDate(day, inSameDayAs: today) { return "Aujourd'hui" }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}
