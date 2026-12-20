import AppKit
import Carbon.HIToolbox
import SwiftUI

enum SettingsTab: String, CaseIterable {
    case general, calendars, shortcuts

    var title: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .calendars: return "calendar"
        case .shortcuts: return "keyboard"
        }
    }
}

@MainActor
final class SettingsState: ObservableObject {
    @Published var tab: SettingsTab = .general
    @Published var recording = false
    @Published var hotKeyProblem: String?
    private var monitor: Any?

    /// Waits for the next shortcut typed. Esc cancels.
    func startRecording() {
        guard !recording else { return }
        recording = true
        hotKeyProblem = nil
        HotKey.unregister()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self else { return e }
            if Int(e.keyCode) == kVK_Escape { self.stopRecording(); return nil }
            // ⌘W and ⌘Q keep closing the window and quitting.
            let flags = e.modifierFlags.intersection([.command, .option, .control, .shift])
            if flags == .command, ["w", "q"].contains(e.charactersIgnoringModifiers?.lowercased() ?? "") { return e }
            guard let spec = HotKey.spec(from: e) else { NSSound.beep(); return nil }
            guard HotKey.register(spec, action: { PanelController.shared.toggle() }) else {
                HotKey.unregister()
                self.hotKeyProblem = "\(spec.display) is used by another app. Try another."
                NSSound.beep()
                return nil
            }
            Store.shared.prefs.hotKey = spec
            self.stopRecording()
            return nil
        }
    }

    func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
        HotKey.register(Store.shared.prefs.hotKey) { PanelController.shared.toggle() }
    }
}

@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    static let shared = SettingsWindow()
    static let size = NSSize(width: 940, height: 640)
    /// Two equal columns between the page insets.
    static let columnWidth = (size.width - 2 * PageInset.side - 16) / 2

    let state = SettingsState()
    private var window: NSWindow?

    func show(tab: SettingsTab? = nil) {
        if let tab { state.tab = tab }
        if window == nil {
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: Self.size),
                             styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.title = "Calbar Settings"
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.contentView = NSHostingView(rootView: SettingsView(state: state, store: Store.shared))
            w.center()
            w.setFrameAutosaveName("CalbarSettings")
            window = w
        }
        Store.shared.recheckMacAccess()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        if state.recording { state.stopRecording() }
    }

    func windowDidBecomeKey(_ notification: Notification) { Store.shared.recheckMacAccess() }
}

struct SettingsView: View {
    @ObservedObject var state: SettingsState
    @ObservedObject var store: Store

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                WindowDragArea()
                tabs.fixedSize()
                WindowDragArea()
            }
            .frame(height: 52)
            .background(T.topBar)
            .hairline(.bottom, T.topBorder)
            .zIndex(1)
            Group {
                switch state.tab {
                case .general: GeneralPage(store: store)
                case .calendars: CalendarsPage(store: store)
                case .shortcuts: ShortcutsPage(store: store, state: state)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .font(.system(size: 13))
        .foregroundStyle(T.text)
        .frame(width: SettingsWindow.size.width, height: SettingsWindow.size.height)
        .background(T.window)
        .ignoresSafeArea()
    }

    private var tabs: some View {
        HStack(spacing: 2) {
            ForEach(SettingsTab.allCases, id: \.self) { tab in
                let on = state.tab == tab
                Button { state.tab = tab } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.symbol).font(.system(size: 13, weight: .regular)).frame(width: 16, height: 16)
                            .foregroundStyle(on ? T.link : T.tabText)
                        Text(tab.title).font(.system(size: 13, weight: on ? .semibold : .medium))
                            .foregroundStyle(on ? T.text : T.tabText)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(on ? T.segOn : Color.clear)
                            .shadow(color: .black.opacity(on ? 0.12 : 0), radius: 1, y: 0.5)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(T.segBg))
    }
}

// MARK: - General

struct GeneralPage: View {
    @ObservedObject var store: Store
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                PageTitle(title: "General")
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 16) { lookSection; panelSection }.frame(width: SettingsWindow.columnWidth)
                    VStack(spacing: 16) { menuBarSection; appSection }.frame(width: SettingsWindow.columnWidth)
                }
            }
            .pageInsets()
        }
    }

    private var thumbDark: Bool {
        switch store.prefs.appearance {
        case .dark: return true
        case .light: return false
        case .system: return scheme == .dark
        }
    }

    private var lookSection: some View {
        SectionBox(title: "Look") {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Style")
                    Text("Glass is the default").note(11)
                }
                StylePicker(selection: $store.prefs.look, dark: thumbDark)
            }
            .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 12)
            .hairline(.top)
            SettingRow(title: "Appearance") {
                Seg(options: Appearance.allCases.map { ($0, $0.title) }, value: $store.prefs.appearance)
            }
        }
    }

    private var panelSection: some View {
        SectionBox(title: "Panel") {
            SettingRow(title: "Layout") {
                PopupPill(label: store.prefs.layout.title, choices: PanelLayout.allCases.map { l in
                    MenuChoice(title: l.title, checked: store.prefs.layout == l) { store.prefs.layout = l }
                })
            }
            SettingRow(title: "Density", detail: "Compact fits more events") {
                Seg(options: Density.allCases.map { ($0, $0.title) }, value: $store.prefs.density)
            }
            SettingRow(title: "Week starts on") {
                let days = [(2, "Monday"), (1, "Sunday"), (7, "Saturday")]
                PopupPill(label: days.first { $0.0 == store.prefs.weekStart }?.1 ?? "Monday", choices: days.map { d in
                    MenuChoice(title: d.1, checked: store.prefs.weekStart == d.0) { store.prefs.weekStart = d.0 }
                })
            }
            SettingRow(title: "Show week numbers") { LDSwitch(isOn: $store.prefs.weekNumbers, label: "Show week numbers") }
        }
    }

    private var menuBarSection: some View {
        SectionBox(title: "Menu bar") {
            MenuBarPreview(store: store)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .hairline(.top)
            SettingRow(title: "Show") {
                PopupPill(label: store.prefs.menuBar.title, choices: MenuBarMode.allCases.map { m in
                    MenuChoice(title: m.title, checked: store.prefs.menuBar == m) { store.prefs.menuBar = m }
                })
            }
            SettingRow(title: "Date format") {
                PopupPill(label: Fmt.date(store.now, store.prefs.dateStyle), choices: DateStyle.allCases.map { d in
                    MenuChoice(title: Fmt.date(store.now, d), checked: store.prefs.dateStyle == d) { store.prefs.dateStyle = d }
                })
            }
            SettingRow(title: "Count down to the next event", detail: "Shows “in 12m” in the menu bar") {
                let options = [(15, "15 minutes before"), (30, "30 minutes before"), (60, "An hour before"), (-1, "Always"), (0, "Never")]
                PopupPill(label: options.first { $0.0 == store.prefs.countdownMinutes }?.1 ?? "30 minutes before", choices: options.map { o in
                    MenuChoice(title: o.1, checked: store.prefs.countdownMinutes == o.0) { store.prefs.countdownMinutes = o.0 }
                })
            }
        }
    }

    private var updateDetail: String {
        let current = Updater.currentVersion
        if let update = store.availableUpdate { return "\(update.version) is available. You have \(current)" }
        if store.prefs.latestRelease != nil { return "You have \(current), the latest" }
        return "You have \(current)"
    }

    private var appSection: some View {
        SectionBox(title: "App") {
            SettingRow(title: "Open at login") {
                LDSwitch(isOn: Binding(get: { store.opensAtLogin }, set: { store.opensAtLogin = $0 }), label: "Open at login")
            }
            SettingRow(title: "Open the panel from anywhere", detail: "Change it in Shortcuts") {
                KeyCap(text: store.prefs.hotKey.display)
            }
            SettingRow(title: "Check for updates", detail: updateDetail) {
                if let update = store.availableUpdate {
                    PlainButton(title: "Install…", primary: true) { Updater.shared.check() }
                        .help("Downloads \(update.version), then relaunches Calbar")
                } else {
                    PlainButton(title: "Check Now") { Updater.shared.check() }
                }
                LDSwitch(isOn: $store.prefs.checkForUpdates, label: "Check for updates").help("Check once a day")
            }
            SettingRow(title: "Link Director", detail: "Every link, in the right browser. From the maker of Calbar") {
                PlainButton(title: "Learn More…") { NSWorkspace.shared.open(URL(string: "https://itsmrakhil.github.io/link-director/")!) }
                    .help("Opens Link Director's website")
            }
        }
    }
}

/// The menu bar item as it looks now, beside a clock.
struct MenuBarPreview: View {
    @ObservedObject var store: Store

    var body: some View {
        let t = MenuBarText.make(prefs: store.prefs, now: store.now, live: store.liveEvent(), next: store.nextEvent(within: 1),
                                 colorHex: { store.calendar($0.calendarID)?.colorHex })
        HStack(spacing: 12) {
            Text("···").foregroundStyle(T.muted).accessibilityHidden(true)
            HStack(spacing: 6) {
                if t.showIcon { Image(nsImage: StatusBar.icon(day: Calendar.current.component(.day, from: store.now))) }
                if let date = t.date { Text(date) }
                if t.date != nil && t.next != nil { Text("·").opacity(0.5) }
                if let next = t.next {
                    if let hex = t.nextColorHex { Circle().fill(Color(hex: hex)).frame(width: 7, height: 7) }
                    Text(next)
                }
            }
            .font(.system(size: 13, weight: .medium).monospacedDigit())
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5).fill(T.previewItem))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            Text(Fmt.time(store.now)).monospacedDigit()
        }
        .padding(.horizontal, 12).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 8).fill(T.codeBg))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Menu bar preview: " + t.accessibility)
    }
}

/// Three tiles, Glass, Paper and Mono, each a small picture of the panel.
struct StylePicker: View {
    @Binding var selection: PanelLook
    let dark: Bool

    var body: some View {
        HStack(spacing: 10) {
            ForEach(PanelLook.allCases, id: \.self) { look in
                let on = selection == look
                Button { selection = look } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        StyleThumb(look: look, dark: dark)
                        HStack(spacing: 6) {
                            Text(look.title).font(.system(size: 12, weight: .medium)).fixedSize()
                            if look == .glass {
                                Text("Default").font(.system(size: 10, weight: .semibold)).foregroundStyle(T.link).fixedSize()
                            }
                        }
                        .padding(.horizontal, 2)
                    }
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? T.linkBg : Color.clear))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(on ? T.accent : T.box, lineWidth: 1.5))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .accessibilityLabel(look.title + (look == .glass ? ", the default" : ""))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

struct StyleThumb: View {
    let look: PanelLook
    let dark: Bool

    var body: some View {
        let s = PanelStyle.make(look, dark: dark)
        let marks: [Color] = [Color(rgb: 0x3B82F6), Color(rgb: 0x8B5CF6), Color(rgb: 0xF59E0B), Color(rgb: 0x14B8A6)]
        HStack(spacing: 5) {
            VStack(alignment: .leading, spacing: 4) {
                Text(look == .mono ? "DEC 2026" : "December")
                    .font(.system(size: look == .paper ? 9.5 : 7.5, weight: look == .glass ? .semibold : .medium, design: s.display))
                    .foregroundStyle(s.fg).lineLimit(1).fixedSize()
                VStack(spacing: 3) {
                    ForEach(0..<4, id: \.self) { r in
                        HStack(spacing: 3) {
                            ForEach(0..<6, id: \.self) { c in
                                if r == 2 && c == 3 {
                                    Group {
                                        if let rad = s.cellRadius { RoundedRectangle(cornerRadius: rad).fill(s.accent) } else { Circle().fill(s.accent) }
                                    }
                                    .frame(width: 5, height: 5)
                                } else {
                                    Circle().fill(s.muted.opacity(0.6)).frame(width: 2, height: 2).frame(width: 5, height: 5)
                                }
                            }
                        }
                    }
                }
            }
            .fixedSize()
            Rectangle().fill(s.line).frame(width: 1)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(0..<4, id: \.self) { i in
                    HStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: s.markRadius / 2).fill(marks[i])
                            .frame(width: s.mark.width > 4 ? 4 : 2, height: s.mark.width > 4 ? 4 : 8)
                        Capsule().fill(s.muted.opacity(0.7)).frame(minWidth: 8, maxWidth: i == 1 ? 14 : 24).frame(height: 2)
                        if i == 1 {
                            RoundedRectangle(cornerRadius: min(s.joinRadius, 4)).fill(s.joinBg)
                                .overlay(RoundedRectangle(cornerRadius: min(s.joinRadius, 4)).strokeBorder(s.joinBorder, lineWidth: 1))
                                .frame(width: 13, height: 6)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(7)
        .frame(height: 66)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: max(3, s.radius / 2.5), style: .continuous).fill(s.panelSolid))
        .overlay(RoundedRectangle(cornerRadius: max(3, s.radius / 2.5), style: .continuous).strokeBorder(s.border, lineWidth: 1))
        .accessibilityHidden(true)
    }
}

// MARK: - Calendars

struct CalendarsPage: View {
    @ObservedObject var store: Store

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                PageTitle(title: "Calendars")
                banner
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 16) {
                        accountsSection
                        SectionBox(title: "Meeting links") {
                            SettingRow(title: "Open Zoom and Teams links in their apps", detail: "Join works for Google Meet, Zoom, Teams and Webex") {
                                LDSwitch(isOn: $store.prefs.openInApps, label: "Open Zoom and Teams links in their apps")
                            }
                        }
                        InfoBox(text: "When a calendar reaches Calbar twice, through Mac Calendar and a direct sign-in, each event shows once. Calbar keeps the direct copy, which has the meeting link and your reply.")
                    }
                    .frame(width: SettingsWindow.columnWidth)
                    VStack(spacing: 16) { calendarGroups }.frame(width: SettingsWindow.columnWidth)
                }
            }
            .pageInsets()
        }
    }

    private var connectedCount: Int { (store.macAccess == .granted ? 1 : 0) + store.prefs.accounts.count }

    @ViewBuilder private var banner: some View {
        let n = connectedCount
        Banner(ok: n > 0,
               title: n == 0 ? "Nothing connected yet." : n == 1 ? "1 account connected." : "\(n) accounts connected.",
               detail: n == 0 ? " Allow Mac Calendar or sign in below." : " Calendars that arrive twice are shown once.") {
            PopupPill(label: "Add Account…", choices: [
                MenuChoice(title: "Google Account…") { store.signIn(.google) },
                MenuChoice(title: "Microsoft Account…") { store.signIn(.microsoft) },
            ])
        }
    }

    private var accountsSection: some View {
        SectionBox(title: "Accounts") {
            accountRow(kind: .mac, title: "Mac Calendar", status: macStatus, ok: store.macAccess == .granted,
                       button: store.macAccess == .notAsked ? "Allow Access…" : "Privacy Settings…") {
                if store.macAccess == .notAsked { store.requestMacAccess() } else { NSWorkspace.shared.open(MacCalendar.privacySettingsURL) }
            }
            ForEach([SourceKind.google, .microsoft], id: \.self) { kind in
                let accounts = store.accounts(kind)
                if accounts.isEmpty {
                    accountRow(kind: kind, title: kind.title, status: store.signingIn == kind ? "Waiting for the browser…" : "Not connected",
                               ok: false, button: store.signingIn == kind ? "Cancel" : "Sign In…") {
                        if store.signingIn == kind { store.cancelSignIn() } else { store.signIn(kind) }
                    }
                } else {
                    ForEach(accounts) { a in
                        let error = store.accountErrors[a.id]
                        accountRow(kind: kind, title: kind.title, status: error ?? "Signed in · \(a.email)", ok: error == nil,
                                   warn: error != nil, button: "Sign Out") { store.signOut(a) }
                    }
                }
            }
        }
    }

    private var macStatus: String {
        switch store.macAccess {
        case .granted:
            let n = store.calendars.filter { $0.source == .mac }.count
            return "Access allowed · \(n) \(n == 1 ? "calendar" : "calendars")"
        case .denied: return "Access is off in System Settings"
        case .notAsked: return "Not allowed yet"
        }
    }

    private func accountRow(kind: SourceKind, title: String, status: String, ok: Bool, warn: Bool = false,
                            button: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            SourceIcon(kind: kind)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold)
                Text(status).font(.system(size: 11)).foregroundStyle(warn ? T.warnText : ok ? T.okText : T.secondary).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            PlainButton(title: button, disabled: store.signingIn != nil && store.signingIn != kind && kind != .mac, action: action)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(minHeight: 52)
        .hairline(.top)
    }

    @ViewBuilder private var calendarGroups: some View {
        ForEach(store.prefs.accounts) { a in
            let cals = store.calendars.filter { $0.source == a.kind && $0.account.lowercased() == a.email.lowercased() }
            if !cals.isEmpty {
                SectionBox(title: a.kind.shortTitle, detail: a.email) {
                    ForEach(cals) { calendarRow($0) }
                }
            }
        }
        let macGroups = Dictionary(grouping: store.calendars.filter { $0.source == .mac }, by: \.account)
        ForEach(macGroups.keys.sorted(), id: \.self) { account in
            SectionBox(title: "Mac Calendar", detail: account.isEmpty ? nil : account) {
                ForEach(macGroups[account] ?? []) { calendarRow($0) }
            }
        }
    }

    @ViewBuilder private func calendarRow(_ cal: CalendarInfo) -> some View {
        if let from = cal.duplicateOf {
            HStack(spacing: 10) {
                Image(systemName: "link").font(.system(size: 11)).frame(width: 14)
                Circle().fill(cal.color.opacity(0.55)).frame(width: 10, height: 10)
                Text(cal.title).lineLimit(1)
                Spacer(minLength: 8)
                Text("Shown once, from \(from.shortTitle)").font(.system(size: 11, weight: .medium)).foregroundStyle(T.link).lineLimit(1)
            }
            .foregroundStyle(T.muted)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .frame(minHeight: 36)
            .hairline(.top)
            .accessibilityElement(children: .combine)
        } else {
            let on = !store.prefs.hidden.contains(cal.id)
            HStack(spacing: 10) {
                Toggle("", isOn: Binding(get: { on }, set: { show in
                    if show { store.prefs.hidden.remove(cal.id) } else { store.prefs.hidden.insert(cal.id) }
                }))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .accessibilityLabel("Show \(cal.title)")
                Circle().fill(cal.color).frame(width: 10, height: 10).accessibilityHidden(true)
                Text(cal.title).lineLimit(1)
                Spacer(minLength: 8)
                if !cal.note.isEmpty && cal.note != cal.account {
                    Text(cal.note).font(.system(size: 11)).foregroundStyle(T.secondary).lineLimit(1)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .frame(minHeight: 36)
            .hairline(.top)
        }
    }
}

struct SourceIcon: View {
    let kind: SourceKind
    var size: CGFloat = 28

    var body: some View {
        let (symbol, tint, ink): (String, Color, Color) = {
            switch kind {
            case .mac: return ("calendar", T.c(0xFEE2E2, 0x3A1D1D), T.c(0xB91C1C, 0xF87171))
            case .google: return ("globe", T.c(0xDBEAFE, 0x1C2A44), T.c(0x1D4ED8, 0x7FA6FF))
            case .microsoft: return ("briefcase", T.c(0xEDE9FE, 0x2A2342), T.c(0x6D28D9, 0xB69CFF))
            }
        }()
        Image(systemName: symbol).font(.system(size: size * 0.5, weight: .medium)).foregroundStyle(ink)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size / 4, style: .continuous).fill(tint))
            .accessibilityHidden(true)
    }
}

// MARK: - Shortcuts

struct ShortcutsPage: View {
    @ObservedObject var store: Store
    @ObservedObject var state: SettingsState

    private let keys: [(String, [String])] = [
        ("Move a day", ["←", "→"]), ("Move a week", ["↑", "↓"]), ("Join the next meeting", ["↩"]), ("Go to today", ["⌘T"]),
        ("Open in Calendar", ["⌘O"]), ("Search", ["Just type"]), ("Clear search, then close", ["esc"]), ("Settings", ["⌘,"]),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageTitle(title: "Shortcuts")
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 16) {
                    SectionBox(title: "Anywhere") {
                        SettingRow(title: "Open and close the panel", detail: state.hotKeyProblem ?? "Works from any app") {
                            HStack(spacing: 8) {
                                KeyCap(text: state.recording ? "Type a shortcut" : store.prefs.hotKey.display,
                                       color: state.recording ? T.link : T.text)
                                PlainButton(title: state.recording ? "Cancel" : "Change…") {
                                    if state.recording { state.stopRecording() } else { state.startRecording() }
                                }
                            }
                        }
                    }
                    InfoBox(text: "In the panel, letters always go to search. The other shortcuts use arrows, Return, Esc or Command, so they never get in the way of typing.")
                }
                .frame(width: SettingsWindow.columnWidth)
                SectionBox(title: "In the panel") {
                    ForEach(keys, id: \.0) { k in
                        HStack {
                            Text(k.0)
                            Spacer()
                            HStack(spacing: 4) { ForEach(k.1, id: \.self) { KeyCap(text: $0) } }
                        }
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .frame(minHeight: 40)
                        .hairline(.top)
                        .accessibilityElement(children: .combine)
                    }
                }
                .frame(width: SettingsWindow.columnWidth)
            }
            Spacer(minLength: 0)
        }
        .pageInsets()
    }
}
