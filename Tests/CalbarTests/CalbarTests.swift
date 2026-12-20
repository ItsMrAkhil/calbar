import XCTest
@testable import Calbar

final class MeetingLinkTests: XCTestCase {
    func testFindsEachService() {
        XCTAssertEqual(MeetingLinks.find(in: ["Join at https://meet.google.com/abc-defg-hij please"])?.service, .meet)
        XCTAssertEqual(MeetingLinks.find(in: ["https://us02web.zoom.us/j/123456789?pwd=abcDEF"])?.url.absoluteString,
                       "https://us02web.zoom.us/j/123456789?pwd=abcDEF")
        XCTAssertEqual(MeetingLinks.find(in: ["<a href=\"https://teams.microsoft.com/l/meetup-join/19%3ameeting_x%40thread.v2/0?context=%7b%7d\">Join</a>"])?.service, .teams)
        XCTAssertEqual(MeetingLinks.find(in: ["https://acme.webex.com/meet/sam"])?.service, .webex)
    }

    func testPrefersTheEarlierTextAndPosition() {
        let link = MeetingLinks.find(in: [nil, "Room 4", "Zoom https://zoom.us/j/1 or Meet https://meet.google.com/aaa-bbbb-ccc"])
        XCTAssertEqual(link?.service, .zoom)
        XCTAssertEqual(MeetingLinks.find(in: ["https://meet.google.com/aaa-bbbb-ccc", "https://zoom.us/j/1"])?.service, .meet)
    }

    func testCleansHTMLAndTrailingPunctuation() {
        let link = MeetingLinks.find(in: ["Call: https://zoom.us/j/99?pwd=x&amp;uname=y."])
        XCTAssertEqual(link?.url.absoluteString, "https://zoom.us/j/99?pwd=x&uname=y")
    }

    func testNoLink() {
        XCTAssertNil(MeetingLinks.find(in: ["Lunch at https://example.com", "", nil]))
    }
}

final class DedupeTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_797_000_000)

    private func event(_ id: String, cal: String, uid: String?, title: String = "Standup", offset: TimeInterval = 0, source: SourceKind) -> CalEvent {
        CalEvent(id: id, title: title, start: start.addingTimeInterval(offset), end: start.addingTimeInterval(offset + 900),
                 isAllDay: false, calendarID: cal, iCalUID: uid, source: source)
    }

    func testMarksMacCalendarsOfSignedInAccounts() {
        let mac = [CalendarInfo(id: "mac:1", title: "Work", colorHex: "#3B82F6", source: .mac, account: "Sam@Example.com"),
                   CalendarInfo(id: "mac:2", title: "Home", colorHex: "#F59E0B", source: .mac, account: "iCloud")]
        let marked = Dedupe.markDuplicateCalendars(mac, accounts: [RemoteAccount(kind: .google, email: "sam@example.com")])
        XCTAssertEqual(marked[0].duplicateOf, .google)
        XCTAssertNil(marked[1].duplicateOf)
    }

    func testDropsMacCopiesBySameCalendarUIDOrTitle() {
        let cals = ["mac:dup": CalendarInfo(id: "mac:dup", title: "Work", colorHex: "#000000", source: .mac, account: "a@b.c", duplicateOf: .google),
                    "mac:icloud": CalendarInfo(id: "mac:icloud", title: "Home", colorHex: "#000000", source: .mac, account: "iCloud")]
        let direct = [event("g1", cal: "google:x", uid: "uid-1@google.com", source: .google),
                      event("m1", cal: "microsoft:x", uid: nil, title: "Review", offset: 3600, source: .microsoft)]
        let mac = [
            event("a", cal: "mac:dup", uid: "other", title: "Other", offset: 7200, source: .mac),           // duplicate calendar
            event("b", cal: "mac:icloud", uid: "UID-1@google.com", title: "Renamed", source: .mac),         // same UID and start
            event("c", cal: "mac:icloud", uid: "x-exchange", title: "review", offset: 3600, source: .mac),  // same title and times
            event("d", cal: "mac:icloud", uid: "uid-1@google.com", offset: 86400, source: .mac),           // same UID, another day
            event("e", cal: "mac:icloud", uid: nil, title: "Dentist", offset: 600, source: .mac),
        ]
        let kept = Dedupe.macEventsToShow(mac, direct: direct, macCalendars: cals).map(\.id)
        XCTAssertEqual(kept, ["d", "e"])
    }
}

final class AllDayTests: XCTestCase {
    func testSameHolidayFromTwoCalendarsShowsOnce() {
        let day = Calendar.current.startOfDay(for: Date())
        let next = Calendar.current.date(byAdding: .day, value: 1, to: day)!
        func allDay(_ id: String, _ title: String, cal: String, on d: Date = day) -> CalEvent {
            CalEvent(id: id, title: title, start: d, end: Calendar.current.date(byAdding: .day, value: 1, to: d)!,
                     isAllDay: true, calendarID: cal, source: .mac)
        }
        let events = [allDay("a", "Hazarat Ali's Birthday", cal: "google"), allDay("b", "Hazarat Ali\u{2019}s  Birthday", cal: "subscribed"),
                      allDay("c", "Hazarat Ali's Birthday", cal: "google", on: next), allDay("d", "Christmas Eve", cal: "google")]
        XCTAssertEqual(Dedupe.collapseAllDay(events).map(\.id), ["a", "c", "d"])
    }
}

final class WeekNumberTests: XCTestCase {
    func testRowsStartingOnAnyDayUseTheirThursday() {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        XCTAssertEqual(isoWeek(f.date(from: "2026-12-20")!), 52) // a Sunday row: Thursday is 24 Dec
        XCTAssertEqual(isoWeek(f.date(from: "2026-12-21")!), 52) // a Monday row
        XCTAssertEqual(isoWeek(f.date(from: "2026-12-19")!), 52) // a Saturday row: Thursday is 24 Dec
        XCTAssertEqual(isoWeek(f.date(from: "2026-12-28")!), 53) // 2026 has 53 ISO weeks
    }
}

final class FormatTests: XCTestCase {
    func testDurations() {
        XCTAssertEqual(Fmt.duration(minutes: 12), "12 min")
        XCTAssertEqual(Fmt.duration(minutes: 60), "1 hr")
        XCTAssertEqual(Fmt.duration(minutes: 65), "1 hr 5 min")
        XCTAssertEqual(Fmt.shortDuration(minutes: 125), "2h 5m")
    }

    func testMenuBarCountdownAndModes() {
        let now = Calendar.current.date(bySettingHour: 9, minute: 48, second: 0, of: Date())!
        let next = CalEvent(id: "1", title: "Daily standup", start: now.addingTimeInterval(12 * 60), end: now.addingTimeInterval(27 * 60),
                            isAllDay: false, calendarID: "c", source: .google)
        var prefs = Prefs()
        var t = MenuBarText.make(prefs: prefs, now: now, live: nil, next: next, colorHex: { _ in "#3B82F6" })
        XCTAssertEqual(t.next, "Daily standup in 12m")
        XCTAssertEqual(t.nextColorHex, "#3B82F6")
        XCTAssertNotNil(t.date)

        prefs.countdownMinutes = 0
        t = MenuBarText.make(prefs: prefs, now: now, live: nil, next: next, colorHex: { _ in nil })
        XCTAssertEqual(t.next, "Daily standup " + Fmt.time(next.start))

        prefs.menuBar = .next
        t = MenuBarText.make(prefs: prefs, now: now, live: nil, next: nil, colorHex: { _ in nil })
        XCTAssertTrue(t.showIcon)
        XCTAssertNil(t.date)
    }

    func testLongTitlesAreShortened() {
        XCTAssertEqual(MenuBarText.short("Design review: calendar panel"), "Design review: cale…")
    }

    func testPrefsSurviveMissingKeys() throws {
        let p = try JSONDecoder().decode(Prefs.self, from: Data(#"{"look":"mono","density":"nonsense"}"#.utf8))
        XCTAssertEqual(p.look, .mono)
        XCTAssertEqual(p.density, .balanced)
        XCTAssertEqual(p.hotKey, .standard)
    }

    func testIDTokenEmail() {
        let payload = Data(#"{"email":"sam@example.com"}"#.utf8).base64URL
        XCTAssertEqual(OAuth.emailFromIDToken("x.\(payload).y"), "sam@example.com")
    }
}

final class UpdaterTests: XCTestCase {
    func testVersionsCompareByNumber() {
        XCTAssertTrue(Updater.isNewer("0.10.0", than: "0.9.1"))
        XCTAssertTrue(Updater.isNewer("v1.0", than: "0.9.9"))
        XCTAssertFalse(Updater.isNewer("0.2.0", than: "0.2"))
        XCTAssertFalse(Updater.isNewer("0.1.9", than: "0.2.0"))
        XCTAssertEqual(Updater.version(fromTag: "v0.3.1"), "0.3.1")
    }
}
