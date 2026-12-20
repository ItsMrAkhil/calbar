import AppKit
import SwiftUI

/// What the panel is showing: the selected day, the month on screen, the search.
@MainActor
final class PanelModel: ObservableObject {
    @Published var selected = Calendar.current.startOfDay(for: Date())
    @Published var month = PanelModel.firstOfMonth(Date())
    @Published var query = "" { didSet { if query != oldValue { expanded = nil } } }
    @Published var expanded: String?
    @Published var showMonth = false
    @Published var toast: String?
    @Published var searchFocused = false

    var close: () -> Void = {}
    var openSettings: () -> Void = {}
    private var toastWork: DispatchWorkItem?

    static func firstOfMonth(_ d: Date) -> Date {
        let c = Calendar.current
        return c.date(from: c.dateComponents([.year, .month], from: d)) ?? d
    }

    func select(_ d: Date) {
        let day = Calendar.current.startOfDay(for: d)
        selected = day
        expanded = nil
        let m = Self.firstOfMonth(day)
        if m != month { month = m }
        Store.shared.ensureRange(around: day)
    }

    func move(_ days: Int) {
        if let d = Calendar.current.date(byAdding: .day, value: days, to: selected) { select(d) }
    }

    func shiftMonth(_ n: Int) {
        guard let m = Calendar.current.date(byAdding: .month, value: n, to: month) else { return }
        month = m
        Store.shared.ensureRange(around: m)
    }

    func goToday() { select(Store.shared.now) }

    func reset() {
        query = ""
        expanded = nil
        showMonth = false
        select(Date())
    }

    func flash(_ text: String) {
        toast = text
        toastWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.toast = nil }
        toastWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
    }

    func join(_ e: CalEvent) {
        Store.shared.join(e)
        close()
    }

    func copyLink(_ e: CalEvent) {
        guard let link = e.meeting else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(link.url.absoluteString, forType: .string)
        flash("Copied the \(link.service.rawValue) link")
    }

    func open(_ e: CalEvent) {
        Store.shared.openInCalendar(e)
        close()
    }
}

struct PanelView: View {
    @ObservedObject var store: Store
    @ObservedObject var model: PanelModel
    /// Snapshot pictures can't show what's behind the window: draw Glass on its solid colour.
    var solid = false

    @Environment(\.colorScheme) private var scheme
    @FocusState private var searchFocus: Bool

    private var prefs: Prefs { store.prefs }

    var body: some View {
        let s = PanelStyle.make(prefs.look, dark: scheme == .dark)
        let d = Den.of(prefs.density)
        let size = PanelMetrics.size(prefs)
        VStack(spacing: 0) {
            if store.macAccess != .granted && prefs.accounts.isEmpty {
                ConnectState(store: store, s: s)
            } else {
                content(s, d)
            }
            footer(s, d)
        }
        .font(.system(size: d.base))
        .foregroundStyle(s.fg)
        .frame(width: size.width, height: size.height)
        .background {
            ZStack {
                if s.blur && !solid { VisualEffect(material: .popover) }
                (solid ? s.panelSolid : s.panelBg)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: s.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: s.radius, style: .continuous).strokeBorder(s.border, lineWidth: 1))
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                Text(toast).font(.system(size: 12, weight: .medium))
                    .foregroundStyle(s.panelSolid)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 8).fill(s.fg))
                    .shadow(color: .black.opacity(0.2), radius: 10, y: 6)
                    .padding(.bottom, 54)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .onChange(of: model.searchFocused) { searchFocus = $0 }
        .onChange(of: searchFocus) { if model.searchFocused != $0 { model.searchFocused = $0 } }
    }

    // MARK: Layouts

    @ViewBuilder private func content(_ s: PanelStyle, _ d: Den) -> some View {
        let next = store.nextEvent()
        switch prefs.layout {
        case .side:
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    header(s, d, showGrid: true)
                    MonthGrid(store: store, model: model, s: s, d: d)
                    Spacer(minLength: 12)
                    if let next { NextCard(event: next, store: store, model: model, s: s, wide: false) }
                }
                .padding(d.pad)
                .frame(width: PanelMetrics.calendarWidth(prefs))
                .frame(maxHeight: .infinity)
                .overlay(alignment: .trailing) { Rectangle().fill(s.line).frame(width: 1) }
                VStack(spacing: 0) {
                    if model.query.trimmingCharacters(in: .whitespaces).isEmpty { dayHeader(s, d) }
                    AgendaList(store: store, model: model, s: s, d: d, hideFirstHeading: true)
                }
                .frame(width: PanelMetrics.size(prefs).width - PanelMetrics.calendarWidth(prefs))
            }
        case .stacked:
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    header(s, d, showGrid: true)
                    MonthGrid(store: store, model: model, s: s, d: d)
                }
                .padding(.horizontal, d.pad).padding(.top, d.pad).padding(.bottom, (d.pad * 0.75).rounded())
                .hairline(.bottom, s.line)
                AgendaList(store: store, model: model, s: s, d: d, hideFirstHeading: false)
            }
        case .agenda:
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    header(s, d, showGrid: model.showMonth)
                    if model.showMonth {
                        MonthGrid(store: store, model: model, s: s, d: d)
                    } else {
                        WeekStrip(store: store, model: model, s: s, d: d)
                    }
                }
                .padding(.horizontal, d.pad).padding(.top, d.pad).padding(.bottom, 12)
                if let next {
                    NextCard(event: next, store: store, model: model, s: s, wide: true).padding(.horizontal, d.pad)
                }
                AgendaList(store: store, model: model, s: s, d: d, hideFirstHeading: false)
            }
        }
    }

    private func header(_ s: PanelStyle, _ d: Den, showGrid: Bool) -> some View {
        let shown = showGrid ? model.month : model.selected
        let name = s.uppercase ? Fmt.monthShort(shown).uppercased() : Fmt.monthName(shown)
        return HStack(spacing: 8) {
            (Text(name).font(.system(size: s.titleSize, weight: s.titleWeight, design: s.display)).tracking(s.titleTracking)
             + Text(" " + Fmt.year(shown)).font(.system(size: s.titleSize * 0.8, weight: .regular, design: s.display)).foregroundColor(s.muted))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .layoutPriority(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            HStack(spacing: 2) {
                if prefs.layout == .agenda {
                    IconButton(symbol: "calendar", label: model.showMonth ? "Show the week" : "Show the month", s: s,
                               on: model.showMonth) {
                        model.showMonth.toggle()
                        model.month = PanelModel.firstOfMonth(model.selected)
                    }
                }
                IconButton(symbol: "chevron.left", label: showGrid ? "Previous month" : "Previous week", s: s, width: 26) {
                    if showGrid { model.shiftMonth(-1) } else { model.move(-7) }
                }
                Button { model.goToday() } label: {
                    Text(s.uppercase ? "TODAY" : "Today").font(.system(size: 12, weight: .medium, design: s.num))
                        .padding(.horizontal, 8).frame(height: 28).contentShape(Rectangle())
                }
                .buttonStyle(HoverStyle())
                IconButton(symbol: "chevron.right", label: showGrid ? "Next month" : "Next week", s: s, width: 26) {
                    if showGrid { model.shiftMonth(1) } else { model.move(7) }
                }
            }
            .fixedSize()
            .foregroundStyle(s.muted)
        }
        .frame(minHeight: 30)
        .padding(.bottom, 10)
    }

    private func dayHeader(_ s: PanelStyle, _ d: Den) -> some View {
        let sel = model.selected
        let isToday = Calendar.current.isDate(sel, inSameDayAs: store.now)
        let sameYear = Calendar.current.component(.year, from: sel) == Calendar.current.component(.year, from: store.now)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(s.uppercase ? Fmt.weekdayShort(sel).uppercased() : Fmt.weekday(sel))
                .font(.system(size: s.bigDaySize, weight: s.bigDayWeight, design: s.display)).tracking(s.titleTracking)
            Text(sameYear ? Fmt.dayMonth(sel) : Fmt.dayMonthYear(sel))
                .font(.system(size: 12.5, design: s.num)).foregroundStyle(s.muted)
                .textCase(s.uppercase ? .uppercase : nil)
            Spacer(minLength: 0)
            if isToday {
                Text("TODAY").font(.system(size: 11, weight: .semibold, design: s.num)).tracking(0.66).foregroundStyle(s.accentText)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, d.pad).padding(.top, d.pad).padding(.bottom, 6)
        .frame(minHeight: 30)
        .accessibilityElement(children: .combine)
    }

    private func footer(_ s: PanelStyle, _ d: Den) -> some View {
        HStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium)).accessibilityHidden(true)
                TextField("Search events", text: $model.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .foregroundStyle(s.fg)
                    .focused($searchFocus)
                    .accessibilityLabel("Search events")
                if !model.query.isEmpty {
                    Button { model.query = "" } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: s.inputRadius, style: .continuous).fill(s.surface))
            .foregroundStyle(s.muted)
            if prefs.layout == .side {
                HStack(spacing: 10) {
                    HStack(spacing: 4) { Kbd(text: "↵", s: s); Text("join next") }
                    HStack(spacing: 4) { Kbd(text: "←→", s: s); Text("days") }
                }
                .font(.system(size: 11))
                .foregroundStyle(s.muted)
                .padding(.horizontal, 4)
                .fixedSize()
                .accessibilityHidden(true)
            }
            IconButton(symbol: "arrow.up.forward.app", label: "Open Calendar", s: s) {
                store.openCalendarApp()
                model.close()
            }
            .foregroundStyle(s.muted)
            IconButton(symbol: "gearshape", label: "Settings", s: s) { model.openSettings() }
                .foregroundStyle(s.muted)
        }
        .padding(.horizontal, d.pad / 2).padding(.vertical, 8)
        .hairline(.top, s.line)
    }
}

// MARK: - Month

struct MonthGrid: View {
    @ObservedObject var store: Store
    @ObservedObject var model: PanelModel
    let s: PanelStyle
    let d: Den

    var body: some View {
        let cal = calendarWithWeekStart(store.prefs.weekStart)
        let first = model.month
        let offset = (cal.component(.weekday, from: first) - store.prefs.weekStart + 7) % 7
        let start = cal.date(byAdding: .day, value: -offset, to: first)!
        let days = (0..<42).map { cal.date(byAdding: .day, value: $0, to: start)! }
        let colors = dayColors(days, store: store)
        let weekNums = store.prefs.weekNumbers
        let edge = s.grid ? s.line : Color.clear
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if weekNums { Color.clear.frame(width: 22, height: 1) }
                ForEach(Array(weekdayLabels(cal, letters: s.weekdayLetters, upper: s.uppercase).enumerated()), id: \.offset) { _, l in
                    Text(l).font(.system(size: 11, weight: .medium, design: s.num)).tracking(0.2)
                        .foregroundStyle(s.muted).frame(maxWidth: .infinity).padding(.vertical, 4)
                }
            }
            .padding(.bottom, 2)
            .accessibilityHidden(true)
            VStack(spacing: 0) {
                ForEach(0..<6, id: \.self) { row in
                    HStack(spacing: 0) {
                        if weekNums {
                            Text("\(isoWeek(days[row * 7]))").font(.system(size: 10, weight: .medium, design: s.num)).monospacedDigit()
                                .foregroundStyle(s.muted.opacity(0.8)).frame(width: 22)
                                .accessibilityLabel("Week \(isoWeek(days[row * 7]))")
                        }
                        ForEach(0..<7, id: \.self) { col in
                            let day = days[row * 7 + col]
                            DayCell(day: day, inMonth: cal.isDate(day, equalTo: first, toGranularity: .month),
                                    isToday: cal.isDate(day, inSameDayAs: store.now), isSelected: cal.isDate(day, inSameDayAs: model.selected),
                                    colors: colors[row * 7 + col], count: store.events(on: day).count, s: s, d: d, compactStack: false) {
                                model.select(day)
                            }
                            .frame(height: d.cell)
                            .overlay(alignment: .trailing) { Rectangle().fill(edge).frame(width: 1) }
                            .overlay(alignment: .bottom) { Rectangle().fill(edge).frame(height: 1) }
                        }
                    }
                }
            }
            .overlay(alignment: .top) { Rectangle().fill(edge).frame(height: 1).padding(.leading, weekNums ? 22 : 0) }
            .overlay(alignment: .leading) { Rectangle().fill(edge).frame(width: 1).padding(.leading, weekNums ? 22 : 0) }
        }
    }
}

struct WeekStrip: View {
    @ObservedObject var store: Store
    @ObservedObject var model: PanelModel
    let s: PanelStyle
    let d: Den

    var body: some View {
        let cal = calendarWithWeekStart(store.prefs.weekStart)
        let offset = (cal.component(.weekday, from: model.selected) - store.prefs.weekStart + 7) % 7
        let start = cal.date(byAdding: .day, value: -offset, to: model.selected)!
        let days = (0..<7).map { cal.date(byAdding: .day, value: $0, to: start)! }
        let colors = dayColors(days, store: store)
        let labels = weekdayLabels(cal, letters: s.weekdayLetters, upper: s.uppercase)
        HStack(spacing: 2) {
            ForEach(0..<7, id: \.self) { i in
                VStack(spacing: 5) {
                    Text(labels[i]).font(.system(size: 11, weight: .medium, design: s.num)).foregroundStyle(s.muted)
                        .accessibilityHidden(true)
                    DayCell(day: days[i], inMonth: true, isToday: cal.isDate(days[i], inSameDayAs: store.now),
                            isSelected: cal.isDate(days[i], inSameDayAs: model.selected), colors: colors[i],
                            count: store.events(on: days[i]).count, s: s, d: d, compactStack: true) {
                        model.select(days[i])
                    }
                }
                .padding(.top, 4).padding(.bottom, 6)
                .frame(maxWidth: .infinity)
            }
        }
    }
}

struct DayCell: View {
    let day: Date
    let inMonth: Bool
    let isToday: Bool
    let isSelected: Bool
    let colors: [Color]
    let count: Int
    let s: PanelStyle
    let d: Den
    /// In the week strip: the day and its dots, no extra height.
    let compactStack: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: compactStack ? 5 : 4) {
                if let r = s.cellRadius {
                    number(RoundedRectangle(cornerRadius: r, style: .continuous))
                } else {
                    number(Circle())
                }
                HStack(spacing: 2) {
                    ForEach(colors.indices, id: \.self) { i in
                        RoundedRectangle(cornerRadius: s.dotRadius).fill(colors[i]).frame(width: 4, height: 4)
                    }
                }
                .frame(height: 4)
            }
            .frame(maxWidth: .infinity, maxHeight: compactStack ? nil : .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var label: String {
        let events = count == 0 ? "no events" : count == 1 ? "1 event" : "\(count) events"
        return Fmt.weekday(day) + " " + Fmt.dayMonth(day) + ", " + events
    }

    private func number<S: InsettableShape>(_ shape: S) -> some View {
        let bg: Color = isToday ? s.accent : (isSelected && s.selection == .soft ? s.accentSoft : .clear)
        let fg: Color = isToday ? s.accentFg : (isSelected && s.selection == .soft ? s.accentText : (inMonth ? s.fg : s.muted))
        return Text("\(Calendar.current.component(.day, from: day))")
            .font(s.numFont(d.dayFont, isToday || isSelected ? .semibold : .regular))
            .foregroundStyle(fg)
            .frame(width: d.num, height: d.num)
            .background(shape.fill(bg))
            .overlay {
                // Every ring is drawn inside the number's shape, so it never reaches the dots.
                if isSelected && isToday {
                    shape.inset(by: 2.75).stroke(s.panelSolid, lineWidth: 1.5)
                } else if isSelected && s.selection == .ring {
                    shape.inset(by: 0.75).stroke(s.fg, lineWidth: 1.5)
                } else if isSelected && s.selection == .outline {
                    shape.inset(by: 0.5).stroke(s.fg, lineWidth: 1)
                }
            }
    }
}

// MARK: - Next

struct NextCard: View {
    let event: CalEvent
    @ObservedObject var store: Store
    @ObservedObject var model: PanelModel
    let s: PanelStyle
    let wide: Bool

    var body: some View {
        let detail = Fmt.range(event) + (event.meeting.map { " · " + $0.service.rawValue } ?? (event.location.isEmpty ? "" : " · " + event.location))
        Group {
            if wide {
                HStack(spacing: 12) {
                    info(detail)
                    if event.meeting != nil {
                        JoinButton(title: "Join", s: s, height: 30) { model.join(event) }
                            .accessibilityLabel("Join " + event.title)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    info(detail)
                    if let m = event.meeting {
                        HStack(spacing: 8) {
                            JoinButton(title: "Join " + m.service.rawValue, s: s, height: 28) { model.join(event) }
                            if store.meetingToJoin()?.id == event.id {
                                Kbd(text: "↵", s: s).font(.system(size: 11)).foregroundStyle(s.muted).accessibilityHidden(true)
                            }
                        }
                        .padding(.top, 10)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: s.cardRadius, style: .continuous).fill(s.cardBg))
        .overlay(RoundedRectangle(cornerRadius: s.cardRadius, style: .continuous).strokeBorder(s.grid ? s.line : .clear, lineWidth: 1))
    }

    private func info(_ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text("NEXT").font(.system(size: 11, weight: .semibold, design: s.num)).tracking(0.66)
                    .foregroundStyle(s.chipFg)
                    .padding(.horizontal, s.chipBlock ? 6 : 0).padding(.vertical, s.chipBlock ? 2 : 0)
                    .background(RoundedRectangle(cornerRadius: 3).fill(s.chipBg))
                Text(Fmt.whenNext(event, now: store.now)).font(.system(size: 11.5, design: s.num)).foregroundStyle(s.muted)
            }
            .padding(.bottom, wide ? 4 : 6)
            Text(event.title).font(.system(size: s.cardTitleSize, weight: .medium, design: s.cardTitleDesign)).lineLimit(1)
            Text(detail).font(s.numFont(12)).foregroundStyle(s.muted).lineLimit(1).padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Agenda

struct AgendaList: View {
    @ObservedObject var store: Store
    @ObservedObject var model: PanelModel
    let s: PanelStyle
    let d: Den
    let hideFirstHeading: Bool

    private struct Group: Identifiable {
        let day: Date
        let events: [CalEvent]
        let showHeading: Bool
        let withNow: Bool
        var id: Date { day }
    }

    var body: some View {
        let q = model.query.trimmingCharacters(in: .whitespaces)
        let groups = q.isEmpty ? dayGroups() : searchGroups(q)
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    if groups.isEmpty && !q.isEmpty {
                        Text("No upcoming events match “\(q)”").foregroundStyle(s.muted)
                            .padding(.horizontal, d.pad / 2).padding(.vertical, 8)
                    }
                    ForEach(groups) { g in
                        if g.showHeading {
                            let label = Fmt.dayLabel(g.day, now: store.now)
                            HStack(alignment: .firstTextBaseline) {
                                Text(label.head)
                                Spacer()
                                Text(label.sub).fontWeight(.regular)
                            }
                            .font(.system(size: s.headSize, weight: .semibold, design: s.headUpper && s.look == .mono ? .monospaced : .default))
                            .tracking(s.headTracking)
                            .textCase(s.headUpper ? .uppercase : nil)
                            .foregroundStyle(s.muted)
                            .padding(.horizontal, d.pad / 2).padding(.top, 12).padding(.bottom, 4)
                            .accessibilityAddTraits(.isHeader)
                        }
                        if g.events.isEmpty {
                            Text("Nothing scheduled").foregroundStyle(s.muted).padding(.horizontal, d.pad / 2).padding(.vertical, 8)
                        }
                        rows(g)
                    }
                }
                .padding(.horizontal, d.pad / 2).padding(.top, 2).padding(.bottom, d.pad / 2)
            }
            .onChange(of: model.expanded) { id in
                if let id { withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(id) } }
            }
        }
    }

    @ViewBuilder private func rows(_ g: Group) -> some View {
        let now = store.now
        let isToday = Calendar.current.isDate(g.day, inSameDayAs: now)
        let nowIndex: Int? = g.withNow && isToday ? (g.events.firstIndex { !$0.isAllDay && $0.start >= now } ?? g.events.count) : nil
        let next = store.nextEvent()
        ForEach(Array(g.events.enumerated()), id: \.element.id) { i, e in
            if nowIndex == i { NowLine(now: now, s: s, d: d) }
            EventRow(event: e, day: g.day, store: store, model: model, s: s, d: d, isNext: next?.id == e.id)
                .id(e.id)
        }
        if nowIndex == g.events.count && !g.events.isEmpty { NowLine(now: now, s: s, d: d) }
    }

    /// From the selected day: up to four days that have events, within two weeks.
    private func dayGroups() -> [Group] {
        let cal = Calendar.current
        var out: [Group] = []
        for i in 0..<14 where out.count < 4 {
            guard let day = cal.date(byAdding: .day, value: i, to: model.selected) else { continue }
            let list = store.events(on: day)
            if i > 0 && list.isEmpty { continue }
            out.append(Group(day: day, events: list, showHeading: !(hideFirstHeading && i == 0), withNow: true))
        }
        return out
    }

    private func searchGroups(_ q: String) -> [Group] {
        let cal = Calendar.current
        let found = store.search(q)
        var out: [Group] = []
        let today = cal.startOfDay(for: store.now)
        for i in 0..<60 where out.count < 8 {
            guard let day = cal.date(byAdding: .day, value: i, to: today) else { continue }
            let list = found.filter { $0.occurs(on: day, calendar: cal) }
            if !list.isEmpty { out.append(Group(day: day, events: list, showHeading: true, withNow: false)) }
        }
        return out
    }
}

struct NowLine: View {
    let now: Date
    let s: PanelStyle
    let d: Den

    var body: some View {
        HStack(spacing: 6) {
            Text(Fmt.time(now)).font(s.numFont(11, .semibold)).frame(width: timeColumnWidth(s, d), alignment: .leading)
            RoundedRectangle(cornerRadius: 1).frame(height: 1.5)
        }
        .foregroundStyle(s.now)
        .padding(.horizontal, d.pad / 2).padding(.vertical, 1)
        .accessibilityLabel("Now, " + Fmt.time(now))
    }
}

struct EventRow: View {
    let event: CalEvent
    let day: Date
    @ObservedObject var store: Store
    @ObservedObject var model: PanelModel
    let s: PanelStyle
    let d: Den
    let isNext: Bool

    var body: some View {
        let now = store.now
        let past = event.end <= now || (event.isAllDay && Calendar.current.startOfDay(for: now) > day)
        let live = event.isLive(now)
        let expanded = model.expanded == event.id
        let cal = store.calendar(event.calendarID)
        let color = Color(nsColor: store.color(event))
        let badge: String? = live ? "now" : (isNext && Calendar.current.isDate(event.start, inSameDayAs: now)
            ? "in " + Fmt.duration(minutes: Fmt.minutes(from: now, to: event.start)) : nil)
        let joinable = event.meeting != nil && !past
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Button { model.expanded = expanded ? nil : event.id } label: {
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(timeLabel)
                            if d.showEnd && !event.isAllDay && startsToday { Text(Fmt.time(event.end)).foregroundStyle(s.muted) }
                        }
                        .font(s.numFont(d.timeFont))
                        .foregroundStyle(past ? s.muted : s.fg)
                        .frame(width: timeColumnWidth(s, d), alignment: .leading)
                        RoundedRectangle(cornerRadius: s.markRadius).fill(color)
                            .frame(width: s.mark.width, height: s.mark.height).padding(.top, s.markTop)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(event.title).font(.system(size: d.titleFont, weight: .medium))
                                .foregroundStyle(past ? s.muted : s.fg).lineLimit(1)
                            if d.showSub { Text(subtitle(cal)).font(.system(size: d.subFont)).foregroundStyle(s.muted).lineLimit(1) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if let badge {
                            Text(badge).font(.system(size: 11, weight: .semibold, design: s.num)).foregroundStyle(s.accentText)
                                .lineLimit(1).fixedSize().padding(.top, 2)
                        }
                    }
                    .padding(.vertical, d.rowPadY).padding(.horizontal, d.pad / 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(HoverStyle(radius: s.rowRadius))
                .accessibilityLabel(accessibilityText(cal, badge: badge))
                .accessibilityHint(expanded ? "Hides details" : "Shows details")
                if joinable {
                    JoinButton(title: "Join", s: s, height: 24) { model.join(event) }
                        .padding(.trailing, d.pad / 2)
                        .accessibilityLabel("Join \(event.title) on \(event.meeting!.service.rawValue)")
                }
            }
            if expanded { details(cal, color: color, joinable: joinable) }
        }
        .background(RoundedRectangle(cornerRadius: s.rowRadius, style: .continuous).fill(expanded ? s.surface : .clear))
    }

    @ViewBuilder private func joinButton(_ joinable: Bool) -> some View {
        if joinable, let m = event.meeting {
            JoinButton(title: "Join " + m.service.rawValue, s: s, height: 26) { model.join(event) }
        }
    }

    private var openButton: some View { OutlineButton(title: "Open in Calendar", s: s) { model.open(event) } }

    @ViewBuilder private var copyButton: some View {
        if event.meeting != nil { OutlineButton(title: "Copy link", s: s) { model.copyLink(event) } }
    }

    private var startsToday: Bool { Calendar.current.isDate(event.start, inSameDayAs: day) }

    private var timeLabel: String {
        if event.isAllDay { return "All day" }
        if startsToday { return Fmt.time(event.start) }
        let dayEnd = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: day))!
        return event.end >= dayEnd ? "All day" : "to " + Fmt.time(event.end)
    }

    private func subtitle(_ cal: CalendarInfo?) -> String {
        let name = cal?.title ?? ""
        if event.isAllDay { return name }
        let lead = event.meeting?.service.rawValue ?? event.location
        return lead.isEmpty ? name : lead + " · " + name
    }

    private func accessibilityText(_ cal: CalendarInfo?, badge: String?) -> String {
        var parts = [event.title, event.isAllDay ? "all day" : Fmt.range(event)]
        if let cal { parts.append(cal.title) }
        if let badge { parts.append(badge) }
        return parts.joined(separator: ", ")
    }

    private func details(_ cal: CalendarInfo?, color: Color, joinable: Bool) -> some View {
        let indent = d.pad / 2 + timeColumnWidth(s, d) + 10 + s.mark.width + 10
        let minutes = Int(event.end.timeIntervalSince(event.start) / 60)
        let when = event.isAllDay
            ? "All day, " + Fmt.weekday(day) + " " + Fmt.dayMonth(day)
            : Fmt.range(event) + " · " + Fmt.duration(minutes: minutes)
        let account = cal.map { $0.source == .mac ? ($0.account.isEmpty ? "Mac Calendar" : $0.account) : $0.source.shortTitle } ?? ""
        return VStack(alignment: .leading, spacing: 5) {
            Label { Text(when).monospacedDigit() } icon: { Image(systemName: "clock") }
            Label { Text((cal?.title ?? "") + (account.isEmpty ? "" : " · " + account)) } icon: {
                Circle().fill(color).frame(width: 8, height: 8).frame(width: 13)
            }
            if !event.location.isEmpty {
                Label { Text(event.location).lineLimit(2) } icon: { Image(systemName: "mappin.and.ellipse") }
            }
            // All three on one line when they fit, else Copy link goes below.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { joinButton(joinable); openButton; copyButton }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) { joinButton(joinable); openButton }
                    copyButton
                }
            }
            .padding(.top, 6)
        }
        .labelStyle(DetailLabelStyle())
        .font(.system(size: 12))
        .foregroundStyle(s.muted)
        .padding(.leading, indent).padding(.trailing, d.pad / 2).padding(.bottom, 12)
    }
}

// MARK: - Empty

/// Nothing connected yet, or Mac Calendar access turned off with nothing else connected.
struct ConnectState: View {
    @ObservedObject var store: Store
    let s: PanelStyle

    var body: some View {
        let denied = store.macAccess == .denied
        VStack(spacing: 10) {
            Spacer(minLength: 0)
            Image(systemName: denied ? "calendar.badge.exclamationmark" : "calendar")
                .font(.system(size: 30, weight: .regular)).foregroundStyle(s.accentText)
                .accessibilityHidden(true)
            Text(denied ? "Mac Calendar access is off" : "Connect a calendar")
                .font(.system(size: 15, weight: .semibold))
            Text(denied
                 ? "Turn on Calbar in System Settings → Privacy & Security → Calendars, or sign in to Google or Microsoft directly."
                 : "Calbar shows events from Mac Calendar, Google and Microsoft 365. Pick one or all three.")
                .font(.system(size: 12.5)).foregroundStyle(s.muted).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 280)
            VStack(spacing: 6) {
                row("Mac Calendar", button: denied ? "Open Settings" : "Allow Access") { store.requestMacAccess() }
                row("Google Calendar", button: store.signingIn == .google ? "Cancel" : "Sign In") {
                    if store.signingIn == .google { store.cancelSignIn() } else { store.signIn(.google) }
                }
                row("Microsoft 365 and Outlook", button: store.signingIn == .microsoft ? "Cancel" : "Sign In") {
                    if store.signingIn == .microsoft { store.cancelSignIn() } else { store.signIn(.microsoft) }
                }
            }
            .frame(maxWidth: 300)
            .padding(.top, 8)
            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func row(_ title: String, button: String, action: @escaping () -> Void) -> some View {
        HStack {
            Text(title).font(.system(size: 13, weight: .medium))
            Spacer()
            OutlineButton(title: button, s: s, action: action)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: s.cardRadius, style: .continuous).fill(s.surface))
    }
}

// MARK: - Pieces

struct HoverStyle: ButtonStyle {
    var radius: CGFloat = 6
    func makeBody(configuration: Configuration) -> some View { HoverBody(configuration: configuration, radius: radius) }

    private struct HoverBody: View {
        let configuration: Configuration
        let radius: CGFloat
        @State private var hover = false
        var body: some View {
            configuration.label
                .background(RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color.gray.opacity(configuration.isPressed ? 0.24 : hover ? 0.14 : 0)))
                .onHover { hover = $0 }
        }
    }
}

struct IconButton: View {
    let symbol: String
    let label: String
    let s: PanelStyle
    var width: CGFloat = 28
    var on = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .medium))
                .frame(width: width, height: 28)
                .background(RoundedRectangle(cornerRadius: 6).fill(on ? Color.gray.opacity(0.16) : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(HoverStyle())
        .help(label)
        .accessibilityLabel(label)
    }
}

struct JoinButton: View {
    let title: String
    let s: PanelStyle
    var height: CGFloat = 24
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(s.look == .mono ? title.uppercased() : title)
                .font(.system(size: 12, weight: .semibold, design: s.look == .mono ? .monospaced : .default))
                .foregroundStyle(s.joinFg)
                .padding(.horizontal, height >= 28 ? 14 : 10)
                .frame(height: height)
                .background(RoundedRectangle(cornerRadius: min(s.joinRadius, height / 2), style: .circular).fill(s.joinBg))
                .overlay(RoundedRectangle(cornerRadius: min(s.joinRadius, height / 2), style: .circular).strokeBorder(s.joinBorder, lineWidth: 1))
                .fixedSize()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct OutlineButton: View {
    let title: String
    let s: PanelStyle
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(s.fg)
                .padding(.horizontal, 12).frame(height: 26)
                .overlay(RoundedRectangle(cornerRadius: min(s.joinRadius, 13), style: .circular).strokeBorder(s.line, lineWidth: 1))
                .fixedSize()
                .contentShape(Rectangle())
        }
        .buttonStyle(HoverStyle(radius: min(s.joinRadius, 13)))
    }
}

struct Kbd: View {
    let text: String
    let s: PanelStyle
    var body: some View {
        Text(text).padding(.horizontal, 5).padding(.vertical, 1)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(s.line, lineWidth: 1))
    }
}

struct DetailLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 7) {
            configuration.icon.frame(width: 13).font(.system(size: 11))
            configuration.title
        }
    }
}

func timeColumnWidth(_ s: PanelStyle, _ d: Den) -> CGFloat { d.timeW + s.timeExtra + (Fmt.uses12Hour ? 18 : 0) }

func calendarWithWeekStart(_ weekStart: Int) -> Calendar {
    var c = Calendar.current
    c.firstWeekday = weekStart
    return c
}

/// The ISO week of a row of seven days, whatever day the row starts on: the week its Thursday is in.
func isoWeek(_ rowStart: Date) -> Int {
    let iso = Calendar(identifier: .iso8601)
    let toThursday = (5 - Calendar.current.component(.weekday, from: rowStart) + 7) % 7
    let thursday = Calendar.current.date(byAdding: .day, value: toThursday, to: rowStart) ?? rowStart
    return iso.component(.weekOfYear, from: thursday)
}

/// Weekday labels from the week's first day, with 1, 2 or 3 letters.
func weekdayLabels(_ cal: Calendar, letters: Int, upper: Bool) -> [String] {
    let symbols: [String]
    switch letters {
    case 1: symbols = cal.veryShortStandaloneWeekdaySymbols
    case 2: symbols = cal.shortStandaloneWeekdaySymbols.map { String($0.prefix(2)) }
    default: symbols = cal.shortStandaloneWeekdaySymbols
    }
    let start = cal.firstWeekday - 1
    let ordered = (0..<7).map { symbols[(start + $0) % 7] }
    return upper ? ordered.map { $0.uppercased() } : ordered
}

/// Up to three calendar colours per day, for the dots under the day numbers.
@MainActor
func dayColors(_ days: [Date], store: Store) -> [[Color]] {
    guard let first = days.first, let last = days.last,
          let end = Calendar.current.date(byAdding: .day, value: 1, to: last) else { return days.map { _ in [] } }
    let candidates = store.events.filter { $0.start < end && $0.end > first }
    return days.map { day in
        var hexes: [String] = []
        for e in candidates where e.occurs(on: day) {
            let hex = store.calendar(e.calendarID)?.colorHex ?? "#8E8E93"
            if !hexes.contains(hex) { hexes.append(hex) }
            if hexes.count == 3 { break }
        }
        return hexes.map { Color(hex: $0) }
    }
}
