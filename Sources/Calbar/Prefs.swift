import Carbon.HIToolbox
import Foundation

enum PanelLook: String, Codable, CaseIterable {
    case glass, paper, mono
    var title: String { rawValue.capitalized }
}

enum Appearance: String, Codable, CaseIterable {
    case light, dark, system
    var title: String { rawValue.capitalized }
}

enum PanelLayout: String, Codable, CaseIterable {
    case side, stacked, agenda
    var title: String {
        switch self {
        case .side: return "Side by side"
        case .stacked: return "Month above agenda"
        case .agenda: return "Agenda first"
        }
    }
}

enum Density: String, Codable, CaseIterable {
    case compact, balanced, airy
    var title: String { rawValue.capitalized }
}

enum MenuBarMode: String, Codable, CaseIterable {
    case dateNext, date, next, icon
    var title: String {
        switch self {
        case .dateNext: return "Date and next event"
        case .date: return "Date"
        case .next: return "Next event"
        case .icon: return "Icon"
        }
    }
}

enum DateStyle: String, Codable, CaseIterable {
    case weekdayDay, dayMonth, full, numeric
    /// A DateFormatter template, laid out for the user's region.
    var template: String {
        switch self {
        case .weekdayDay: return "EEEd"
        case .dayMonth: return "dMMM"
        case .full: return "EEEdMMM"
        case .numeric: return "dM"
        }
    }
}

/// The key that opens the panel from any app.
struct HotKeySpec: Codable, Equatable {
    var keyCode: UInt32
    /// Carbon modifier flags: cmdKey, optionKey, controlKey, shiftKey.
    var modifiers: UInt32
    var display: String

    static let standard = HotKeySpec(keyCode: UInt32(kVK_ANSI_D), modifiers: UInt32(cmdKey | optionKey), display: "⌥⌘D")
}

struct Prefs: Codable, Equatable {
    var look: PanelLook = .glass
    var appearance: Appearance = .system
    var layout: PanelLayout = .side
    var density: Density = .balanced
    /// Calendar.firstWeekday: 1 Sunday, 2 Monday, 7 Saturday.
    var weekStart = 2
    var weekNumbers = false
    var menuBar: MenuBarMode = .dateNext
    var dateStyle: DateStyle = .weekdayDay
    /// Show "in 12m" this many minutes before the next event. -1 always, 0 never.
    var countdownMinutes = 30
    var openInApps = true
    /// Calendars turned off in Settings, by CalendarInfo.id.
    var hidden: Set<String> = []
    var hotKey: HotKeySpec = .standard
    var onboarded = false
    var accounts: [RemoteAccount] = []
    /// Sparkle checks GitHub for a new version about once a day (Updater.swift).
    var checkForUpdates = true
    var lastUpdateCheck: Date?
    var latestRelease: Release?

    init() {}

    // Read each value on its own, so a setting added later doesn't reset the others.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Prefs()
        look = (try? c.decode(PanelLook.self, forKey: .look)) ?? d.look
        appearance = (try? c.decode(Appearance.self, forKey: .appearance)) ?? d.appearance
        layout = (try? c.decode(PanelLayout.self, forKey: .layout)) ?? d.layout
        density = (try? c.decode(Density.self, forKey: .density)) ?? d.density
        weekStart = (try? c.decode(Int.self, forKey: .weekStart)) ?? d.weekStart
        weekNumbers = (try? c.decode(Bool.self, forKey: .weekNumbers)) ?? d.weekNumbers
        menuBar = (try? c.decode(MenuBarMode.self, forKey: .menuBar)) ?? d.menuBar
        dateStyle = (try? c.decode(DateStyle.self, forKey: .dateStyle)) ?? d.dateStyle
        countdownMinutes = (try? c.decode(Int.self, forKey: .countdownMinutes)) ?? d.countdownMinutes
        openInApps = (try? c.decode(Bool.self, forKey: .openInApps)) ?? d.openInApps
        hidden = (try? c.decode(Set<String>.self, forKey: .hidden)) ?? d.hidden
        hotKey = (try? c.decode(HotKeySpec.self, forKey: .hotKey)) ?? d.hotKey
        onboarded = (try? c.decode(Bool.self, forKey: .onboarded)) ?? d.onboarded
        accounts = (try? c.decode([RemoteAccount].self, forKey: .accounts)) ?? d.accounts
        checkForUpdates = (try? c.decode(Bool.self, forKey: .checkForUpdates)) ?? d.checkForUpdates
        lastUpdateCheck = try? c.decode(Date.self, forKey: .lastUpdateCheck)
        latestRelease = try? c.decode(Release.self, forKey: .latestRelease)
    }

    private static let key = "prefs"

    static func load(_ defaults: UserDefaults = .standard) -> Prefs {
        guard let data = defaults.data(forKey: key), let p = try? JSONDecoder().decode(Prefs.self, from: data) else { return Prefs() }
        return p
    }

    func save(_ defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Prefs.key) }
    }
}
