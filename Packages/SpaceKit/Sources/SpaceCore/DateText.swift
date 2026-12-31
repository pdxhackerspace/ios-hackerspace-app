import Foundation

/// Exact dates and times in words, with a relative word added when it helps.
public struct DateText: Sendable {
    public var calendar: Calendar
    public var locale: Locale

    public init(calendar: Calendar = .current, locale: Locale = .current) {
        self.calendar = calendar
        self.locale = locale
    }

    private var style: Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    }

    /// "Thursday, January 7", with the year when it is not this year.
    public func day(_ date: Date, now: Date) -> String {
        let base = style.weekday(.wide).month(.wide).day()
        let sameYear = calendar.isDate(date, equalTo: now, toGranularity: .year)
        return date.formatted(sameYear ? base : base.year())
    }

    /// "Tomorrow, Thursday, January 7"
    public func relativeDay(_ date: Date, now: Date) -> String {
        guard let word = relativeWord(date, now: now) else { return day(date, now: now) }
        return "\(word), \(day(date, now: now))"
    }

    public func time(_ date: Date) -> String {
        date.formatted(style.hour().minute())
    }

    /// "Tomorrow, Thursday, January 7, 6:30 PM"
    public func moment(_ date: Date, now: Date) -> String {
        "\(relativeDay(date, now: now)), \(time(date))"
    }

    /// "Tomorrow, Thursday, January 7, 6:30 PM to 8:30 PM"
    public func span(from start: Date, to end: Date?, now: Date) -> String {
        let begins = moment(start, now: now)
        guard let end, end > start else { return begins }
        if calendar.isDate(start, inSameDayAs: end) { return "\(begins) to \(time(end))" }
        return "\(begins) to \(day(end, now: now)), \(time(end))"
    }

    private func relativeWord(_ date: Date, now: Date) -> String? {
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: now),
            to: calendar.startOfDay(for: date)
        ).day
        return switch days {
        case 0: "Today"
        case 1: "Tomorrow"
        case -1: "Yesterday"
        default: nil
        }
    }
}
