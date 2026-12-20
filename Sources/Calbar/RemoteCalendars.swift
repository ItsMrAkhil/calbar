import Foundation

/// Calendars and events straight from Google Calendar and Microsoft Graph.
enum RemoteCalendars {
    static func calendars(for account: RemoteAccount) async throws -> [CalendarInfo] {
        let token = try await TokenStore.accessToken(for: account)
        switch account.kind {
        case .google: return try await Google.calendars(account: account, token: token)
        case .microsoft: return try await Microsoft.calendars(account: account, token: token)
        case .mac: return []
        }
    }

    /// Events from each calendar, and how many calendars failed. One calendar that fails (deleted
    /// since the list was read, or shared as free/busy only) doesn't lose the others; signing out does.
    static func events(for account: RemoteAccount, calendars: [CalendarInfo], from: Date, to: Date) async throws -> ([CalEvent], Int) {
        let token = try await TokenStore.accessToken(for: account)
        var out: [CalEvent] = []
        var failed = 0
        for cal in calendars {
            do {
                switch account.kind {
                case .google: out += try await Google.events(calendar: cal, token: token, from: from, to: to)
                case .microsoft: out += try await Microsoft.events(calendar: cal, token: token, from: from, to: to)
                case .mac: break
                }
            } catch OAuthError.signedOut {
                throw OAuthError.signedOut
            } catch {
                failed += 1
                NSLog("Calbar: \(cal.title): \(error.localizedDescription)")
            }
        }
        return (out, failed)
    }

    /// The part of a CalendarInfo id after "<kind>:<email>:".
    static func remoteID(_ cal: CalendarInfo) -> String {
        let prefix = cal.source.rawValue + ":" + cal.account.lowercased() + ":"
        return cal.id.hasPrefix(prefix) ? String(cal.id.dropFirst(prefix.count)) : cal.id
    }

    static func get(_ url: URL, token: String, headers: [String: String] = [:]) async throws -> Data {
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        headers.forEach { req.setValue($0.value, forHTTPHeaderField: $0.key) }
        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw OAuthError.signedOut }
        guard (200..<300).contains(status) else { throw OAuthError.badResponse("The calendar server answered HTTP \(status).") }
        return data
    }

    static let isoFull: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func parseISO(_ s: String) -> Date? { iso.date(from: s) ?? isoFull.date(from: s) }

    /// A date with no time ("2026-12-17") as local midnight: all-day events belong to the user's day.
    static func localDay(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: String(s.prefix(10)))
    }
}

// MARK: - Google

enum Google {
    private struct CalendarList: Decodable {
        struct Item: Decodable {
            let id: String
            let summary: String?
            let summaryOverride: String?
            let backgroundColor: String?
            let accessRole: String?
            let primary: Bool?
            let selected: Bool?
        }
        let items: [Item]?
        let nextPageToken: String?
    }

    private struct Events: Decodable {
        struct When: Decodable { let date: String?; let dateTime: String? }
        struct Attendee: Decodable { let `self`: Bool?; let responseStatus: String? }
        struct Conference: Decodable {
            struct Entry: Decodable { let entryPointType: String?; let uri: String? }
            let entryPoints: [Entry]?
        }
        struct Item: Decodable {
            let id: String
            let iCalUID: String?
            let status: String?
            let summary: String?
            let location: String?
            let description: String?
            let htmlLink: String?
            let hangoutLink: String?
            let recurringEventId: String?
            let start: When?
            let end: When?
            let attendees: [Attendee]?
            let conferenceData: Conference?
        }
        let items: [Item]?
        let nextPageToken: String?
    }

    static func calendars(account: RemoteAccount, token: String) async throws -> [CalendarInfo] {
        var out: [CalendarInfo] = []
        var page: String?
        repeat {
            var c = URLComponents(string: "https://www.googleapis.com/calendar/v3/users/me/calendarList")!
            c.queryItems = [URLQueryItem(name: "maxResults", value: "250")] + (page.map { [URLQueryItem(name: "pageToken", value: $0)] } ?? [])
            let list = try JSONDecoder().decode(CalendarList.self, from: try await RemoteCalendars.get(c.url!, token: token))
            for item in list.items ?? [] {
                let name = item.summaryOverride ?? item.summary ?? "Calendar"
                let note = item.primary == true ? "" : item.accessRole == "reader" || item.accessRole == "freeBusyReader" ? "Shared" : ""
                out.append(CalendarInfo(id: "google:\(account.email.lowercased()):\(item.id)", title: item.primary == true ? name : name,
                                        colorHex: item.backgroundColor ?? "#3B82F6", source: .google, account: account.email, note: note))
            }
            page = list.nextPageToken
        } while page != nil
        return out
    }

    static func events(calendar cal: CalendarInfo, token: String, from: Date, to: Date) async throws -> [CalEvent] {
        var out: [CalEvent] = []
        var page: String?
        let calID = RemoteCalendars.remoteID(cal)
        guard let escaped = calID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/@#"))) else { return [] }
        repeat {
            var c = URLComponents(string: "https://www.googleapis.com/calendar/v3/calendars/\(escaped)/events")!
            c.queryItems = [
                URLQueryItem(name: "timeMin", value: RemoteCalendars.iso.string(from: from)),
                URLQueryItem(name: "timeMax", value: RemoteCalendars.iso.string(from: to)),
                URLQueryItem(name: "singleEvents", value: "true"),
                URLQueryItem(name: "orderBy", value: "startTime"),
                URLQueryItem(name: "maxResults", value: "2500"),
            ] + (page.map { [URLQueryItem(name: "pageToken", value: $0)] } ?? [])
            let events = try JSONDecoder().decode(Events.self, from: try await RemoteCalendars.get(c.url!, token: token))
            for e in events.items ?? [] {
                if e.status == "cancelled" { continue }
                if e.attendees?.first(where: { $0.`self` == true })?.responseStatus == "declined" { continue }
                guard let (start, allDay) = when(e.start), let (end, _) = when(e.end) else { continue }
                let video = e.conferenceData?.entryPoints?.first { $0.entryPointType == "video" }?.uri
                out.append(CalEvent(
                    id: "\(cal.id):\(e.id)", title: e.summary?.isEmpty == false ? e.summary! : "Untitled",
                    start: start, end: end, isAllDay: allDay, calendarID: cal.id,
                    location: e.location ?? "", notes: stripHTML(e.description ?? ""),
                    meeting: MeetingLinks.find(in: [video, e.hangoutLink, e.location, e.description]),
                    iCalUID: e.iCalUID, webURL: e.htmlLink.flatMap(URL.init(string:)),
                    isRecurring: e.recurringEventId != nil, source: .google))
            }
            page = events.nextPageToken
        } while page != nil
        return out
    }

    private static func when(_ w: Events.When?) -> (Date, Bool)? {
        if let dt = w?.dateTime, let d = RemoteCalendars.parseISO(dt) { return (d, false) }
        if let day = w?.date, let d = RemoteCalendars.localDay(day) { return (d, true) }
        return nil
    }
}

// MARK: - Microsoft

enum Microsoft {
    private struct Calendars: Decodable {
        struct Item: Decodable {
            let id: String
            let name: String?
            let hexColor: String?
            let color: String?
            let canEdit: Bool?
            let isDefaultCalendar: Bool?
        }
        let value: [Item]
        let nextLink: String?
        enum CodingKeys: String, CodingKey { case value, nextLink = "@odata.nextLink" }
    }

    private struct Events: Decodable {
        struct When: Decodable { let dateTime: String; let timeZone: String? }
        struct Location: Decodable { let displayName: String? }
        struct Online: Decodable { let joinUrl: String? }
        struct Response: Decodable { let response: String? }
        struct Item: Decodable {
            let id: String
            let iCalUId: String?
            let subject: String?
            let bodyPreview: String?
            let isAllDay: Bool?
            let isCancelled: Bool?
            let start: When
            let end: When
            let location: Location?
            let onlineMeeting: Online?
            let webLink: String?
            let type: String?
            let responseStatus: Response?
        }
        let value: [Item]
        let nextLink: String?
        enum CodingKeys: String, CodingKey { case value, nextLink = "@odata.nextLink" }
    }

    /// Outlook's named calendar colours, for calendars with no hexColor.
    private static let named: [String: String] = [
        "lightBlue": "#3B82F6", "lightGreen": "#22C55E", "lightOrange": "#F97316", "lightGray": "#94A3B8",
        "lightYellow": "#EAB308", "lightTeal": "#14B8A6", "lightPink": "#EC4899", "lightBrown": "#A16207",
        "lightRed": "#EF4444", "maxColor": "#8B5CF6", "auto": "#8B5CF6",
    ]

    static func calendars(account: RemoteAccount, token: String) async throws -> [CalendarInfo] {
        var out: [CalendarInfo] = []
        var next: URL? = URL(string: "https://graph.microsoft.com/v1.0/me/calendars?$top=100")
        while let url = next {
            let list = try JSONDecoder().decode(Calendars.self, from: try await RemoteCalendars.get(url, token: token))
            for item in list.value {
                let hex = item.hexColor.flatMap { $0.isEmpty ? nil : $0 } ?? named[item.color ?? ""] ?? "#8B5CF6"
                out.append(CalendarInfo(id: "microsoft:\(account.email.lowercased()):\(item.id)", title: item.name ?? "Calendar",
                                        colorHex: hex, source: .microsoft, account: account.email,
                                        note: item.canEdit == false ? "Shared" : ""))
            }
            next = list.nextLink.flatMap(URL.init(string:))
        }
        return out
    }

    static func events(calendar cal: CalendarInfo, token: String, from: Date, to: Date) async throws -> [CalEvent] {
        var out: [CalEvent] = []
        let calID = RemoteCalendars.remoteID(cal)
        guard let escaped = calID.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_.="))) else { return [] }
        var c = URLComponents(string: "https://graph.microsoft.com/v1.0/me/calendars/\(escaped)/calendarView")!
        c.queryItems = [
            URLQueryItem(name: "startDateTime", value: RemoteCalendars.iso.string(from: from)),
            URLQueryItem(name: "endDateTime", value: RemoteCalendars.iso.string(from: to)),
            URLQueryItem(name: "$top", value: "500"),
            URLQueryItem(name: "$select", value: "id,iCalUId,subject,bodyPreview,isAllDay,isCancelled,start,end,location,onlineMeeting,webLink,type,responseStatus"),
        ]
        var next: URL? = c.url
        while let url = next {
            let data = try await RemoteCalendars.get(url, token: token, headers: ["Prefer": "outlook.timezone=\"UTC\""])
            let page = try JSONDecoder().decode(Events.self, from: data)
            for e in page.value {
                if e.isCancelled == true || e.responseStatus?.response == "declined" { continue }
                let allDay = e.isAllDay == true
                guard let start = date(e.start.dateTime, allDay: allDay), let end = date(e.end.dateTime, allDay: allDay) else { continue }
                let location = e.location?.displayName ?? ""
                out.append(CalEvent(
                    id: "\(cal.id):\(e.id)", title: e.subject?.isEmpty == false ? e.subject! : "Untitled",
                    start: start, end: end, isAllDay: allDay, calendarID: cal.id,
                    location: location, notes: e.bodyPreview ?? "",
                    meeting: MeetingLinks.find(in: [e.onlineMeeting?.joinUrl, location, e.bodyPreview]),
                    iCalUID: e.iCalUId, webURL: e.webLink.flatMap(URL.init(string:)),
                    isRecurring: e.type == "occurrence", source: .microsoft))
            }
            next = page.nextLink.flatMap(URL.init(string:))
        }
        return out
    }

    /// Graph sends "2026-12-17T10:00:00.0000000" in the zone asked for (UTC). All-day events are
    /// midnight to midnight: those are the user's own days, so local midnight.
    private static func date(_ s: String, allDay: Bool) -> Date? {
        if allDay { return RemoteCalendars.localDay(s) }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.date(from: String(s.prefix(19)))
    }
}

/// Google descriptions are often HTML: keep the words for search, drop the tags.
func stripHTML(_ s: String) -> String {
    guard s.contains("<") else { return s }
    var out = s.replacingOccurrences(of: "<br>", with: "\n").replacingOccurrences(of: "<br/>", with: "\n")
    out = out.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
    return out.replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&nbsp;", with: " ")
}
