import AppKit
import SwiftUI

/// Where a calendar comes from: Mac Calendar (EventKit), or a direct sign-in.
enum SourceKind: String, Codable, CaseIterable, Identifiable {
    case mac, google, microsoft

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mac: return "Mac Calendar"
        case .google: return "Google Calendar"
        case .microsoft: return "Microsoft 365 and Outlook"
        }
    }

    var shortTitle: String {
        switch self {
        case .mac: return "Mac Calendar"
        case .google: return "Google"
        case .microsoft: return "Microsoft 365"
        }
    }
}

struct CalendarInfo: Identifiable, Hashable {
    /// "mac:<identifier>", or "google:<email>:<id>" and "microsoft:<email>:<id>".
    let id: String
    let title: String
    let colorHex: String
    let source: SourceKind
    /// Mac Calendar: the account's name in System Settings. Google and Microsoft: the signed-in email.
    let account: String
    /// A short note shown beside the name, like "iCloud" or "Subscribed".
    var note: String = ""
    /// Set on a Mac calendar whose account is also signed in directly: its events show once, from there.
    var duplicateOf: SourceKind? = nil

    var color: Color { Color(hex: colorHex) }
}

struct MeetingLink: Hashable {
    enum Service: String {
        case meet = "Google Meet", zoom = "Zoom", teams = "Teams", webex = "Webex"
    }
    let service: Service
    let url: URL
}

struct CalEvent: Identifiable, Hashable {
    let id: String
    var title: String
    var start: Date
    var end: Date
    var isAllDay: Bool
    var calendarID: String
    var location: String = ""
    var notes: String = ""
    var meeting: MeetingLink? = nil
    /// The iCalendar UID, the same in every app that has the event: used to show it once.
    var iCalUID: String? = nil
    /// Google and Microsoft: the event's page on the web.
    var webURL: URL? = nil
    /// Mac Calendar: the EventKit identifier, to open the event in Calendar.
    var ekID: String? = nil
    var isRecurring = false
    var source: SourceKind

    func isPast(_ now: Date) -> Bool { end <= now }
    func isLive(_ now: Date) -> Bool { !isAllDay && start <= now && end > now }

    /// Whether any part of the event falls on the day.
    func occurs(on day: Date, calendar: Calendar = .current) -> Bool {
        let dayStart = calendar.startOfDay(for: day)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return false }
        if start == end { return start >= dayStart && start < dayEnd }
        return start < dayEnd && end > dayStart
    }
}

/// An account signed in directly, without Mac Calendar.
struct RemoteAccount: Codable, Hashable, Identifiable {
    var kind: SourceKind
    var email: String
    var id: String { kind.rawValue + ":" + email.lowercased() }
}

extension Color {
    /// "#RRGGBB" or "RRGGBB". Anything else is grey.
    init(hex: String) {
        self.init(nsColor: NSColor(hex: hex) ?? .systemGray)
    }

    /// 0xRRGGBB with an alpha.
    init(rgb: UInt32, _ alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((rgb >> 16) & 0xFF) / 255,
                  green: Double((rgb >> 8) & 0xFF) / 255,
                  blue: Double(rgb & 0xFF) / 255,
                  opacity: alpha)
    }
}

extension NSColor {
    convenience init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                  blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    var hexString: String {
        guard let c = usingColorSpace(.sRGB) else { return "#8E8E93" }
        func h(_ v: CGFloat) -> String { String(format: "%02X", Int((max(0, min(1, v)) * 255).rounded())) }
        return "#" + h(c.redComponent) + h(c.greenComponent) + h(c.blueComponent)
    }
}
