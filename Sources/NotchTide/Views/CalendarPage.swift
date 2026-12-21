import SwiftUI

/// Alcove-like calendar page: a month grid on the left, the events of the
/// chosen day on the right. Today is picked at first.
struct CalendarPage: View {
    @ObservedObject var system: SystemModel
    @State private var selectedDay = Calendar.current.startOfDay(for: Date())

    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(Date().formatted(.dateTime.month(.wide).year()))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.primary)

                    Spacer(minLength: 8)

                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        Text(context.date.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.secondary)
                    }
                }

                MonthGrid(eventDays: system.eventDays, selectedDay: selectedDay) { day in
                    selectedDay = day
                }
            }
            .frame(width: 232, alignment: .leading)

            Rectangle()
                .fill(Theme.bar)
                .frame(width: 1)

            EventsList(system: system, day: selectedDay)
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}

/// The days of the current month, Monday or Sunday first, today in a white
/// pill. A click picks another day.
struct MonthGrid: View {
    var eventDays: Set<Int>
    var selectedDay: Date
    var onSelect: (Date) -> Void

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 2) {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.tertiary)
                        .frame(maxWidth: .infinity)
                }
            }

            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, date in
                    DayCell(
                        date: date,
                        isToday: date.map { calendar.isDateInToday($0) } ?? false,
                        isSelected: date.map { calendar.isDate($0, inSameDayAs: selectedDay) } ?? false,
                        hasEvent: date.map { eventDays.contains(calendar.component(.day, from: $0)) } ?? false,
                        onSelect: {
                            if let date { onSelect(date) }
                        }
                    )
                }
            }
        }
    }

    private var days: [Date?] {
        CalendarModel.gridDays(for: Date(), calendar: calendar)
    }

    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let shift = max(0, min(symbols.count - 1, calendar.firstWeekday - 1))
        return Array(symbols[shift...]) + Array(symbols[..<shift])
    }
}

private struct DayCell: View {
    var date: Date?
    var isToday: Bool
    var isSelected: Bool
    var hasEvent: Bool
    var onSelect: () -> Void

    private let calendar = Calendar.current

    var body: some View {
        Button(action: onSelect) {
            ZStack {
                if isToday {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 17, height: 17)
                } else if isSelected {
                    Circle()
                        .fill(Color.white.opacity(0.16))
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.6), lineWidth: 0.75)
                        )
                        .frame(width: 17, height: 17)
                }

                Text(dayText)
                    .font(.system(size: 9.5, weight: isToday || isSelected ? .bold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(colour)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 19)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                if hasEvent && !isToday {
                    Circle()
                        .fill(Color.white.opacity(isSelected ? 0.95 : 0.7))
                        .frame(width: 2.5, height: 2.5)
                        .offset(y: -1)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(date == nil)
    }

    private var dayText: String {
        guard let date else { return "" }
        return String(calendar.component(.day, from: date))
    }

    private var colour: Color {
        if isToday { return .black }
        if isSelected { return Theme.primary }
        return date == nil ? .clear : Theme.primary.opacity(0.72)
    }
}

private struct EventsList: View {
    @ObservedObject var system: SystemModel
    var day: Date

    private var events: [SystemModel.UpcomingEvent] {
        system.events(on: day)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(CalendarModel.title(for: day))
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.1)
                .textCase(.uppercase)
                .foregroundStyle(Theme.tertiary)
                .lineLimit(1)

            if system.calendarAccess == .denied {
                Text("Calendrier non autorisé")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.tertiary)
            } else if events.isEmpty {
                Text("Rien de prévu")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.tertiary)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(events) { event in
                        HStack(alignment: .center, spacing: 10) {
                            Capsule()
                                .fill(Color.white.opacity(0.35))
                                .frame(width: 2, height: 24)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(event.title)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Theme.primary)
                                    .lineLimit(1)

                                if event.isAllDay {
                                    Text("Toute la journée")
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(Theme.tertiary)
                                } else {
                                    Text(event.start, format: .dateTime.hour().minute())
                                        .font(.system(size: 10, weight: .medium))
                                        .monospacedDigit()
                                        .foregroundStyle(Theme.tertiary)
                                }
                            }

                            Spacer(minLength: 0)
                        }
                    }
                }
            }

            Spacer(minLength: 0)

            HStack(spacing: 7) {
                Image(systemName: batterySymbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.tertiary)

                Text(batteryText)
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
            }
        }
    }

    private var batteryText: String {
        guard let battery = system.battery else { return "Sur secteur" }
        return battery.charging ? "\(battery.level) %  ·  en charge" : "\(battery.level) %"
    }

    private var batterySymbol: String {
        guard let battery = system.battery else { return "powerplug" }
        if battery.charging { return "battery.100percent.bolt" }
        if battery.level >= 88 { return "battery.100percent" }
        if battery.level >= 63 { return "battery.75percent" }
        if battery.level >= 38 { return "battery.50percent" }
        if battery.level >= 13 { return "battery.25percent" }
        return "battery.0percent"
    }
}
