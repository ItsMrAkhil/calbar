import AppKit

/// Finds Zoom, Google Meet, Teams and Webex links in an event's URL, location and notes.
enum MeetingLinks {
    private static let patterns: [(MeetingLink.Service, String)] = [
        (.meet, #"https://meet\.google\.com/[a-z]{3,4}-[a-z]{4}-[a-z]{3,4}(?:\?[^\s"'<>]*)?"#),
        (.zoom, #"https://(?:[a-z0-9-]+\.)*zoom\.(?:us|com)/(?:j|my|w|s)/[^\s"'<>]+"#),
        (.zoom, #"zoommtg://[^\s"'<>]+"#),
        (.teams, #"https://teams\.microsoft\.com/l/meetup-join/[^\s"'<>]+"#),
        (.teams, #"https://teams\.live\.com/meet/[^\s"'<>]+"#),
        (.webex, #"https://(?:[a-z0-9-]+\.)*webex\.com/(?:meet|join|[a-z0-9-]+/j\.php)[^\s"'<>]*"#),
    ]
    private static let rules: [(MeetingLink.Service, NSRegularExpression)] = patterns.map {
        ($0.0, try! NSRegularExpression(pattern: $0.1, options: [.caseInsensitive]))
    }

    /// The first meeting link in the texts, in order: the event's URL first, then location, then notes.
    static func find(in texts: [String?]) -> MeetingLink? {
        for text in texts.compactMap({ $0 }) where !text.isEmpty {
            var best: (range: NSRange, service: MeetingLink.Service)?
            let ns = text as NSString
            for (service, regex) in rules {
                guard let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { continue }
                if best == nil || m.range.location < best!.range.location { best = (m.range, service) }
            }
            if let best, let url = URL(string: clean(ns.substring(with: best.range))) {
                return MeetingLink(service: best.service, url: url)
            }
        }
        return nil
    }

    /// Notes often hold HTML: undo its escaping, and drop punctuation that ended a sentence.
    private static func clean(_ s: String) -> String {
        var s = s.replacingOccurrences(of: "&amp;", with: "&")
        while let last = s.last, ".,;:)]}>".contains(last) { s.removeLast() }
        return s
    }

    /// The same meeting as a link that opens the Zoom or Teams app, when that app is installed.
    static func appURL(for link: MeetingLink) -> URL? {
        let candidate: URL?
        switch link.service {
        case .zoom:
            guard let c = URLComponents(url: link.url, resolvingAgainstBaseURL: false), c.scheme?.lowercased() == "https" else {
                return nil
            }
            let parts = c.path.split(separator: "/")
            guard parts.count >= 2, parts[0] == "j" else { return nil }
            var out = URLComponents()
            out.scheme = "zoommtg"
            out.host = c.host
            out.path = "/join"
            var items = [URLQueryItem(name: "action", value: "join"), URLQueryItem(name: "confno", value: String(parts[1]))]
            if let pwd = c.queryItems?.first(where: { $0.name == "pwd" })?.value { items.append(URLQueryItem(name: "pwd", value: pwd)) }
            out.queryItems = items
            candidate = out.url
        case .teams:
            let s = link.url.absoluteString
            let prefix = "https://teams.microsoft.com"
            guard s.lowercased().hasPrefix(prefix) else { return nil }
            candidate = URL(string: "msteams:" + s.dropFirst(prefix.count))
        case .meet, .webex:
            candidate = nil
        }
        guard let candidate, NSWorkspace.shared.urlForApplication(toOpen: candidate) != nil else { return nil }
        return candidate
    }
}
