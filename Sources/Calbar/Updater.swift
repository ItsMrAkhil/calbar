import AppKit
import Combine
import Sparkle

/// A published release on GitHub, as far as the update check needs it.
struct Release: Codable, Equatable {
    let version: String
    let url: URL
}

/// Keeps the GitHub download up to date with Sparkle, as Link Director does: it checks about once a
/// day, and when you choose Install it downloads the update, checks its signature, replaces the app
/// and relaunches it. Sparkle's window only opens when you ask; a check that finds something shows
/// it in the menu and in Settings.
final class Updater: NSObject {
    static let shared = Updater()
    static let repo = "ItsMrAkhil/calbar"
    static let releasesPage = URL(string: "https://github.com/\(repo)/releases/latest")!

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    private var controller: SPUStandardUpdaterController?
    private var watch: AnyCancellable?

    @MainActor
    func start() {
        // A build run straight from .build has no appcast settings to go by.
        guard Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil else { return }
        let c = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
        c.updater.automaticallyChecksForUpdates = Store.shared.prefs.checkForUpdates
        c.startUpdater()
        controller = c
        // The "Check for updates" switch in Settings.
        watch = Store.shared.$prefs.map(\.checkForUpdates).removeDuplicates().dropFirst()
            .sink { c.updater.automaticallyChecksForUpdates = $0 }
    }

    /// Check for Updates, or Install for an update already found: Sparkle's window takes it from there.
    /// With a check or install already under way, it brings that window forward.
    func check() {
        NSApp.activate(ignoringOtherApps: true)
        controller?.checkForUpdates(nil)
    }

    /// Remembers what a check found, for the menu and Settings.
    @MainActor
    private func found(_ version: String) {
        let store = Store.shared
        store.prefs.lastUpdateCheck = Date()
        let release = Release(version: version, url: Self.releasesPage)
        if store.prefs.latestRelease != release { store.prefs.latestRelease = release }
    }

    static func version(fromTag tag: String) -> String {
        tag.hasPrefix("v") || tag.hasPrefix("V") ? String(tag.dropFirst()) : tag
    }

    /// Compares dotted version numbers: 0.10.0 is newer than 0.9.1.
    static func isNewer(_ a: String, than b: String) -> Bool {
        func parts(_ s: String) -> [Int] { version(fromTag: s).split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 } }
        let x = parts(a), y = parts(b)
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }
}

extension Store {
    /// A newer release than this copy, from the last check.
    var availableUpdate: Release? {
        guard let r = prefs.latestRelease, Updater.isNewer(r.version, than: Updater.currentVersion) else { return nil }
        return r
    }
}

extension Updater: SPUUpdaterDelegate {
    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        let version = item.displayVersionString
        DispatchQueue.main.async { MainActor.assumeIsolated { self.found(version) } }
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        DispatchQueue.main.async { MainActor.assumeIsolated { self.found(Self.currentVersion) } }
    }
}

extension Updater: SPUStandardUserDriverDelegate {
    /// A menu bar app: Sparkle leaves checks it started on its own to us, instead of opening a window.
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        false
    }
}
