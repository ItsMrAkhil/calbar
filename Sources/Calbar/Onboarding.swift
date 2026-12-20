import AppKit
import SwiftUI

/// First open: connect calendars, choose a look, then where to find Calbar.
@MainActor
final class OnboardingWindow: NSObject, NSWindowDelegate {
    static let shared = OnboardingWindow()
    static let size = NSSize(width: 640, height: 600)

    let model = OnboardingModel()
    private var window: NSWindow?

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: Self.size),
                             styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.title = "Welcome to Calbar"
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.contentView = NSHostingView(rootView: OnboardingView(model: model, store: Store.shared, finish: { [weak self] in self?.finish() }))
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func finish() {
        Store.shared.prefs.onboarded = true
        window?.close()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { PanelController.shared.show() }
    }

    func windowWillClose(_ notification: Notification) {
        // Closing it counts as done: Settings has everything it had.
        Store.shared.prefs.onboarded = true
    }
}

@MainActor
final class OnboardingModel: ObservableObject {
    enum Step { case pick, look, done }
    @Published var step: Step = .pick
}

struct OnboardingView: View {
    @ObservedObject var model: OnboardingModel
    @ObservedObject var store: Store
    let finish: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch model.step {
                case .pick: pick
                case .look: look
                case .done: done
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.horizontal, 40).padding(.top, 44)
            footer
        }
        .font(.system(size: 13))
        .foregroundStyle(T.text)
        .frame(width: OnboardingWindow.size.width, height: OnboardingWindow.size.height)
        .background(T.window)
        .ignoresSafeArea()
    }

    private func heading(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 8) {
            Text(title).font(.system(size: 22, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text(detail).font(.system(size: 13)).foregroundStyle(T.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 440)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 24)
    }

    // MARK: Steps

    private var pick: some View {
        VStack(spacing: 0) {
            heading("Welcome to Calbar", "Connect the calendars you want in your menu bar. Pick one or all three. You can change this any time in Settings.")
            VStack(spacing: 10) {
                sourceCard(.mac, detail: "iCloud, and accounts in System Settings → Internet Accounts",
                           connected: store.macAccess == .granted ? "Connected · \(store.calendars.filter { $0.source == .mac }.count) calendars" : nil,
                           denied: store.macAccess == .denied,
                           button: store.macAccess == .denied ? "Open Settings" : "Allow Access") { store.requestMacAccess() }
                sourceCard(.google, detail: "Signs in with your browser. Meeting links come with every event.",
                           connected: store.accounts(.google).first.map { "Connected · \($0.email)" }, denied: false,
                           button: store.signingIn == .google ? "Waiting…" : "Sign In") { store.signIn(.google) }
                sourceCard(.microsoft, detail: "Work, school or personal Microsoft accounts.",
                           connected: store.accounts(.microsoft).first.map { "Connected · \($0.email)" }, denied: false,
                           button: store.signingIn == .microsoft ? "Waiting…" : "Sign In") { store.signIn(.microsoft) }
            }
            if store.macAccess == .granted && !store.accounts(.google).isEmpty {
                InfoBox(text: "Some calendars are in your Google account and in Mac Calendar. Calbar shows each event once, using the Google copy, which has the meeting links.")
                    .padding(.top, 14)
            }
            HStack(spacing: 6) {
                Image(systemName: "lock").font(.system(size: 11))
                Text("Your events stay on this Mac. Calbar has no server.")
            }
            .font(.system(size: 12)).foregroundStyle(T.secondary)
            .padding(.top, 18)
        }
    }

    private func sourceCard(_ kind: SourceKind, detail: String, connected: String?, denied: Bool, button: String,
                            action: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            SourceIcon(kind: kind, size: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(kind.title).font(.system(size: 14, weight: .semibold))
                Text(connected ?? (denied ? "Access is off. Turn on Calbar in Privacy & Security → Calendars." : detail))
                    .font(.system(size: 12)).foregroundStyle(connected != nil ? T.okText : denied ? T.warnText : T.secondary)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if connected != nil {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 18)).foregroundStyle(T.okIcon)
                    .accessibilityLabel("Connected")
            } else {
                PlainButton(title: button, primary: kind == .mac && !denied, height: 28,
                            disabled: store.signingIn != nil && kind != .mac, action: action)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(T.headerBg))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(T.box, lineWidth: 1))
    }

    private var look: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading("Choose a look", "Pick the style you like. You can change it any time in Settings.")
            StylePicker(selection: $store.prefs.look, dark: thumbDark)
            VStack(alignment: .leading, spacing: 8) {
                Text("Light and dark").font(.system(size: 13, weight: .semibold))
                Seg(options: Appearance.allCases.map { ($0, $0.title) }, value: $store.prefs.appearance)
                Text("System follows your Mac's setting.").note(11)
            }
            .padding(.top, 22)
        }
    }

    private var thumbDark: Bool {
        switch store.prefs.appearance {
        case .dark: return true
        case .light: return false
        case .system: return scheme == .dark
        }
    }

    private var done: some View {
        let connected = store.macAccess == .granted || !store.prefs.accounts.isEmpty
        return VStack(spacing: 0) {
            heading(connected ? "You're all set" : "Nothing connected yet",
                    connected ? "Calbar is in your menu bar, next to the clock." : "Calbar is in your menu bar. Connect a calendar from its panel or in Settings.")
            VStack(spacing: 0) {
                summaryRow("Mac Calendar", store.macAccess == .granted ? "Connected" : "Not connected", ok: store.macAccess == .granted)
                summaryRow("Google Calendar", store.accounts(.google).first?.email ?? "Not connected", ok: !store.accounts(.google).isEmpty)
                summaryRow("Microsoft 365", store.accounts(.microsoft).first?.email ?? "Not connected", ok: !store.accounts(.microsoft).isEmpty)
                summaryRow("Look", store.prefs.look.title + " · " + appearanceText, ok: true)
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(T.box, lineWidth: 1))
            VStack(spacing: 8) {
                Text("Find Calbar here, next to the clock").note(12)
                MenuBarPreview(store: store)
                HStack(spacing: 6) {
                    KeyCap(text: store.prefs.hotKey.display)
                    Text("opens it from anywhere").note(12)
                }
                .padding(.top, 4)
            }
            .padding(.top, 22)
            HStack {
                Text("Open Calbar at login")
                Spacer()
                LDSwitch(isOn: Binding(get: { store.opensAtLogin }, set: { store.opensAtLogin = $0 }), label: "Open Calbar at login")
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(T.headerBg))
            .padding(.top, 20)
        }
    }

    private var appearanceText: String {
        switch store.prefs.appearance {
        case .system: return "follows the Mac"
        case .light: return "always light"
        case .dark: return "always dark"
        }
    }

    private func summaryRow(_ title: String, _ value: String, ok: Bool) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(ok ? T.text : T.secondary).lineLimit(1)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .hairline(.bottom)
    }

    // MARK: Footer

    private var footer: some View {
        let anyConnected = store.macAccess == .granted || !store.prefs.accounts.isEmpty
        return HStack(spacing: 10) {
            switch model.step {
            case .pick:
                PlainButton(title: "Skip for Now", height: 28) { model.step = .look }
                Spacer()
                PlainButton(title: "Continue", primary: true, height: 28, disabled: !anyConnected) { model.step = .look }
            case .look:
                PlainButton(title: "Back", height: 28) { model.step = .pick }
                Spacer()
                PlainButton(title: "Continue", primary: true, height: 28) { model.step = .done }
            case .done:
                PlainButton(title: "Back", height: 28) { model.step = .look }
                Spacer()
                PlainButton(title: "Open Calbar", primary: true, height: 28) { finish() }
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 16)
        .hairline(.top, T.topBorder)
    }
}
