import Foundation

/// Made-up calendars and events around today, the same as the design's, for `--snapshot <folder> --demo`:
/// pictures with nobody's real events in them.
enum Demo {
    static let calendars: [CalendarInfo] = [
        CalendarInfo(id: "demo:work", title: "Work", colorHex: "#3B82F6", source: .google, account: "work account"),
        CalendarInfo(id: "demo:client", title: "Contoso", colorHex: "#8B5CF6", source: .microsoft, account: "Contoso"),
        CalendarInfo(id: "demo:personal", title: "Personal", colorHex: "#F59E0B", source: .mac, account: "iCloud"),
        CalendarInfo(id: "demo:family", title: "Family", colorHex: "#14B8A6", source: .mac, account: "iCloud"),
        CalendarInfo(id: "demo:hol", title: "Holidays", colorHex: "#94A3B8", source: .mac, account: "iCloud", note: "Subscribed"),
    ]

    /// "Now" for the pictures: 9:48 today.
    static var now: Date { Calendar.current.date(bySettingHour: 9, minute: 48, second: 0, of: Date())! }

    static func events() -> [CalEvent] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let meet = MeetingLink(service: .meet, url: URL(string: "https://meet.google.com/abc-defg-hij")!)
        let zoom = MeetingLink(service: .zoom, url: URL(string: "https://zoom.us/j/123456789")!)
        let teams = MeetingLink(service: .teams, url: URL(string: "https://teams.microsoft.com/l/meetup-join/demo")!)
        var out: [CalEvent] = []
        var n = 0
        func add(_ day: Int, _ start: String?, _ end: String?, _ title: String, _ calID: String, _ link: MeetingLink? = nil, _ place: String = "") {
            let base = cal.date(byAdding: .day, value: day, to: today)!
            func at(_ hm: String) -> Date {
                let p = hm.split(separator: ":").compactMap { Int($0) }
                return cal.date(bySettingHour: p[0], minute: p[1], second: 0, of: base)!
            }
            n += 1
            if let start, let end {
                out.append(CalEvent(id: "demo:\(n)", title: title, start: at(start), end: at(end), isAllDay: false,
                                    calendarID: "demo:" + calID, location: place, meeting: link, source: .google))
            } else {
                out.append(CalEvent(id: "demo:\(n)", title: title, start: base, end: cal.date(byAdding: .day, value: 1, to: base)!,
                                    isAllDay: true, calendarID: "demo:" + calID, source: .google))
            }
        }
        for d in -21...30 {
            let weekday = cal.component(.weekday, from: cal.date(byAdding: .day, value: d, to: today)!)
            if (2...6).contains(weekday) { add(d, "10:00", "10:15", "Daily standup", "work", meet) }
        }
        add(0, nil, nil, "Sam's birthday", "family")
        add(0, "08:30", "09:15", "Morning run", "personal", nil, "Cubbon Park")
        add(0, "11:30", "12:30", "Design review: calendar panel", "client", teams)
        add(0, "13:00", "14:00", "Lunch with Priya", "personal", nil, "Church Street")
        add(0, "15:00", "15:45", "Roadmap sync", "work", zoom)
        add(0, "18:30", "19:00", "Pick up the cake", "family", nil, "Bakery on 12th Main")
        add(1, "14:00", "15:00", "Contoso QBR", "client", teams)
        add(1, "17:00", "17:30", "Weekly wrap-up", "work", meet)
        add(2, "11:00", "11:45", "Haircut", "personal", nil, "Studio Cuts")
        add(2, "19:30", "22:00", "Dinner at Meera's", "family", nil, "Meera's place")
        add(3, "18:00", "18:30", "Call Mum", "family")
        add(4, "09:00", "09:30", "1:1 with Sam", "work", meet)
        add(4, "16:00", "17:00", "Hiring panel", "client", teams)
        add(5, "12:00", "13:00", "Year-end retro", "work", zoom)
        add(6, "17:40", "19:10", "Flight to Goa", "personal", nil, "Terminal 1")
        add(8, nil, nil, "Christmas Day", "hol")
        add(-3, "09:00", "09:30", "1:1 with Sam", "work", meet)
        add(-2, "16:00", "16:45", "Dentist", "personal", nil, "Smile Dental, 2nd floor")
        add(-1, "14:00", "15:00", "Contract review", "client", teams)
        add(-6, "13:00", "14:00", "Team lunch", "work", nil, "Rooftop cafeteria")
        add(-7, "18:00", "19:00", "Yoga", "personal", nil, "Studio 9")
        add(-9, "11:00", "11:30", "Vendor call", "client", teams)
        add(-13, "19:00", "21:00", "Movie night", "family", nil, "Home")
        add(14, nil, nil, "New Year's Eve", "hol")
        return out
    }
}
