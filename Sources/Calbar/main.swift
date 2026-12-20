import AppKit
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusBar: StatusBar?
    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ note: Notification) {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--snapshot") {
            let dir = i + 1 < args.count && !args[i + 1].hasPrefix("--") ? args[i + 1] : NSTemporaryDirectory() + "calbar-shots"
            Snapshot.run(to: URL(fileURLWithPath: dir), demo: args.contains("--demo"))
            return
        }

        NSApp.mainMenu = Self.mainMenu()
        let store = Store.shared
        applyAppearance(store.prefs.appearance)
        let bar = StatusBar()
        statusBar = bar
        PanelController.shared.anchor = { [weak bar] in bar?.frameOnScreen }
        PanelController.shared.onVisibilityChange = { [weak bar] open in bar?.setHighlighted(open) }

        store.onPrefsChange = { [weak self] old in
            let new = Store.shared.prefs
            if new.hotKey != old.hotKey { HotKey.register(new.hotKey) { PanelController.shared.toggle() } }
            if new.appearance != old.appearance { self?.applyAppearance(new.appearance) }
            if new.layout != old.layout || new.density != old.density || new.weekNumbers != old.weekNumbers {
                PanelController.shared.refit()
            }
        }
        store.objectWillChange
            .debounce(for: .milliseconds(50), scheduler: RunLoop.main)
            .sink { [weak bar] _ in bar?.update(Store.shared) }
            .store(in: &cancellables)

        store.start()
        bar.update(store)
        Updater.shared.start()
        HotKey.register(store.prefs.hotKey) { PanelController.shared.toggle() }

        if !store.prefs.onboarded {
            OnboardingWindow.shared.show()
        } else if args.contains("--open-panel") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { PanelController.shared.show() }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Opening Calbar again from Finder or Spotlight shows Settings: there's no other window to show.
        SettingsWindow.shared.show()
        return false
    }

    private func applyAppearance(_ a: Appearance) {
        switch a {
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        case .system: NSApp.appearance = nil
        }
    }

    /// Not shown (Calbar has no Dock icon), but gives Settings its ⌘W, ⌘Q and editing keys.
    private static func mainMenu() -> NSMenu {
        let main = NSMenu()
        let app = NSMenu()
        app.addItem(withTitle: "Settings…", action: #selector(AppDelegate.openSettings), keyEquivalent: ",")
        app.addItem(.separator())
        app.addItem(withTitle: "Quit Calbar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        for (title, menu) in [("Calbar", app), ("Edit", edit), ("Window", window)] {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.submenu = menu
            main.addItem(item)
        }
        return main
    }

    @objc func openSettings() { SettingsWindow.shared.show() }
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
