import AppKit
import SwiftUI

/// `Calbar --snapshot <folder> [--demo]` draws the panel, Settings and first-open window to PNG files,
/// with the user's own events (or made-up ones with --demo), without changing their settings.
@MainActor
enum Snapshot {
    static func run(to dir: URL, demo: Bool) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let store = Store.shared
        store.isSnapshot = true
        let saved = store.prefs
        if demo { store.loadDemo() } else { store.start() }
        // Give direct accounts a moment, then draw.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            draw(store: store, saved: saved, to: dir)
            print("Saved pictures to \(dir.path)")
            fflush(stdout)
            NSApp.terminate(nil)
        }
    }

    private static func draw(store: Store, saved: Prefs, to dir: URL) {
        let light = NSAppearance(named: .aqua)!
        let dark = NSAppearance(named: .darkAqua)!
        let model = PanelModel()
        model.reset()

        func panel(_ name: String, look: PanelLook, layout: PanelLayout = .side, density: Density = .balanced,
                   appearance: NSAppearance, expand: Bool = false, query: String = "") {
            var p = saved
            p.look = look
            p.layout = layout
            p.density = density
            store.prefs = p
            model.query = query
            model.expanded = expand ? store.events(on: store.now).first(where: { $0.meeting != nil })?.id
                ?? store.events(on: store.now).first?.id : nil
            let view = PanelView(store: store, model: model, solid: true)
                .environment(\.colorScheme, appearance.name == .darkAqua ? .dark : .light)
            save(view, appearance: appearance, background: true, to: dir.appendingPathComponent(name + ".png"))
        }

        panel("panel-glass-light", look: .glass, appearance: light)
        panel("panel-glass-dark", look: .glass, appearance: dark)
        panel("panel-paper-light", look: .paper, appearance: light)
        panel("panel-paper-dark", look: .paper, appearance: dark)
        panel("panel-mono-light", look: .mono, appearance: light)
        panel("panel-mono-dark", look: .mono, appearance: dark)
        panel("panel-stacked", look: .glass, layout: .stacked, appearance: light)
        panel("panel-agenda", look: .glass, layout: .agenda, appearance: light)
        panel("panel-compact", look: .glass, density: .compact, appearance: light)
        panel("panel-airy", look: .glass, density: .airy, appearance: light)
        panel("panel-expanded", look: .glass, appearance: light, expand: true)
        store.prefs = saved

        let settings = SettingsWindow.shared.state
        for tab in SettingsTab.allCases {
            settings.tab = tab
            save(SettingsView(state: settings, store: store), appearance: light, background: false,
                 to: dir.appendingPathComponent("settings-\(tab.rawValue)-light.png"))
        }
        settings.tab = .general
        save(SettingsView(state: settings, store: store), appearance: dark, background: false,
             to: dir.appendingPathComponent("settings-general-dark.png"))

        let onboarding = OnboardingModel()
        for (step, name) in [(OnboardingModel.Step.pick, "pick"), (.look, "look"), (.done, "done")] {
            onboarding.step = step
            save(OnboardingView(model: onboarding, store: store, finish: {}), appearance: light, background: false,
                 to: dir.appendingPathComponent("onboarding-\(name).png"))
        }
    }

    private static func save<V: View>(_ view: V, appearance: NSAppearance, background: Bool, to file: URL) {
        let host = NSHostingView(rootView: view)
        host.appearance = appearance
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        let pad: CGFloat = background ? 28 : 0
        let frame = NSRect(x: 0, y: 0, width: size.width + pad * 2, height: size.height + pad * 2)
        let window = NSWindow(contentRect: frame.offsetBy(dx: -10000, dy: -10000), styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = appearance
        let container = NSView(frame: frame)
        container.wantsLayer = true
        let isDark = appearance.name == .darkAqua
        container.layer?.backgroundColor = (background
            ? (isDark ? NSColor(srgbRed: 0.10, green: 0.13, blue: 0.19, alpha: 1) : NSColor(srgbRed: 0.72, green: 0.76, blue: 0.81, alpha: 1))
            : .clear).cgColor
        host.frame = NSRect(x: pad, y: pad, width: size.width, height: size.height)
        container.addSubview(host)
        window.contentView = container
        window.orderFrontRegardless()
        container.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))
        if let rep = container.bitmapImageRepForCachingDisplay(in: container.bounds) {
            container.cacheDisplay(in: container.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: file)
        }
        window.orderOut(nil)
    }
}
