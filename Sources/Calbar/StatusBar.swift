import AppKit
import Carbon.HIToolbox

/// The menu bar item: the date, the next event, or an icon, as Settings says.
@MainActor
final class StatusBar: NSObject {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var shown: MenuBarText?

    override init() {
        super.init()
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(clicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.autosaveName = "Calbar"
    }

    /// The item's frame on screen, for placing the panel.
    var frameOnScreen: NSRect? {
        guard let button = item.button, let window = button.window, item.isVisible else { return nil }
        return window.convertToScreen(button.convert(button.bounds, to: nil))
    }

    func setHighlighted(_ on: Bool) { item.button?.highlight(on) }

    func update(_ store: Store) {
        let text = MenuBarText.make(prefs: store.prefs, now: store.now, live: store.liveEvent(), next: store.nextEvent(within: 1),
                                    colorHex: { store.calendar($0.calendarID)?.colorHex })
        guard text != shown, let button = item.button else { return }
        shown = text
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        let title = NSMutableAttributedString()
        func add(_ s: String) { title.append(NSAttributedString(string: s, attributes: [.font: font])) }
        if let date = text.date { add(date) }
        if text.date != nil && text.next != nil { add("  ·  ") }
        if let next = text.next {
            if let hex = text.nextColorHex, let color = NSColor(hex: hex) {
                let dot = NSTextAttachment()
                dot.image = Self.dot(color)
                dot.bounds = NSRect(x: 0, y: (font.capHeight - 7) / 2, width: 7, height: 7)
                title.append(NSAttributedString(attachment: dot))
                add(" ")
            }
            add(next)
        }
        if text.showIcon {
            button.image = Self.icon(day: Calendar.current.component(.day, from: store.now))
            button.imagePosition = title.length > 0 ? .imageLeading : .imageOnly
        } else {
            button.image = nil
            button.imagePosition = .noImage
        }
        button.attributedTitle = title
        button.setAccessibilityLabel(text.accessibility)
        button.toolTip = text.accessibility.replacingOccurrences(of: "Calbar: ", with: "")
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            let menu = NSMenu()
            if let update = Store.shared.availableUpdate {
                menu.addItem(ClosureMenuItem("Install Calbar \(update.version)…") { Updater.shared.check() })
            } else {
                menu.addItem(ClosureMenuItem("Check for Updates…") { Updater.shared.check() })
            }
            menu.addItem(ClosureMenuItem("Settings…") { SettingsWindow.shared.show() })
            menu.addItem(.separator())
            menu.addItem(ClosureMenuItem("Quit Calbar") { NSApp.terminate(nil) })
            item.menu = menu
            sender.performClick(nil)
            item.menu = nil
            return
        }
        PanelController.shared.toggle()
    }

    private static func dot(_ color: NSColor) -> NSImage {
        NSImage(size: NSSize(width: 7, height: 7), flipped: false) { r in
            color.setFill()
            NSBezierPath(ovalIn: r).fill()
            return true
        }
    }

    /// A calendar page with today's date on it, drawn as a template so it follows the menu bar.
    static func icon(day: Int) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 16), flipped: true) { _ in
            NSColor.black.set()
            let page = NSBezierPath(roundedRect: NSRect(x: 1, y: 1.5, width: 16, height: 13.5), xRadius: 3, yRadius: 3)
            page.lineWidth = 1.4
            page.stroke()
            let bar = NSBezierPath()
            bar.move(to: NSPoint(x: 1, y: 5.5))
            bar.line(to: NSPoint(x: 17, y: 5.5))
            bar.lineWidth = 1.4
            bar.stroke()
            let text = "\(day)" as NSString
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 7.5, weight: .bold), .foregroundColor: NSColor.black]
            let size = text.size(withAttributes: attrs)
            text.draw(at: NSPoint(x: 9 - size.width / 2, y: 5.6 + (9.4 - size.height) / 2), withAttributes: attrs)
            return true
        }
        image.isTemplate = true
        return image
    }
}

/// The shortcut that opens the panel from any app.
enum HotKey {
    private static var ref: EventHotKeyRef?
    private static var handlerInstalled = false
    private static var action: () -> Void = {}

    /// False when another app already has the shortcut.
    @discardableResult
    static func register(_ spec: HotKeySpec, action run: @escaping () -> Void) -> Bool {
        action = run
        if !handlerInstalled {
            var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                DispatchQueue.main.async { HotKey.action() }
                return noErr
            }, 1, &type, nil, nil)
            handlerInstalled = true
        }
        unregister()
        let id = EventHotKeyID(signature: OSType(0x4342_4152), id: 1) // "CBAR"
        return RegisterEventHotKey(spec.keyCode, spec.modifiers, id, GetApplicationEventTarget(), 0, &ref) == noErr
    }

    static func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }

    /// A shortcut from a key press, or nil without command, option or control.
    static func spec(from e: NSEvent) -> HotKeySpec? {
        let f = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard f.contains(.command) || f.contains(.option) || f.contains(.control) else { return nil }
        var mods: UInt32 = 0
        var display = ""
        if f.contains(.control) { mods |= UInt32(controlKey); display += "⌃" }
        if f.contains(.option) { mods |= UInt32(optionKey); display += "⌥" }
        if f.contains(.shift) { mods |= UInt32(shiftKey); display += "⇧" }
        if f.contains(.command) { mods |= UInt32(cmdKey); display += "⌘" }
        return HotKeySpec(keyCode: UInt32(e.keyCode), modifiers: mods, display: display + keyName(e))
    }

    private static func keyName(_ e: NSEvent) -> String {
        let named: [Int: String] = [kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_LeftArrow: "←",
                                    kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_F1: "F1", kVK_F2: "F2",
                                    kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8",
                                    kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12"]
        if let n = named[Int(e.keyCode)] { return n }
        return (e.charactersIgnoringModifiers ?? "?").uppercased()
    }
}
