import AppKit
import EventKit

/// Events from Mac Calendar: iCloud, and every account added in System Settings.
final class MacCalendar {
    enum Access { case notAsked, granted, denied }

    private(set) var store = EKEventStore()

    var access: Access {
        let status = EKEventStore.authorizationStatus(for: .event)
        switch status {
        case .notDetermined: return .notAsked
        case .restricted, .denied: return .denied
        default:
            if #available(macOS 14.0, *) { return status == .fullAccess ? .granted : .denied }
            return .granted
        }
    }

    func resetStore() { store = EKEventStore() }

    func requestAccess(_ done: @escaping (Bool) -> Void) {
        let finish: (Bool, Error?) -> Void = { [weak self] granted, _ in
            DispatchQueue.main.async {
                // A store made before access was given can keep seeing nothing.
                if granted { self?.store = EKEventStore() }
                done(granted)
            }
        }
        if #available(macOS 14.0, *) {
            store.requestFullAccessToEvents(completion: finish)
        } else {
            store.requestAccess(to: .event, completion: finish)
        }
    }

    func calendars() -> [CalendarInfo] {
        guard access == .granted else { return [] }
        return store.calendars(for: .event).map { cal in
            CalendarInfo(id: "mac:" + cal.calendarIdentifier, title: cal.title, colorHex: cal.color.hexString,
                         source: .mac, account: cal.source?.title ?? "", note: Self.note(for: cal))
        }
    }

    private static func note(for cal: EKCalendar) -> String {
        if cal.type == .birthday { return "Birthdays" }
        if cal.isSubscribed || cal.type == .subscription { return "Subscribed" }
        guard let source = cal.source else { return "" }
        switch source.sourceType {
        case .local: return "On My Mac"
        case .exchange: return source.title
        case .calDAV: return source.title
        default: return source.title
        }
    }

    func events(from start: Date, to end: Date) -> [CalEvent] {
        guard access == .granted, start < end else { return [] }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate).compactMap { e in
            if e.status == .canceled { return nil }
            if let me = e.attendees?.first(where: { $0.isCurrentUser }), me.participantStatus == .declined { return nil }
            let id = e.calendarItemIdentifier
            return CalEvent(
                id: "mac:\(id):\(Int(e.startDate.timeIntervalSince1970))",
                title: (e.title?.isEmpty == false ? e.title! : "Untitled"),
                start: e.startDate, end: e.endDate, isAllDay: e.isAllDay,
                calendarID: "mac:" + (e.calendar?.calendarIdentifier ?? ""),
                location: e.location ?? "",
                notes: e.notes ?? "",
                meeting: MeetingLinks.find(in: [e.url?.absoluteString, e.location, e.notes]),
                iCalUID: e.calendarItemExternalIdentifier,
                ekID: id,
                isRecurring: e.hasRecurrenceRules,
                source: .mac)
        }
    }

    /// Calendar's own link to an event. A repeating event also needs the occurrence's start, in UTC.
    static func calendarURL(for event: CalEvent) -> URL? {
        guard let id = event.ekID, let escaped = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else { return nil }
        var path = escaped
        if event.isRecurring {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            // All-day occurrences are named by their own day, timed ones by their start in UTC.
            f.timeZone = event.isAllDay ? .current : TimeZone(identifier: "UTC")
            f.dateFormat = event.isAllDay ? "yyyyMMdd" : "yyyyMMdd'T'HHmmss'Z'"
            path = f.string(from: event.start) + "/" + escaped
        }
        return URL(string: "ical://ekevent/\(path)?method=show&options=more")
    }

    static let privacySettingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!
}
