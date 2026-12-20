import AppKit
import Carbon.HIToolbox
import SwiftUI

/// A borderless panel that can still take keyboard focus.
final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Opens the panel under the menu bar item, and closes it on a click elsewhere or esc.
@MainActor
final class PanelController {
    static let shared = PanelController()

    let model = PanelModel()
    private var panel: KeyPanel?
    private var host: NSHostingView<AnyView>?
    private var monitors: [Any] = []
    private var observers: [NSObjectProtocol] = []
    private var lastClosed: Date?
    private var opened: Date?
    /// Where to put the panel: the menu bar item's frame on screen.
    var anchor: () -> NSRect? = { nil }
    var onVisibilityChange: (Bool) -> Void = { _ in }

    var isShowing: Bool { panel != nil }

    func toggle() {
        // One click can arrive as two actions; ignore the echo.
        if let opened, Date().timeIntervalSince(opened) < 0.3 { return }
        if isShowing { close() } else { show() }
    }

    func show() {
        close()
        let store = Store.shared
        store.recheckMacAccess()
        store.refreshRemote(force: false)
        // Back to today after a while away; straight back where you were after a quick look.
        if lastClosed.map({ Date().timeIntervalSince($0) > 120 }) ?? true { model.reset() }
        model.close = { [weak self] in self?.close() }
        model.openSettings = { [weak self] in
            self?.close()
            SettingsWindow.shared.show()
        }

        let view = AnyView(PanelView(store: store, model: model).preferredColorScheme(colorScheme(store.prefs.appearance)))
        let host = NSHostingView(rootView: view)
        let size = PanelMetrics.size(store.prefs)
        host.frame = NSRect(origin: .zero, size: size)
        let p = KeyPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        p.level = .popUpMenu
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.contentView = host
        p.setAccessibilityLabel("Calbar")
        p.setFrameOrigin(origin(for: size))
        panel = p
        self.host = host
        opened = Date()
        NSApp.activate(ignoringOtherApps: true)
        p.makeKeyAndOrderFront(nil)
        onVisibilityChange(true)

        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.close() }
        } as Any)
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, self.panel?.isKeyWindow == true else { return e }
            return self.handle(e) ? nil : e
        } as Any)
        observers.append(NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: p, queue: .main) { [weak self] _ in
            // Switching apps, or opening Settings, puts the panel away.
            Task { @MainActor in self?.close() }
        })
    }

    /// Follows Settings while open: a new layout or density changes the panel's size.
    func refit() {
        guard let panel else { return }
        let size = PanelMetrics.size(Store.shared.prefs)
        guard panel.frame.size != size else { return }
        host?.frame = NSRect(origin: .zero, size: size)
        panel.setFrame(NSRect(origin: origin(for: size), size: size), display: true)
    }

    func close() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        guard let p = panel else { return }
        panel = nil
        host = nil
        p.orderOut(nil)
        lastClosed = Date()
        // Give the keyboard back to the app that had it, unless a Calbar window is still open.
        if !NSApp.windows.contains(where: { $0.isVisible && $0 !== p && $0.level == .normal }) { NSApp.hide(nil) }
        model.searchFocused = false
        onVisibilityChange(false)
    }

    private func origin(for size: CGSize) -> NSPoint {
        if let r = anchor() {
            let screen = NSScreen.screens.first { $0.frame.contains(NSPoint(x: r.midX, y: r.midY)) } ?? NSScreen.main
            let area = screen?.visibleFrame ?? r
            let x = min(max(r.midX - size.width / 2, area.minX + 8), area.maxX - size.width - 8)
            return NSPoint(x: x, y: r.minY - 6 - size.height)
        }
        // No menu bar item to hang from (hidden behind the notch, say): the top right of the screen.
        let area = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        return NSPoint(x: area.maxX - size.width - 12, y: area.maxY - size.height - 6)
    }

    /// Panel keys. Letters go to search; the rest use arrows, return, esc or command.
    private func handle(_ e: NSEvent) -> Bool {
        let flags = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let cmd = flags.contains(.command)
        let key = Int(e.keyCode)
        let store = Store.shared
        let query = model.query.trimmingCharacters(in: .whitespaces)
        let chars = e.charactersIgnoringModifiers?.lowercased() ?? ""

        if cmd {
            switch chars {
            case "t": model.goToday(); return true
            case "o":
                if let id = model.expanded, let ev = store.events.first(where: { $0.id == id }) { model.open(ev) }
                else { store.openCalendarApp(); close() }
                return true
            case ",": model.openSettings(); return true
            case "w": close(); return true
            case "q": NSApp.terminate(nil); return true
            default: return false
            }
        }
        switch key {
        case kVK_Escape:
            if !model.query.isEmpty { model.query = "" } else if model.expanded != nil { model.expanded = nil } else { close() }
            return true
        case kVK_Return, kVK_ANSI_KeypadEnter:
            if query.isEmpty {
                if let e = store.meetingToJoin() { model.join(e) } else { model.flash("No meeting to join today") }
            } else if let first = store.search(query).first {
                model.expanded = first.id
            }
            return true
        case kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow:
            guard query.isEmpty else { return false }
            let step = [kVK_LeftArrow: -1, kVK_RightArrow: 1, kVK_UpArrow: -7, kVK_DownArrow: 7][key] ?? 0
            model.move(step)
            return true
        default:
            break
        }
        // Typing anywhere starts a search.
        if !model.searchFocused, !flags.contains(.control), !flags.contains(.option),
           let typed = e.characters, typed.count == 1, let scalar = typed.unicodeScalars.first,
           CharacterSet.alphanumerics.union(.punctuationCharacters).union(.symbols).contains(scalar) {
            model.query += typed
            model.searchFocused = true
            return true
        }
        return false
    }
}

func colorScheme(_ a: Appearance) -> ColorScheme? {
    switch a {
    case .light: return .light
    case .dark: return .dark
    case .system: return nil
    }
}
