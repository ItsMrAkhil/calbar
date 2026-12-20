import AppKit
import Combine
import EventKit
import ServiceManagement

/// Everything the menu bar, panel and windows show: settings, calendars and events from every source.
@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published var prefs: Prefs {
        didSet {
            guard prefs != oldValue else { return }
            if !isSnapshot { prefs.save() }
            if prefs.accounts != oldValue.accounts { rebuild() }
            else if prefs.hidden != oldValue.hidden { rebuild() }
            onPrefsChange?(oldValue)
        }
    }
    @Published private(set) var calendars: [CalendarInfo] = []
    /// Shown events in the loaded range: each once, hidden calendars left out, by start.
    @Published private(set) var events: [CalEvent] = []
    @Published private(set) var macAccess: MacCalendar.Access = .notAsked
    /// Accounts whose last refresh failed, with why.
    @Published private(set) var accountErrors: [String: String] = [:]
    @Published private(set) var signingIn: SourceKind?
    private var signInTask: Task<Void, Never>?
    @Published var now = Date()

    var onPrefsChange: ((Prefs) -> Void)?
    /// Set in snapshot mode, so pictures and tests don't touch the user's settings.
    var isSnapshot = false
    /// Showing made-up events: nothing loads over them.
    private var isDemo = false
    /// One number per account, raised by each fetch, so a slower older fetch can't overwrite a newer one.
    private var fetchGeneration: [String: Int] = [:]
    /// Accounts whose last fetch worked: only their Mac copies are hidden as duplicates.
    private var fetchedAccounts: Set<String> = []
    private var rebuildPending = false

    let mac = MacCalendar()
    private var macCalendars: [CalendarInfo] = []
    private var remoteCalendars: [String: [CalendarInfo]] = [:]
    private var remoteEvents: [String: [CalEvent]] = [:]
    private var remoteRange: DateInterval?
    private var lastRemoteFetch: Date?
    private var range: DateInterval
    private var timers: [Timer] = []
    private var observers: [NSObjectProtocol] = []

    private init() {
        prefs = Prefs.load()
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        range = DateInterval(start: cal.date(byAdding: .day, value: -45, to: today)!, end: cal.date(byAdding: .day, value: 75, to: today)!)
    }

    func start() {
        macAccess = mac.access
        rebuild()
        refreshRemote(force: true)
        observers.append(NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.scheduleRebuild() }
        })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.tick(); self?.refreshRemote(force: true) }
        })
        observers.append(NotificationCenter.default.addObserver(forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main) { [weak self] _ in
            // All-day events from Google and Microsoft are placed at local midnight when fetched: fetch again.
            Task { @MainActor in self?.rebuild(); self?.refreshRemote(force: true) }
        })
        // On the minute, for the menu bar's countdown.
        let wait = 60 - Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 60) + 0.2
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
            self?.tick()
            let t = Timer(timeInterval: 60, repeats: true) { _ in Task { @MainActor in self?.tick() } }
            RunLoop.main.add(t, forMode: .common)
            self?.timers.append(t)
        }
        let poll = Timer(timeInterval: 600, repeats: true) { [weak self] _ in Task { @MainActor in self?.refreshRemote(force: true) } }
        RunLoop.main.add(poll, forMode: .common)
        timers.append(poll)
    }

    private func tick() {
        let old = now
        now = Date()
        if !Calendar.current.isDate(old, inSameDayAs: now) {
            // A new day: keep the loaded range around today.
            ensureRange(around: now)
            rebuild()
        }
    }

    // MARK: Mac Calendar

    func requestMacAccess() {
        if mac.access == .denied {
            NSWorkspace.shared.open(MacCalendar.privacySettingsURL)
            return
        }
        mac.requestAccess { [weak self] _ in
            guard let self else { return }
            self.macAccess = self.mac.access
            self.rebuild()
        }
    }

    func recheckMacAccess() {
        let a = mac.access
        guard a != macAccess else { return }
        // Access turned on in System Settings: a store made before then can keep seeing nothing.
        if a == .granted { mac.resetStore() }
        macAccess = a
        rebuild()
    }

    // MARK: Accounts

    func signIn(_ kind: SourceKind) {
        guard let provider = OAuthProvider.forKind(kind), signingIn == nil else { return }
        guard provider.isConfigured else {
            let alert = NSAlert()
            alert.messageText = "\(kind.title) needs a client ID"
            alert.informativeText = "To sign in directly, Calbar needs its own OAuth client ID from \(kind == .google ? "Google Cloud" : "Microsoft Entra"). Add it to Config.local.env and build again: Config.example.env says how.\n\nUntil then, add the account in System Settings → Internet Accounts, and Calbar shows it through Mac Calendar."
            alert.addButton(withTitle: "OK")
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
            return
        }
        signingIn = kind
        signInTask = Task { @MainActor in
            defer { signingIn = nil; signInTask = nil }
            do {
                let (tokens, email) = try await OAuth.signIn(provider)
                let account = RemoteAccount(kind: kind, email: email)
                TokenStore.save(tokens, for: account)
                if !prefs.accounts.contains(where: { $0.id == account.id }) { prefs.accounts.append(account) }
                accountErrors[account.id] = nil
                refreshRemote(force: true)
                NSApp.activate(ignoringOtherApps: true)
            } catch {
                if case OAuthError.cancelled = error { return }
                if error is CancellationError { return }
                let alert = NSAlert()
                alert.messageText = "Couldn't sign in to \(kind.shortTitle)"
                alert.informativeText = error.localizedDescription
                NSApp.activate(ignoringOtherApps: true)
                alert.runModal()
            }
        }
    }

    /// Stops waiting for the browser: the user closed the tab, or changed their mind.
    func cancelSignIn() { signInTask?.cancel() }

    func signOut(_ account: RemoteAccount) {
        TokenStore.delete(for: account)
        prefs.accounts.removeAll { $0.id == account.id }
        fetchGeneration[account.id, default: 0] += 1
        fetchedAccounts.remove(account.id)
        remoteCalendars[account.id] = nil
        remoteEvents[account.id] = nil
        accountErrors[account.id] = nil
        rebuild()
    }

    func accounts(_ kind: SourceKind) -> [RemoteAccount] { prefs.accounts.filter { $0.kind == kind } }

    // MARK: Loading

    /// Loads at least the month around `day`, and keeps today's next two months.
    func ensureRange(around day: Date) {
        let cal = Calendar.current
        let first = cal.date(from: cal.dateComponents([.year, .month], from: day))!
        let want = DateInterval(start: cal.date(byAdding: .day, value: -14, to: first)!, end: cal.date(byAdding: .day, value: 56, to: first)!)
        let today = cal.startOfDay(for: now)
        let base = DateInterval(start: cal.date(byAdding: .day, value: -7, to: today)!, end: cal.date(byAdding: .day, value: 75, to: today)!)
        var next = DateInterval(start: min(want.start, base.start), end: max(want.end, base.end))
        // Far from today: load just that month and today's, instead of everything between.
        if next.duration > 400 * 86400 { next = want.start < base.start ? DateInterval(start: want.start, end: base.end) : DateInterval(start: base.start, end: want.end) }
        if next.start < range.start || next.end > range.end {
            range = DateInterval(start: min(range.start, next.start), end: max(range.end, next.end))
            if range.duration > 800 * 86400 { range = next }
            rebuild()
            refreshRemote(force: false)
        }
    }

    /// Many calendar changes arrive together: rebuild once for all of them.
    private func scheduleRebuild() {
        guard !rebuildPending else { return }
        rebuildPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.rebuildPending = false
            self?.rebuild()
        }
    }

    /// Mac events, merged with the latest direct events.
    func rebuild() {
        guard !isDemo else { return }
        macAccess = mac.access
        let working = prefs.accounts.filter { fetchedAccounts.contains($0.id) && accountErrors[$0.id] == nil }
        macCalendars = Dedupe.markDuplicateCalendars(mac.calendars(), accounts: working)
        let byID = Dictionary(macCalendars.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let liveAccounts = Set(prefs.accounts.map(\.id))
        let hidden = prefs.hidden
        // Hidden calendars are left out before matching, so they can't hide another calendar's copy.
        let direct = remoteEvents.filter { liveAccounts.contains($0.key) }.values.flatMap { $0 }
            .filter { !hidden.contains($0.calendarID) }
        let macEvents = Dedupe.macEventsToShow(mac.events(from: range.start, to: range.end), direct: direct, macCalendars: byID)
        let remote = prefs.accounts.flatMap { remoteCalendars[$0.id] ?? [] }
        calendars = remote + macCalendars
        let shown = (direct + macEvents.filter { !hidden.contains($0.calendarID) })
            .sorted { ($0.start, $0.isAllDay ? 0 : 1, $0.title) < ($1.start, $1.isAllDay ? 0 : 1, $1.title) }
        events = Dedupe.collapseAllDay(shown)
    }

    /// Fetches direct accounts' calendars and events. Without `force`, only when the range grew
    /// or the last fetch is over a few minutes old.
    func refreshRemote(force: Bool) {
        guard !prefs.accounts.isEmpty, !isDemo else { return }
        let fresh = lastRemoteFetch.map { Date().timeIntervalSince($0) < 180 } ?? false
        let covered = remoteRange.map { $0.start <= range.start && $0.end >= range.end } ?? false
        if !force && fresh && covered { return }
        let r = range
        lastRemoteFetch = Date()
        for account in prefs.accounts {
            fetchGeneration[account.id, default: 0] += 1
            let generation = fetchGeneration[account.id]
            Task { @MainActor in
                // Every calendar, hidden or not, so turning one back on in Settings shows it straight away.
                let result: Result<([CalendarInfo], [CalEvent], Int), Error>
                do {
                    let cals = try await RemoteCalendars.calendars(for: account)
                    let (evs, failed) = try await RemoteCalendars.events(for: account, calendars: cals, from: r.start, to: r.end)
                    result = .success((cals, evs, failed))
                } catch {
                    result = .failure(error)
                }
                // A newer fetch started, or the account was signed out, while this one ran.
                guard generation == fetchGeneration[account.id], prefs.accounts.contains(where: { $0.id == account.id }) else { return }
                switch result {
                case .success(let (cals, evs, failed)):
                    remoteCalendars[account.id] = cals
                    remoteEvents[account.id] = evs
                    fetchedAccounts.insert(account.id)
                    accountErrors[account.id] = failed > 0 ? "\(failed) \(failed == 1 ? "calendar" : "calendars") couldn't be loaded" : nil
                    remoteRange = r
                case .failure(let error):
                    accountErrors[account.id] = error.localizedDescription
                }
                rebuild()
            }
        }
    }

    // MARK: Queries

    func calendar(_ id: String) -> CalendarInfo? { calendars.first { $0.id == id } }

    func color(_ e: CalEvent) -> NSColor { NSColor(hex: calendar(e.calendarID)?.colorHex ?? "") ?? .systemGray }

    func events(on day: Date) -> [CalEvent] {
        let cal = Calendar.current
        return events.filter { $0.occurs(on: day, calendar: cal) }
    }

    /// The next timed event to start, within `days`.
    func nextEvent(within days: Int = 7) -> CalEvent? {
        let limit = now.addingTimeInterval(Double(days) * 86400)
        return events.first { !$0.isAllDay && $0.start > now && $0.start < limit }
    }

    /// The meeting under way that started last: in an all-day block, the meeting inside it.
    func liveEvent() -> CalEvent? { events.filter { $0.isLive(now) }.max { $0.start < $1.start } }

    /// What ↩ joins: a meeting under way, else the next one with a link today.
    func meetingToJoin() -> CalEvent? {
        if let live = events.filter({ $0.isLive(now) && $0.meeting != nil }).max(by: { $0.start < $1.start }) { return live }
        let endOfDay = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))!
        return events.first { !$0.isAllDay && $0.start > now && $0.start < endOfDay && $0.meeting != nil }
    }

    func search(_ query: String, days: Int = 60) -> [CalEvent] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return [] }
        let today = Calendar.current.startOfDay(for: now)
        let limit = today.addingTimeInterval(Double(days) * 86400)
        return events.filter { e in
            guard e.end > today, e.start < limit else { return false }
            let cal = calendar(e.calendarID)?.title ?? ""
            let hay = [e.title, e.location, cal, e.meeting?.service.rawValue ?? "", e.notes].joined(separator: " ").lowercased()
            return hay.contains(q)
        }
    }

    // MARK: Actions

    func join(_ e: CalEvent) {
        guard let link = e.meeting else { return }
        let url = (prefs.openInApps ? MeetingLinks.appURL(for: link) : nil) ?? link.url
        NSWorkspace.shared.open(url)
    }

    func openInCalendar(_ e: CalEvent) {
        if e.source == .mac, let url = MacCalendar.calendarURL(for: e) {
            NSWorkspace.shared.open(url)
        } else if let url = e.webURL {
            NSWorkspace.shared.open(url)
        } else {
            openCalendarApp()
        }
    }

    func openCalendarApp() {
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    // MARK: Open at login

    var opensAtLogin: Bool {
        get { [.enabled, .requiresApproval].contains(SMAppService.mainApp.status) }
        set {
            objectWillChange.send()
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Calbar: open at login: \(error.localizedDescription)")
            }
        }
    }

    /// Snapshot pictures with made-up events instead of the user's own.
    func loadDemo() {
        isSnapshot = true
        isDemo = true
        calendars = Demo.calendars
        events = Demo.events().sorted { ($0.start, $0.isAllDay ? 0 : 1, $0.title) < ($1.start, $1.isAllDay ? 0 : 1, $1.title) }
        now = Demo.now
        macAccess = .granted
    }
}
