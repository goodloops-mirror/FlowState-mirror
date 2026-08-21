import Foundation
import Testing
@testable import FlowState

struct DateHelpersTests {
    @Test func weekdayIndexMondayThroughSunday() {
        var components = DateComponents()
        components.year = 2026
        components.month = 8
        components.day = 17 // Monday
        components.hour = 12
        let monday = Calendar.current.date(from: components)!

        #expect(DateHelpers.weekdayIndex(for: monday) == 1)

        components.day = 23 // Sunday
        let sunday = Calendar.current.date(from: components)!
        #expect(DateHelpers.weekdayIndex(for: sunday) == 7)
    }

    @Test func activeWindowWithinSameDay() {
        let start = DateHelpers.time(hour: 9, minute: 0)
        let end = DateHelpers.time(hour: 17, minute: 0)
        let midday = DateHelpers.time(hour: 12, minute: 0)

        #expect(DateHelpers.isWithinActiveWindow(start: start, end: end, at: midday))
    }

    @Test func activeWindowOutsideSameDay() {
        let start = DateHelpers.time(hour: 9, minute: 0)
        let end = DateHelpers.time(hour: 17, minute: 0)
        let evening = DateHelpers.time(hour: 20, minute: 0)

        #expect(!DateHelpers.isWithinActiveWindow(start: start, end: end, at: evening))
    }

    @Test func shouldFireWhenEnabledWithinWindowAndDay() {
        let reminder = Reminder(
            title: "Test",
            intervalMinutes: 30,
            activeStartTime: DateHelpers.time(hour: 9, minute: 0),
            activeEndTime: DateHelpers.time(hour: 17, minute: 0),
            activeDays: [1, 2, 3, 4, 5]
        )

        var components = DateComponents()
        components.year = 2026
        components.month = 8
        components.day = 17
        components.hour = 10
        components.minute = 0
        let mondayMorning = Calendar.current.date(from: components)!

        #expect(DateHelpers.shouldFireNow(reminder: reminder, at: mondayMorning))
    }

    @Test func activeDaysDescriptionWeekdays() {
        #expect(DateHelpers.activeDaysDescription([1, 2, 3, 4, 5]) == "Weekdays")
    }
}
