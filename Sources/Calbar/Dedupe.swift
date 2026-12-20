import Foundation

/// The same calendar can reach Calbar twice: through Mac Calendar (a Google or Exchange account
/// added in System Settings) and through a direct sign-in. Calbar shows each event once and keeps
/// the direct copy, which has the meeting link and the user's reply.
enum Dedupe {
    /// Marks the Mac calendars that belong to an account also signed in directly. Mac Calendar names
    /// a Google or Exchange account after its email address, so the account names are compared.
    static func markDuplicateCalendars(_ mac: [CalendarInfo], accounts: [RemoteAccount]) -> [CalendarInfo] {
        let byEmail = Dictionary(accounts.map { ($0.email.lowercased(), $0.kind) }, uniquingKeysWith: { a, _ in a })
        return mac.map { cal in
            var c = cal
            c.duplicateOf = byEmail[cal.account.lowercased()]
            return c
        }
    }

    /// Mac events, less the ones a direct sign-in already has.
    /// - A Mac calendar marked as a duplicate gives nothing.
    /// - An event with the same iCalendar UID and start as a direct one is the same event.
    /// - Failing a UID (Exchange often has none), the same title, start and end.
    static func macEventsToShow(_ mac: [CalEvent], direct: [CalEvent], macCalendars: [String: CalendarInfo]) -> [CalEvent] {
        struct UIDKey: Hashable { let uid: String; let start: Int }
        struct TitleKey: Hashable { let title: String; let start: Int; let end: Int; let allDay: Bool }
        func minute(_ d: Date) -> Int { Int((d.timeIntervalSince1970 / 60).rounded()) }

        var uids = Set<UIDKey>()
        var titles = Set<TitleKey>()
        for e in direct {
            if let uid = e.iCalUID?.lowercased(), !uid.isEmpty { uids.insert(UIDKey(uid: uid, start: minute(e.start))) }
            titles.insert(TitleKey(title: e.title.lowercased(), start: minute(e.start), end: minute(e.end), allDay: e.isAllDay))
        }
        return mac.filter { e in
            if macCalendars[e.calendarID]?.duplicateOf != nil { return false }
            if let uid = e.iCalUID?.lowercased(), uids.contains(UIDKey(uid: uid, start: minute(e.start))) { return false }
            return !titles.contains(TitleKey(title: e.title.lowercased(), start: minute(e.start), end: minute(e.end), allDay: e.isAllDay))
        }
    }

    /// Holidays and birthdays often come from two calendars at once (a Google holiday calendar and a
    /// subscribed one). All-day events with the same title on the same day show once: the first wins.
    static func collapseAllDay(_ events: [CalEvent], calendar: Calendar = .current) -> [CalEvent] {
        struct Key: Hashable { let title: String; let day: Date }
        var seen = Set<Key>()
        return events.filter { e in
            guard e.isAllDay else { return true }
            return seen.insert(Key(title: normalized(e.title), day: calendar.startOfDay(for: e.start))).inserted
        }
    }

    /// Lowercased, with curly quotes made straight and spaces squeezed.
    static func normalized(_ title: String) -> String {
        title.lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'").replacingOccurrences(of: "\u{2018}", with: "'")
            .replacingOccurrences(of: "\u{201C}", with: "\"").replacingOccurrences(of: "\u{201D}", with: "\"")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
