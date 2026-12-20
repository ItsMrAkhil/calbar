import AppKit
import SwiftUI

/// Settings and first-open colours: the same as Link Director's, so the two apps look alike.
enum T {
    static func c(_ light: UInt32, _ dark: UInt32, _ la: CGFloat = 1, _ da: CGFloat = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let v = isDark ? dark : light
            return NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                           blue: CGFloat(v & 0xFF) / 255, alpha: isDark ? da : la)
        })
    }

    static let window = c(0xFFFFFF, 0x1E1E21)
    static let topBar = c(0xF3F3F5, 0x29292D)
    static let topBorder = c(0xE2E2E6, 0x38383D)
    static let text = c(0x1D1D1F, 0xF2F2F5)
    static let secondary = c(0x5F5F65, 0xA0A0A8)
    static let label = c(0x3A3A3F, 0xC9C9CF)
    static let tabText = c(0x4A4A50, 0xB4B4BC)
    static let muted = c(0x6E6E73, 0x85858C)
    static let headerBg = c(0xF6F6F8, 0x26262A)
    static let headerText = c(0x4A4A50, 0xB4B4BC)
    static let box = c(0xE4E4E8, 0x38383D)
    static let divider = c(0xEFEFF2, 0x2F2F33)
    static let accent = c(0x0A63D1, 0x2F7BEA)
    static let link = c(0x0A5BC4, 0x5EA2FF)
    static let linkBg = c(0xE4EEFB, 0x5090FF, 1, 0.18)
    static let segBg = c(0xE9E9ED, 0x323237)
    static let segOn = c(0xFFFFFF, 0x5A5A62)
    static let control = c(0xFFFFFF, 0x2E2E33)
    static let controlBorder = c(0x000000, 0xFFFFFF, 0.25, 0.16)
    static let switchOff = c(0xD3D3D8, 0x46464C)
    static let codeBg = c(0xF1F1F4, 0x313136)
    static let info = c(0xEEF3FA, 0x1B2738)
    static let infoText = c(0x23405F, 0xA9C3E4)
    static let okBg = c(0xE3F1E9, 0x153222)
    static let okText = c(0x165C3A, 0x8ED8AD)
    static let okIcon = c(0x1F7A4D, 0x2E9E63)
    static let warnBg = c(0xFBF1DC, 0x33290F)
    static let warnText = c(0x6B4A00, 0xEFCB7B)
    static let warnIcon = c(0xC98A00, 0xD9A02A)
    static let previewItem = c(0x000000, 0xFFFFFF, 0.09, 0.12)
}

enum PageInset {
    static let side: CGFloat = 28
    static let top: CGFloat = 20
    static let bottom: CGFloat = 20
}

struct PointerCursor: ViewModifier {
    var on = true
    func body(content: Content) -> some View {
        // set, not push and pop: a view that goes away under the pointer can't leave the hand behind.
        content
            .onHover { inside in
                guard on else { return }
                (inside ? NSCursor.pointingHand : NSCursor.arrow).set()
            }
            .onDisappear { if on { NSCursor.arrow.set() } }
    }
}

extension View {
    func pointerCursor(_ on: Bool = true) -> some View { modifier(PointerCursor(on: on)) }

    func pageInsets() -> some View {
        padding(.horizontal, PageInset.side).padding(.top, PageInset.top).padding(.bottom, PageInset.bottom)
    }

    func hairline(_ edge: VerticalEdge, _ color: Color = T.divider, hidden: Bool = false) -> some View {
        overlay(alignment: edge == .top ? .top : .bottom) {
            if !hidden { Rectangle().fill(color).frame(height: 1) }
        }
    }

    func callout(_ fill: Color, radius: CGFloat = 10, vertical: CGFloat = 12) -> some View {
        padding(.horizontal, 14).padding(.vertical, vertical)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill))
    }

    func note(_ size: CGFloat = 12) -> some View { font(.system(size: size)).foregroundStyle(T.secondary) }
}

/// Link Director's switch: 34×20, blue when on.
struct LDSwitch: View {
    @Binding var isOn: Bool
    var label: String = ""

    var body: some View {
        Button { isOn.toggle() } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? T.accent : T.switchOff)
                Circle().fill(Color.white).shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                    .frame(width: 16, height: 16).padding(2)
            }
            .frame(width: 34, height: 20)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .animation(.easeOut(duration: 0.12), value: isOn)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isButton)
    }
}

/// Link Director's segmented control: a grey track with a white selected segment.
struct Seg<V: Hashable>: View {
    let options: [(V, String)]
    @Binding var value: V

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { i in
                let on = options[i].0 == value
                Button { value = options[i].0 } label: {
                    Text(options[i].1)
                        .font(.system(size: 12, weight: on ? .semibold : .regular))
                        .lineLimit(1).fixedSize()
                        .foregroundStyle(on ? T.text : T.label)
                        .padding(.horizontal, 12).padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(on ? T.segOn : Color.clear)
                                .shadow(color: .black.opacity(on ? 0.15 : 0), radius: 1, y: 1)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(T.segBg))
    }
}

struct Chevrons: View {
    var body: some View {
        Path { p in
            p.move(to: CGPoint(x: 1.5, y: 4.5)); p.addLine(to: CGPoint(x: 4, y: 2)); p.addLine(to: CGPoint(x: 6.5, y: 4.5))
            p.move(to: CGPoint(x: 1.5, y: 7.5)); p.addLine(to: CGPoint(x: 4, y: 10)); p.addLine(to: CGPoint(x: 6.5, y: 7.5))
        }
        .stroke(T.secondary, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
        .frame(width: 8, height: 12)
    }
}

struct MenuChoice {
    let title: String
    var checked = false
    let run: () -> Void
}

final class ClosureMenuItem: NSMenuItem {
    private let run: () -> Void
    init(_ title: String, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
    }
    required init(coder: NSCoder) { fatalError("init(coder:) is not used") }
    @objc private func fire() { run() }
}

extension NSMenu {
    convenience init(choices: [MenuChoice]) {
        self.init()
        autoenablesItems = false
        for c in choices {
            let item = ClosureMenuItem(c.title, run: c.run)
            item.state = c.checked ? .on : .off
            addItem(item)
        }
    }

    /// Opens like a pop-up button, with the ticked choice over the view.
    func popUp(over view: NSView) {
        let checked = items.first { $0.state == .on }
        popUp(positioning: checked, at: NSPoint(x: -2, y: view.isFlipped ? view.bounds.height - 3 : 3), in: view)
    }
}

final class AnchorHolder { weak var view: NSView? }

struct AnchorView: NSViewRepresentable {
    let holder: AnchorHolder
    func makeNSView(context: Context) -> NSView { let v = NSView(); holder.view = v; return v }
    func updateNSView(_ v: NSView, context: Context) { holder.view = v }
}

/// Link Director's pop-up: a rounded box with the value and up-down chevrons, opening a menu.
struct PopupPill: View {
    let label: String
    let choices: [MenuChoice]
    var height: CGFloat = 26
    @State private var holder = AnchorHolder()

    var body: some View {
        Button { if let v = holder.view { NSMenu(choices: choices).popUp(over: v) } } label: {
            HStack(spacing: 8) {
                Text(label).font(.system(size: 12)).foregroundStyle(T.text).lineLimit(1)
                Chevrons()
            }
            .padding(.leading, 10).padding(.trailing, 8)
            .frame(height: height)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(T.control))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(T.controlBorder, lineWidth: 0.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .background(AnchorView(holder: holder))
        .accessibilityValue(label)
    }
}

/// A plain bordered button, or the blue primary one.
struct PlainButton: View {
    let title: String
    var primary = false
    var height: CGFloat = 24
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: primary ? .semibold : .regular))
                .foregroundStyle(primary ? Color.white : T.text)
                .padding(.horizontal, 12)
                .frame(height: height)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(primary ? T.accent : T.control))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(primary ? Color.clear : T.controlBorder, lineWidth: 0.5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerCursor(!disabled)
        .disabled(disabled)
        .opacity(disabled ? 0.5 : 1)
    }
}

struct PageTitle: View {
    let title: String
    var body: some View { Text(title).font(.system(size: 17, weight: .bold)).accessibilityAddTraits(.isHeader) }
}

/// A bordered group with a grey header.
struct SectionBox<Content: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(title).font(.system(size: 12, weight: .semibold))
                if let detail { Text(detail).font(.system(size: 12)) }
            }
            .foregroundStyle(T.headerText)
            .lineLimit(1)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(T.headerBg)
            .accessibilityAddTraits(.isHeader)
            content
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(T.box, lineWidth: 1))
    }
}

struct SettingRow<Control: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail { Text(detail).note(11) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(minHeight: 44)
        .hairline(.top)
    }
}

/// The key cap for a shortcut.
struct KeyCap: View {
    let text: String
    var color: Color = T.text

    var body: some View {
        Text(text).font(.system(size: 12, weight: .semibold)).tracking(0.5)
            .foregroundStyle(color)
            .padding(.horizontal, 10).frame(height: 24)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(T.codeBg))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(T.controlBorder, lineWidth: 0.5))
    }
}

/// The green or amber strip at the top of a page.
struct Banner<Action: View>: View {
    let ok: Bool
    let title: String
    let detail: String
    @ViewBuilder let action: Action

    var body: some View {
        HStack(spacing: 12) {
            Circle().fill(ok ? T.okIcon : T.warnIcon).frame(width: 22, height: 22)
                .overlay {
                    if ok { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) }
                    else { Text("!").font(.system(size: 13, weight: .bold)) }
                }
                .foregroundStyle(.white)
                .accessibilityHidden(true)
            (Text(title).fontWeight(.semibold) + Text(detail))
                .foregroundStyle(ok ? T.okText : T.warnText).frame(maxWidth: .infinity, alignment: .leading)
            action
        }
        .callout(ok ? T.okBg : T.warnBg)
    }
}

struct InfoBox: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 12)).foregroundStyle(T.infoText).lineSpacing(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .callout(T.info)
    }
}

/// Lets the empty parts of a title bar move the window.
struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    }
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

/// Behind-window blur, for the Glass style.
struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .popover
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) { v.material = material }
}
