import SwiftUI

/// The panel's three styles, each light and dark: Glass (the default), Paper and Mono.
struct PanelStyle {
    enum Selection { case soft, ring, outline }
    enum JoinLook { case filled, outline, highlight }

    let look: PanelLook
    let dark: Bool
    /// Over the blur for Glass; the whole background for the others.
    let panelBg: Color
    let panelSolid: Color
    let border: Color
    let fg, muted, line, surface, accent, accentFg, accentText, accentSoft, now, hi, hiFg: Color

    let radius: CGFloat
    /// nil: day numbers sit in circles.
    let cellRadius: CGFloat?
    let dotRadius: CGFloat
    let mark: CGSize
    let markTop: CGFloat
    let markRadius: CGFloat
    let rowRadius: CGFloat
    let cardRadius: CGFloat
    let inputRadius: CGFloat
    let joinRadius: CGFloat
    let selection: Selection
    let join: JoinLook
    let blur: Bool
    let grid: Bool
    let uppercase: Bool
    let titleSize: CGFloat
    let titleWeight: Font.Weight
    let titleTracking: CGFloat
    let bigDaySize: CGFloat
    let bigDayWeight: Font.Weight
    let headSize: CGFloat
    let headUpper: Bool
    let headTracking: CGFloat
    /// Letters per weekday label: 1, 2 or 3.
    let weekdayLetters: Int
    let display: Font.Design
    let num: Font.Design
    let cardTitleDesign: Font.Design
    let cardTitleSize: CGFloat
    let chipBlock: Bool
    let timeExtra: CGFloat

    var cardBg: Color { grid ? .clear : surface }
    var joinBg: Color { join == .outline ? .clear : join == .highlight ? hi : accent }
    var joinFg: Color { join == .outline ? accentText : join == .highlight ? hiFg : accentFg }
    var joinBorder: Color { join == .outline ? accentText : .clear }
    var chipBg: Color { chipBlock ? hi : .clear }
    var chipFg: Color { chipBlock ? hiFg : accentText }

    func numFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: num).monospacedDigit()
    }

    static func make(_ look: PanelLook, dark: Bool) -> PanelStyle {
        switch look {
        case .glass:
            return PanelStyle(
                look: look, dark: dark,
                panelBg: dark ? Color(rgb: 0x26272E, 0.80) : Color(rgb: 0xF5F6F9, 0.80),
                panelSolid: dark ? Color(rgb: 0x26272E) : Color(rgb: 0xF5F6F9),
                border: dark ? Color(rgb: 0xFFFFFF, 0.12) : Color(rgb: 0x000000, 0.10),
                fg: dark ? Color(rgb: 0xF5F5F7) : Color(rgb: 0x1D1D1F),
                muted: dark ? Color(rgb: 0xA4A4AE) : Color(rgb: 0x5C5C66),
                line: dark ? Color(rgb: 0xFFFFFF, 0.09) : Color(rgb: 0x000000, 0.09),
                surface: dark ? Color(rgb: 0xFFFFFF, 0.07) : Color(rgb: 0xFFFFFF, 0.72),
                accent: dark ? Color(rgb: 0x5B8DFF) : Color(rgb: 0x2563EB),
                accentFg: dark ? Color(rgb: 0x0B1020) : .white,
                accentText: dark ? Color(rgb: 0x86A9FF) : Color(rgb: 0x1D4ED8),
                accentSoft: dark ? Color(rgb: 0x5B8DFF, 0.20) : Color(rgb: 0x2563EB, 0.14),
                now: dark ? Color(rgb: 0xFF6B70) : Color(rgb: 0xD9363E),
                hi: dark ? Color(rgb: 0x5B8DFF) : Color(rgb: 0x2563EB),
                hiFg: dark ? Color(rgb: 0x0B1020) : .white,
                radius: 14, cellRadius: nil, dotRadius: 2, mark: CGSize(width: 4, height: 16), markTop: 1, markRadius: 2,
                rowRadius: 8, cardRadius: 12, inputRadius: 7, joinRadius: 999, selection: .soft, join: .filled,
                blur: true, grid: false, uppercase: false,
                titleSize: 15, titleWeight: .semibold, titleTracking: -0.08, bigDaySize: 15, bigDayWeight: .semibold,
                headSize: 12, headUpper: false, headTracking: 0, weekdayLetters: 2,
                display: .default, num: .default, cardTitleDesign: .default, cardTitleSize: 15, chipBlock: false, timeExtra: 0)
        case .paper:
            return PanelStyle(
                look: look, dark: dark,
                panelBg: dark ? Color(rgb: 0x1E1B17) : Color(rgb: 0xFBF8F3),
                panelSolid: dark ? Color(rgb: 0x1E1B17) : Color(rgb: 0xFBF8F3),
                border: dark ? Color(rgb: 0xF2ECE3, 0.12) : Color(rgb: 0x1F1B16, 0.12),
                fg: dark ? Color(rgb: 0xF2ECE3) : Color(rgb: 0x1F1B16),
                muted: dark ? Color(rgb: 0xA89E91) : Color(rgb: 0x6B6359),
                line: dark ? Color(rgb: 0x342F29) : Color(rgb: 0xE8E1D6),
                surface: dark ? Color(rgb: 0x28241F) : Color(rgb: 0xF2ECE2),
                accent: dark ? Color(rgb: 0xEE7A47) : Color(rgb: 0xB5390B),
                accentFg: dark ? Color(rgb: 0x1E1B17) : .white,
                accentText: dark ? Color(rgb: 0xF08C5E) : Color(rgb: 0xA3340A),
                accentSoft: dark ? Color(rgb: 0x3C281D) : Color(rgb: 0xF5E3D6),
                now: dark ? Color(rgb: 0xEE7A47) : Color(rgb: 0xB5390B),
                hi: dark ? Color(rgb: 0xEE7A47) : Color(rgb: 0xB5390B),
                hiFg: dark ? Color(rgb: 0x1E1B17) : .white,
                radius: 14, cellRadius: nil, dotRadius: 2, mark: CGSize(width: 7, height: 7), markTop: 6, markRadius: 3.5,
                rowRadius: 8, cardRadius: 10, inputRadius: 8, joinRadius: 999, selection: .ring, join: .outline,
                blur: false, grid: false, uppercase: false,
                titleSize: 22, titleWeight: .medium, titleTracking: -0.2, bigDaySize: 24, bigDayWeight: .medium,
                headSize: 11, headUpper: true, headTracking: 0.9, weekdayLetters: 1,
                display: .serif, num: .default, cardTitleDesign: .serif, cardTitleSize: 18, chipBlock: false, timeExtra: 0)
        case .mono:
            return PanelStyle(
                look: look, dark: dark,
                panelBg: dark ? Color(rgb: 0x0C0C0C) : .white,
                panelSolid: dark ? Color(rgb: 0x0C0C0C) : .white,
                border: dark ? Color(rgb: 0x3A3A3A) : Color(rgb: 0x0A0A0A),
                fg: dark ? Color(rgb: 0xEDEDED) : Color(rgb: 0x0A0A0A),
                muted: dark ? Color(rgb: 0x9C9C9C) : Color(rgb: 0x5C5C5C),
                line: dark ? Color(rgb: 0x262626) : Color(rgb: 0xE4E4E4),
                surface: dark ? Color(rgb: 0x171717) : Color(rgb: 0xF4F4F4),
                accent: dark ? Color(rgb: 0xEDEDED) : Color(rgb: 0x0A0A0A),
                accentFg: dark ? Color(rgb: 0x0C0C0C) : .white,
                accentText: dark ? Color(rgb: 0xC6F03A) : Color(rgb: 0x0A0A0A),
                accentSoft: dark ? Color(rgb: 0x1E1E1E) : Color(rgb: 0xF0F0F0),
                now: dark ? Color(rgb: 0xC6F03A) : Color(rgb: 0x0A0A0A),
                hi: Color(rgb: 0xC6F03A), hiFg: Color(rgb: 0x0A0A0A),
                radius: 6, cellRadius: 2, dotRadius: 1, mark: CGSize(width: 7, height: 7), markTop: 6, markRadius: 1,
                rowRadius: 3, cardRadius: 4, inputRadius: 3, joinRadius: 3, selection: .outline, join: .highlight,
                blur: false, grid: true, uppercase: true,
                titleSize: 13, titleWeight: .medium, titleTracking: 0.8, bigDaySize: 13, bigDayWeight: .medium,
                headSize: 11, headUpper: true, headTracking: 0.66, weekdayLetters: 3,
                display: .monospaced, num: .monospaced, cardTitleDesign: .default, cardTitleSize: 15, chipBlock: true, timeExtra: 10)
        }
    }
}

/// Sizes for Compact, Balanced and Airy.
struct Den {
    let cell: CGFloat, num: CGFloat, dayFont: CGFloat, rowPadY: CGFloat
    let titleFont: CGFloat, subFont: CGFloat, timeFont: CGFloat, timeW: CGFloat
    let pad: CGFloat, showSub: Bool, showEnd: Bool, base: CGFloat
    let listW: CGFloat, narrowW: CGFloat, sideH: CGFloat, stackH: CGFloat, agendaH: CGFloat

    static func of(_ d: Density) -> Den {
        switch d {
        case .compact: return Den(cell: 30, num: 24, dayFont: 12, rowPadY: 4, titleFont: 12, subFont: 11, timeFont: 11, timeW: 38,
                                  pad: 12, showSub: false, showEnd: false, base: 12, listW: 320, narrowW: 320, sideH: 450, stackH: 580, agendaH: 540)
        case .balanced: return Den(cell: 36, num: 26, dayFont: 13, rowPadY: 6, titleFont: 13, subFont: 11.5, timeFont: 12, timeW: 42,
                                   pad: 16, showSub: true, showEnd: true, base: 13, listW: 340, narrowW: 340, sideH: 500, stackH: 640, agendaH: 600)
        case .airy: return Den(cell: 42, num: 30, dayFont: 14, rowPadY: 10, titleFont: 14, subFont: 12, timeFont: 12.5, timeW: 46,
                               pad: 20, showSub: true, showEnd: true, base: 14, listW: 370, narrowW: 370, sideH: 560, stackH: 720, agendaH: 660)
        }
    }
}

enum PanelMetrics {
    static func weekNumberWidth(_ prefs: Prefs) -> CGFloat { prefs.weekNumbers ? 22 : 0 }

    static func calendarWidth(_ prefs: Prefs) -> CGFloat {
        let d = Den.of(prefs.density)
        return 7 * d.cell + 2 * d.pad + weekNumberWidth(prefs)
    }

    static func size(_ prefs: Prefs) -> CGSize {
        let d = Den.of(prefs.density)
        let timeWide: CGFloat = Fmt.uses12Hour ? 18 : 0
        switch prefs.layout {
        case .side: return CGSize(width: calendarWidth(prefs) + d.listW + timeWide, height: d.sideH)
        case .stacked: return CGSize(width: max(d.narrowW + timeWide, calendarWidth(prefs)), height: d.stackH)
        case .agenda: return CGSize(width: max(d.narrowW + timeWide, calendarWidth(prefs)), height: d.agendaH)
        }
    }
}
