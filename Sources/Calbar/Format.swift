import Foundation

/// Dates and times as the menu bar and panel write them, in the user's language and clock.
enum Fmt {
    static var calendar: Calendar { Calendar.current }

    private static func formatter(_ template: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = .autoupdatingCurrent
        f.setLocalizedDateFormatFromTemplate(template)
        return f
    }

    /// Whether the user's clock is 12-hour.
    static var uses12Hour: Bool {
        (DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .autoupdatingCurrent) ?? "").contains("a")
    }

    static func time(_ d: Date) -> String { formatter(uses12Hour ? "h:mm a" : "HH:mm").string(from: d) }
    static func date(_ d: Date, _ style: DateStyle) -> String { formatter(style.template).string(from: d) }
    static func monthName(_ d: Date) -> String { formatter("LLLL").string(from: d) }
    static func monthShort(_ d: Date) -> String { formatter("LLL").string(from: d) }
    static func year(_ d: Date) -> String { formatter("y").string(from: d) }
    static func weekday(_ d: Date) -> String { formatter("EEEE").string(from: d) }
    static func weekdayShort(_ d: Date) -> String { formatter("EEE").string(from: d) }
    static func dayMonth(_ d: Date) -> String { formatter("dMMMM").string(from: d) }
    static func dayMonthShort(_ d: Date) -> String { formatter("EEEdMMM").string(from: d) }
    static func dayMonthYear(_ d: Date) -> String { formatter("dMMMMy").string(from: d) }

    /// "12 min", "1 hr 5 min".
    static func duration(minutes m: Int) -> String {
        let h = m / 60, r = m % 60
        if h == 0 { return "\(r) min" }
        return r == 0 ? "\(h) hr" : "\(h) hr \(r) min"
    }

    /// "12m", "1h 5m": short, for the menu bar.
    static func shortDuration(minutes m: Int) -> String {
        let h = m / 60, r = m % 60
        if h == 0 { return "\(r)m" }
        return r == 0 ? "\(h)h" : "\(h)h \(r)m"
    }

    static func minutes(from a: Date, to b: Date) -> Int { max(0, Int((b.timeIntervalSince(a) / 60).rounded(.up))) }

    /// "Today", "Tomorrow", "Yesterday" or the weekday, and the date beside it.
    static func dayLabel(_ d: Date, now: Date) -> (head: String, sub: String) {
        let cal = calendar
        let n = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: d)).day ?? 0
        switch n {
        case 0: return ("Today", dayMonthShort(d))
        case 1: return ("Tomorrow", dayMonthShort(d))
        case -1: return ("Yesterday", dayMonthShort(d))
        default: return (weekday(d), formatter("dMMM").string(from: d))
        }
    }

    /// "in 12 min", "tomorrow", "Saturday": when the next event is, for the Next card.
    static func whenNext(_ e: CalEvent, now: Date) -> String {
        let cal = calendar
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: e.start)).day ?? 0
        if days == 0 { return "in " + duration(minutes: minutes(from: now, to: e.start)) }
        if days == 1 { return "tomorrow" }
        return weekday(e.start)
    }

    static func range(_ e: CalEvent) -> String { time(e.start) + " to " + time(e.end) }
}

/// What the menu bar item says.
struct MenuBarText: Equatable {
    var showIcon = false
    var date: String?
    var next: String?
    var nextColorHex: String?
    var accessibility: String

    static func make(prefs: Prefs, now: Date, live: CalEvent?, next: CalEvent?, colorHex: (CalEvent) -> String?) -> MenuBarText {
        let date = Fmt.date(now, prefs.dateStyle)
        let cal = Calendar.current
        var nextText: String?
        var event: CalEvent?
        if let live, now.timeIntervalSince(live.start) < 10 * 60 {
            nextText = short(live.title) + " now"
            event = live
        } else if let next, cal.isDate(next.start, inSameDayAs: now) {
            let mins = Fmt.minutes(from: now, to: next.start)
            let countdown = prefs.countdownMinutes == -1 || (prefs.countdownMinutes > 0 && mins <= prefs.countdownMinutes)
            nextText = short(next.title) + (countdown ? " in " + Fmt.shortDuration(minutes: mins) : " " + Fmt.time(next.start))
            event = next
        }
        var t = MenuBarText(accessibility: "Calbar: " + date + (nextText.map { ", " + $0 } ?? ""))
        switch prefs.menuBar {
        case .dateNext: t.date = date; t.next = nextText
        case .date: t.date = date
        case .next: t.next = nextText; t.showIcon = nextText == nil
        case .icon: t.showIcon = true
        }
        if t.next != nil, let event { t.nextColorHex = colorHex(event) }
        return t
    }

    static func short(_ title: String) -> String { title.count > 20 ? String(title.prefix(19)).trimmingCharacters(in: .whitespaces) + "…" : title }
}
