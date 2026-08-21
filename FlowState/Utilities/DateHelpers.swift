import Foundation

enum DateHelpers {
    private static let calendar = Calendar.current

    static func time(hour: Int, minute: Int, on date: Date = .now) -> Date {
        var components = calendar.dateComponents([.year, .month, .day], from: date)
        components.hour = hour
        components.minute = minute
        components.second = 0
        return calendar.date(from: components) ?? date
    }

    static func formattedTime(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    static func weekdayIndex(for date: Date) -> Int {
        let weekday = calendar.component(.weekday, from: date)
        // Convert Sunday=1 ... Saturday=7 to Monday=1 ... Sunday=7
        return weekday == 1 ? 7 : weekday - 1
    }

    static func isActiveDay(_ activeDays: [Int], on date: Date) -> Bool {
        activeDays.contains(weekdayIndex(for: date))
    }

    static func minutesSinceMidnight(on date: Date) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    static func minutesSinceMidnight(for time: Date) -> Int {
        minutesSinceMidnight(on: time)
    }

    static func isWithinActiveWindow(start: Date, end: Date, at date: Date) -> Bool {
        let current = minutesSinceMidnight(on: date)
        let startMinutes = minutesSinceMidnight(for: start)
        let endMinutes = minutesSinceMidnight(for: end)

        if startMinutes <= endMinutes {
            return current >= startMinutes && current <= endMinutes
        }

        // Overnight window (e.g. 22:00 – 06:00)
        return current >= startMinutes || current <= endMinutes
    }

    static func shouldFireNow(reminder: Reminder, at date: Date = .now) -> Bool {
        reminder.isEnabled
            && isActiveDay(reminder.activeDays, on: date)
            && isWithinActiveWindow(
                start: reminder.activeStartTime,
                end: reminder.activeEndTime,
                at: date
            )
    }

    static func timeUntilNextActiveWindow(reminder: Reminder, from date: Date = .now) -> Duration {
        let seconds = max(1, nextActiveWindowStart(reminder: reminder, from: date).timeIntervalSince(date))
        return .seconds(seconds)
    }

    static func nextActiveWindowStart(reminder: Reminder, from date: Date = .now) -> Date {
        let startMinutes = minutesSinceMidnight(for: reminder.activeStartTime)
        let endMinutes = minutesSinceMidnight(for: reminder.activeEndTime)
        let currentMinutes = minutesSinceMidnight(on: date)

        for dayOffset in 0..<8 {
            guard let candidateDay = calendar.date(byAdding: .day, value: dayOffset, to: calendar.startOfDay(for: date)) else {
                continue
            }

            guard isActiveDay(reminder.activeDays, on: candidateDay) else {
                continue
            }

            var startComponents = calendar.dateComponents([.year, .month, .day], from: candidateDay)
            startComponents.hour = startMinutes / 60
            startComponents.minute = startMinutes % 60
            startComponents.second = 0

            guard let windowStart = calendar.date(from: startComponents) else {
                continue
            }

            if dayOffset == 0 {
                if isWithinActiveWindow(
                    start: reminder.activeStartTime,
                    end: reminder.activeEndTime,
                    at: date
                ) {
                    return date
                }

                if startMinutes <= endMinutes {
                    if currentMinutes < startMinutes {
                        return windowStart
                    }
                } else if currentMinutes < startMinutes && currentMinutes > endMinutes {
                    return windowStart
                }
            } else {
                return windowStart
            }
        }

        return date.addingTimeInterval(3600)
    }

    static func activeDaysDescription(_ activeDays: [Int]) -> String {
        let sorted = activeDays.sorted()
        if sorted == [1, 2, 3, 4, 5] { return "Weekdays" }
        if sorted == [6, 7] { return "Weekends" }
        if sorted == [1, 2, 3, 4, 5, 6, 7] { return "Every day" }

        let labels = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        return sorted.compactMap { day in
            guard day >= 1, day <= 7 else { return nil }
            return labels[day - 1]
        }.joined(separator: ", ")
    }

    static let weekdayLabels: [(index: Int, label: String, short: String)] = [
        (1, "Monday", "M"),
        (2, "Tuesday", "T"),
        (3, "Wednesday", "W"),
        (4, "Thursday", "T"),
        (5, "Friday", "F"),
        (6, "Saturday", "S"),
        (7, "Sunday", "S")
    ]
}
