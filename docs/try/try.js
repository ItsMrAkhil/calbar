// The hands-on demos on Calbar's website, one idea each:
//   #try-panel    the panel under its menu bar item: pick days, search, join a meeting
//   #try-style    Glass, Paper or Mono, light or dark, three layouts, four menu bar texts
//   #try-sources  Mac Calendar, Google and Microsoft 365 together, each event shown once
// Events are made up, and placed around the visitor's own today, at 9:48 in the morning.
(function () {
  "use strict";

  // ---------- Dates ----------

  const sod = (d) => new Date(d.getFullYear(), d.getMonth(), d.getDate());
  const addDays = (d, n) => new Date(d.getFullYear(), d.getMonth(), d.getDate() + n);
  const at = (d, h, m) => new Date(d.getFullYear(), d.getMonth(), d.getDate(), h, m);
  const same = (a, b) => a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
  const monthOf = (d) => new Date(d.getFullYear(), d.getMonth(), 1);
  const key = (d) => `${d.getFullYear()}-${d.getMonth() + 1}-${d.getDate()}`;
  const fromKey = (k) => { const [y, m, d] = k.split("-").map(Number); return new Date(y, m - 1, d); };
  const TODAY = sod(new Date());
  const NOW = at(TODAY, 9, 48);

  const F = (o) => new Intl.DateTimeFormat(undefined, o);
  const fTime = F({ hour: "numeric", minute: "2-digit" });
  const fMonth = F({ month: "long" });
  const fWdLong = F({ weekday: "long" });
  const fWdShort = F({ weekday: "short" });
  const fDayMonth = F({ day: "numeric", month: "long" });
  const fShortDate = F({ weekday: "short", day: "numeric", month: "short" });
  const time = (d) => fTime.format(d);
  const minsBetween = (a, b) => Math.max(0, Math.ceil((b - a) / 60000));
  const dur = (m) => { const h = Math.floor(m / 60), r = m % 60; return h === 0 ? `${r} min` : r === 0 ? `${h} hr` : `${h} hr ${r} min`; };
  const durShort = (m) => { const h = Math.floor(m / 60), r = m % 60; return h === 0 ? `${r}m` : r === 0 ? `${h}h` : `${h}h ${r}m`; };
  const short = (t) => (t.length > 20 ? t.slice(0, 19).trim() + "…" : t);

  // ---------- Made-up calendars and events (the app's Demo.swift) ----------

  const CALS = {
    work: { name: "Work", color: "#3B82F6", from: ["google", "mac"] },
    client: { name: "Contoso", color: "#8B5CF6", from: ["microsoft"] },
    personal: { name: "Personal", color: "#F59E0B", from: ["mac"] },
    family: { name: "Family", color: "#14B8A6", from: ["mac"] },
    hol: { name: "Holidays", color: "#94A3B8", from: ["mac"] },
  };
  const MEET = { meet: "Google Meet", zoom: "Zoom", teams: "Teams" };
  const APP = { meet: "Google Meet in your browser", zoom: "the Zoom app", teams: "Microsoft Teams" };

  const EVENTS = (() => {
    const out = [];
    let n = 0;
    const add = (day, s, e, title, cal, meet, place) => {
      const base = addDays(TODAY, day);
      const hm = (x) => x.split(":").map(Number);
      n += 1;
      if (s) {
        out.push({ id: "e" + n, title, cal, meet: meet || null, place: place || "", allDay: false,
                   start: at(base, ...hm(s)), end: at(base, ...hm(e)) });
      } else {
        out.push({ id: "e" + n, title, cal, meet: null, place: "", allDay: true, start: base, end: addDays(base, 1) });
      }
    };
    for (let d = -35; d <= 45; d++) {
      const wd = addDays(TODAY, d).getDay();
      if (wd >= 1 && wd <= 5) add(d, "10:00", "10:15", "Daily standup", "work", "meet");
    }
    add(0, null, null, "Sam's birthday", "family");
    add(0, "08:30", "09:15", "Morning run", "personal", null, "Cubbon Park");
    add(0, "11:30", "12:30", "Design review: calendar panel", "client", "teams");
    add(0, "13:00", "14:00", "Lunch with Priya", "personal", null, "Church Street");
    add(0, "15:00", "15:45", "Roadmap sync", "work", "zoom");
    add(0, "18:30", "19:00", "Pick up the cake", "family", null, "Bakery on 12th Main");
    add(1, "14:00", "15:00", "Contoso QBR", "client", "teams");
    add(1, "17:00", "17:30", "Weekly wrap-up", "work", "meet");
    add(2, "11:00", "11:45", "Haircut", "personal", null, "Studio Cuts");
    add(2, "19:30", "22:00", "Dinner at Meera's", "family", null, "Meera's place");
    add(3, "18:00", "18:30", "Call Mum", "family");
    add(4, "09:00", "09:30", "1:1 with Sam", "work", "meet");
    add(4, "16:00", "17:00", "Hiring panel", "client", "teams");
    add(5, "12:00", "13:00", "Year-end retro", "work", "zoom");
    add(6, "17:40", "19:10", "Flight to Goa", "personal", null, "Terminal 1");
    add(8, null, null, "Public holiday", "hol");
    add(-3, "09:00", "09:30", "1:1 with Sam", "work", "meet");
    add(-2, "16:00", "16:45", "Dentist", "personal", null, "Smile Dental, 2nd floor");
    add(-1, "14:00", "15:00", "Contract review", "client", "teams");
    add(-6, "13:00", "14:00", "Team lunch", "work", null, "Rooftop cafeteria");
    add(-7, "18:00", "19:00", "Yoga", "personal", null, "Studio 9");
    add(-9, "11:00", "11:30", "Vendor call", "client", "teams");
    add(-13, "19:00", "21:00", "Movie night", "family", null, "Home");
    add(14, null, null, "Year-end holiday", "hol");
    return out.sort((a, b) => a.start - b.start || (b.allDay - a.allDay) || a.title.localeCompare(b.title));
  })();

  const eventsOn = (day, list = EVENTS) => list.filter((e) => same(e.start, day));
  const nextEvent = () => EVENTS.find((e) => !e.allDay && e.start > NOW);
  const nextMeeting = () => EVENTS.find((e) => e.meet && !e.allDay && e.end > NOW);
  const sub = (e) => [e.meet ? MEET[e.meet] : e.place, CALS[e.cal].name].filter(Boolean).join(" · ");
  const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  const $ = (html) => { const t = document.createElement("template"); t.innerHTML = html.trim(); return t.content.firstElementChild; };
  const touch = matchMedia("(pointer: coarse)").matches;

  const SVG = {
    prev: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M15 6l-6 6 6 6"/></svg>',
    next: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 6l6 6-6 6"/></svg>',
    search: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="11" cy="11" r="7"/><path d="M16.5 16.5L21 21"/></svg>',
    gear: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/></svg>',
    open: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="4" y="4" width="16" height="16" rx="4"/><path d="M10 14l5-5M10.5 9H15v4.5"/></svg>',
    wifi: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><path d="M3 9.5a13 13 0 0 1 18 0M6.5 13a8 8 0 0 1 11 0M10 16.5a3 3 0 0 1 4 0"/><circle cx="12" cy="19.5" r="0.8" fill="currentColor"/></svg>',
    battery: '<svg viewBox="0 0 28 24" fill="none" stroke="currentColor" stroke-width="1.6"><rect x="2" y="7" width="21" height="10" rx="3"/><rect x="4.5" y="9.5" width="13" height="5" rx="1.2" fill="currentColor" stroke="none"/><path d="M25 10.5v3" stroke-linecap="round"/></svg>',
  };
  const calIcon = (d) => `<svg class="ico" viewBox="0 0 16 16" aria-hidden="true"><rect x="1.5" y="2.5" width="13" height="12" rx="2.5" fill="none" stroke="currentColor" stroke-width="1.3"/><path d="M1.5 6h13" stroke="currentColor" stroke-width="1.3"/><text x="8" y="12.7" text-anchor="middle" font-size="6.5" font-weight="700" fill="currentColor" font-family="-apple-system,sans-serif">${d.getDate()}</text></svg>`;

  // ---------- A demo: a small desktop drawn at a fixed size, scaled to fit its frame ----------

  function Mini(id, layouts, build) {
    const frame = document.getElementById(id);
    if (!frame) return null;
    const stage = $(`<div class="try-stage"></div>`);
    frame.append(stage);
    const tipEl = frame.parentElement.querySelector("[data-tip]");
    const m = { frame, stage, L: null, compact: null, tip: (html) => { if (tipEl) tipEl.innerHTML = `<span>${html}</span>`; } };
    m.fit = function () {
      const compact = frame.clientWidth < 560;
      if (compact !== m.compact) {
        m.compact = compact;
        m.L = Object.assign({}, compact ? layouts.compact : layouts.wide);
        // Sized before it's built, so things placed by measuring (the panel under its menu bar item) land right.
        stage.style.width = m.L.W + "px";
        stage.style.height = m.L.H + "px";
        stage.classList.toggle("compact", compact);
        build(m);
      }
      stage.style.width = m.L.W + "px";
      stage.style.height = m.L.H + "px";
      const k = Math.min(1.15, frame.clientWidth / m.L.W);
      stage.style.transform = `scale(${k})`;
      stage.style.left = Math.max(0, (frame.clientWidth - m.L.W * k) / 2) + "px";
      frame.style.height = m.L.H * k + "px";
    };
    new ResizeObserver(() => m.fit()).observe(frame);
    m.fit();
    return m;
  }

  function toast(m, html) {
    m.stage.querySelector(".t-toast")?.remove();
    const t = $(`<div class="t-toast" role="status">${html}</div>`);
    m.stage.append(t);
    clearTimeout(m.toastTimer);
    m.toastTimer = setTimeout(() => t.remove(), 2600);
  }

  // ---------- The menu bar ----------

  function menuText(mode) {
    const date = `${fWdShort.format(NOW)} ${NOW.getDate()}`;
    const e = nextEvent();
    let next = null;
    if (e && same(e.start, NOW)) {
      const mins = minsBetween(NOW, e.start);
      next = short(e.title) + (mins <= 30 ? " in " + durShort(mins) : " " + time(e.start));
    }
    const dot = next ? `<i class="dot" style="background:${CALS[e.cal].color}"></i>` : "";
    switch (mode) {
      case "date": return esc(date);
      case "next": return next ? dot + esc(next) : calIcon(NOW);
      case "icon": return calIcon(NOW);
      default: return esc(date) + (next ? `<span style="opacity:.55">·</span>${dot}${esc(next)}` : "");
    }
  }

  function menuBar(mode) {
    return `<div class="t-menubar"><span class="app">Finder</span><span class="item">File</span><span class="item">Edit</span><span class="item">View</span>
      <span class="item">Window</span><span class="spacer"></span><span class="status">${SVG.wifi}${SVG.battery}
      <button class="t-cal" data-act="toggle" aria-label="Calbar" aria-expanded="true">${menuText(mode)}</button>
      <span>${esc(fWdShort.format(NOW))} ${esc(time(NOW))}</span></span></div>`;
  }

  // ---------- The panel ----------

  const SIZE = { side: [642, 500], stacked: [360, 640], agenda: [360, 560] };

  function newState(o) {
    return Object.assign({ look: "glass", dark: true, layout: "side", sel: TODAY, month: monthOf(TODAY), q: "", open: null }, o);
  }

  function dayCell(st, d, inMonth) {
    const evs = eventsOn(d);
    const colors = [...new Set(evs.map((e) => CALS[e.cal].color))].slice(0, 3);
    const cls = ["cb-day", inMonth ? "" : "out", same(d, TODAY) ? "today" : "", same(d, st.sel) ? "sel" : ""].join(" ");
    const label = `${fWdLong.format(d)} ${fDayMonth.format(d)}, ${evs.length ? evs.length + (evs.length === 1 ? " event" : " events") : "nothing scheduled"}`;
    return `<button class="${cls}" data-act="day" data-d="${key(d)}" aria-label="${esc(label)}"><span class="n">${d.getDate()}</span>
      <span class="cb-dots">${colors.map((c) => `<i style="background:${c}"></i>`).join("")}</span></button>`;
  }

  const letters = (st) => (st.look === "paper" ? 1 : st.look === "mono" ? 3 : 2);
  const weekStart = (d) => addDays(d, -((d.getDay() + 6) % 7)); // Monday

  function monthHTML(st) {
    const first = st.month;
    const start = weekStart(first);
    let wd = "";
    for (let i = 0; i < 7; i++) wd += `<div class="cb-wd">${esc(fWdShort.format(addDays(start, i)).slice(0, letters(st)))}</div>`;
    let cells = "";
    for (let i = 0; i < 42; i++) { const d = addDays(start, i); cells += dayCell(st, d, d.getMonth() === first.getMonth()); }
    return `<div class="cb-mhead"><div class="cb-mtitle">${esc(fMonth.format(first))} <span>${first.getFullYear()}</span></div>
      <div class="cb-nav"><button data-act="prev" aria-label="Previous month">${SVG.prev}</button><button data-act="today">Today</button>
      <button data-act="nextm" aria-label="Next month">${SVG.next}</button></div></div>
      <div class="cb-grid">${wd}${cells}</div>`;
  }

  function weekHTML(st) {
    const start = weekStart(st.sel);
    let out = "";
    for (let i = 0; i < 7; i++) {
      const d = addDays(start, i);
      out += dayCell(st, d, true).replace('<span class="n">', `<span class="wd">${esc(fWdShort.format(d).slice(0, letters(st)))}</span><span class="n">`);
    }
    return `<div class="cb-week">${out}</div>`;
  }

  function joinBtn(e, big) {
    return `<button class="cb-join${big ? " big" : ""}" data-act="join" data-id="${e.id}">Join${big ? " " + MEET[e.meet] : ""}</button>`;
  }

  function rowHTML(st, e, opts = {}) {
    const past = e.end <= NOW && !e.allDay;
    const act = opts.static ? "" : `data-act="row" `;
    const t = e.allDay ? "All day" : `${esc(time(e.start))}<span>${esc(time(e.end))}</span>`;
    const soon = opts.countdown ? `<em>in ${esc(dur(minsBetween(NOW, e.start)))}</em>` : "";
    const open = st.open === e.id;
    const more = open ? `<div class="cb-more"><div>${e.allDay ? "All day" : esc(time(e.start) + " to " + time(e.end))} · ${esc(CALS[e.cal].name)}</div>
        ${e.place ? `<div>${esc(e.place)}</div>` : ""}<div class="acts">${e.meet ? joinBtn(e, true) : ""}
        <button class="cb-ghost" data-act="cal">Open in Calendar</button>${e.meet ? '<button class="cb-ghost" data-act="copy">Copy link</button>' : ""}</div></div>` : "";
    return `<div class="cb-row${past ? " past" : ""}" ${act}data-id="${e.id}" ${opts.static ? "" : `role="button" tabindex="0" aria-expanded="${open}"`}>
      <div class="time">${t}</div><i class="mark" style="background:${CALS[e.cal].color}"></i>
      <div class="what"><div class="ttl"><span style="overflow:hidden;text-overflow:ellipsis">${esc(e.title)}</span>${soon}</div>
      ${opts.sub !== false ? `<div class="sub">${opts.subHTML || esc(sub(e))}</div>` : ""}</div>
      <div>${e.meet && !past && !open ? joinBtn(e) : ""}</div>${more}</div>`;
  }

  function agendaHTML(st) {
    if (st.q) {
      const q = st.q.toLowerCase();
      const hits = EVENTS.filter((e) => e.end > addDays(TODAY, -1) && (e.title + " " + e.place + " " + CALS[e.cal].name + " " + (e.meet ? MEET[e.meet] : "")).toLowerCase().includes(q));
      if (!hits.length) return `<div class="cb-dhead"><div class="big">No events match “${esc(st.q)}”</div></div><div class="cb-empty">Try another word, or press esc.</div>`;
      let out = `<div class="cb-dhead"><div class="big">${hits.length} ${hits.length === 1 ? "event" : "events"} <span>for “${esc(st.q)}”</span></div></div>`;
      let last = null;
      for (const e of hits.slice(0, 12)) {
        if (!last || !same(last, e.start)) { last = e.start; out += `<div class="cb-dhead sub"><div class="big">${esc(dayName(e.start))}</div><div class="date">${esc(fShortDate.format(e.start))}</div></div>`; }
        out += rowHTML(st, e);
      }
      return out;
    }
    let out = "";
    for (let i = 0, shown = 0; i < 30 && shown < 9; i++) {
      const d = addDays(st.sel, i);
      const evs = eventsOn(d);
      if (i > 0 && !evs.length) continue;
      if (i === 0) {
        out += `<div class="cb-dhead"><div class="big">${esc(fWdLong.format(d))}<span>${esc(fDayMonth.format(d))}</span></div>${same(d, TODAY) ? '<div class="tag">TODAY</div>' : ""}</div>`;
        if (!evs.length) out += `<div class="cb-empty">Nothing scheduled</div>`;
      } else {
        out += `<div class="cb-dhead sub"><div class="big">${esc(dayName(d))}</div><div class="date">${esc(fShortDate.format(d))}</div></div>`;
      }
      const nx = nextEvent();
      let nowDrawn = !same(d, TODAY);
      for (const e of evs) {
        if (!nowDrawn && !e.allDay && e.start >= NOW) { out += `<div class="cb-now">${esc(time(NOW))}</div>`; nowDrawn = true; }
        out += rowHTML(st, e, { countdown: nx && e.id === nx.id && same(d, TODAY) });
        shown++;
      }
      if (!nowDrawn) out += `<div class="cb-now">${esc(time(NOW))}</div>`;
    }
    return out;
  }

  function dayName(d) {
    const diff = Math.round((sod(d) - TODAY) / 86400000);
    return diff === 0 ? "Today" : diff === 1 ? "Tomorrow" : diff === -1 ? "Yesterday" : fWdLong.format(d);
  }

  function nextCardHTML() {
    const e = nextEvent();
    if (!e) return "";
    const when = same(e.start, NOW) ? "in " + dur(minsBetween(NOW, e.start)) : dayName(e.start).toLowerCase();
    const m = nextMeeting();
    return `<div class="cb-next"><div class="k"><b>NEXT</b><span>${esc(when)}</span></div><div class="t">${esc(e.title)}</div>
      <div class="s">${esc(time(e.start) + " to " + time(e.end))}${e.meet ? " · " + esc(MEET[e.meet]) : e.place ? " · " + esc(e.place) : ""}</div>
      ${e.meet ? `<div class="acts">${joinBtn(e, true)}${m && m.id === e.id ? '<span class="cb-kbd">↵</span>' : ""}</div>` : ""}</div>`;
  }

  function footHTML(st) {
    const wide = st.layout === "side";
    return `<div class="cb-foot"><label class="cb-search">${SVG.search}<input data-act="q" type="text" placeholder="Search events" aria-label="Search events" value="${esc(st.q)}" spellcheck="false" autocomplete="off"></label>
      ${wide ? '<span class="cb-hint"><span class="cb-kbd">↵</span>join next</span><span class="cb-hint"><span class="cb-kbd">← →</span>days</span>' : ""}
      <button class="cb-icon" data-act="opencal" aria-label="Open Calendar">${SVG.open}</button><button class="cb-icon" data-act="gear" aria-label="Settings">${SVG.gear}</button></div>`;
  }

  function panelHTML(st) {
    const [w, h] = SIZE[st.layout];
    const cls = `cb ${st.look}${st.dark ? " dark" : ""} ${st.layout}`;
    let body;
    if (st.layout === "side") body = `<div class="cb-left">${monthHTML(st)}${nextCardHTML()}</div><div class="cb-right">${agendaHTML(st)}</div>`;
    else if (st.layout === "stacked") body = `<div class="cb-left">${monthHTML(st)}</div><div class="cb-right">${agendaHTML(st)}</div>`;
    else body = `${weekHTML(st)}<div class="cb-right">${agendaHTML(st)}</div>`;
    return `<div class="${cls}" style="width:${w}px;height:${h}px" role="dialog" aria-label="Calbar panel"><div class="cb-body">${body}</div>${footHTML(st)}</div>`;
  }

  // Draws the panel at (x, y) in the stage and wires it up. `hooks.tip(text)` explains what just happened.
  function Panel(m, st, pos, hooks) {
    const p = { st, el: null };
    m.panel = p;
    p.draw = function (keepFocus) {
      const old = p.el;
      const active = old && old.contains(document.activeElement) ? document.activeElement : null;
      const focus = keepFocus && active && active.matches("[data-act=q]");
      const caret = focus ? active.selectionStart : 0;
      p.el = $(panelHTML(st));
      p.el.style.left = pos().x + "px";
      p.el.style.top = pos().y + "px";
      if (old) { p.el.classList.add("settled"); p.el.style.display = old.style.display; old.replaceWith(p.el); } else m.stage.append(p.el);
      if (focus) { const i = p.el.querySelector("[data-act=q]"); i.focus(); i.setSelectionRange(caret, caret); }
      else if (active && active.dataset.act && active.dataset.act !== "q") {
        // A keyboard user keeps their place: the same button, in the new panel.
        const sel = `[data-act="${active.dataset.act}"]` + (active.dataset.d ? `[data-d="${active.dataset.d}"]` : "") + (active.dataset.id ? `[data-id="${active.dataset.id}"]` : "");
        (p.el.querySelector(sel) || m.frame).focus({ preventScroll: true });
      }
    };
    p.select = function (d) {
      st.sel = d; st.open = null;
      if (d.getMonth() !== st.month.getMonth() || d.getFullYear() !== st.month.getFullYear()) st.month = monthOf(d);
      p.draw();
      const n = eventsOn(d).length;
      hooks.tip(`<strong>${esc(fWdLong.format(d))} ${esc(fDayMonth.format(d))}</strong>: ${n ? n + (n === 1 ? " event." : " events.") : "nothing scheduled."} ${touch ? "" : "Arrow keys move a day or a week."}`);
    };
    p.join = function (e) {
      if (!e) { toast(m, "No meeting left to join today."); return; }
      toast(m, `Opening <b>${esc(short(e.title))}</b> in ${esc(APP[e.meet])}`);
      hooks.tip(`In Calbar, <strong>Join</strong> opens the meeting straight in ${esc(APP[e.meet])}. ${touch ? "" : "<strong>Return</strong> joins the next one."}`);
    };
    p.draw();
    if (m.panelWired) return p;
    // Once per demo: each redraw makes a new panel, and these always talk to the latest one.
    m.panelWired = true;
    m.stage.addEventListener("click", (ev) => {
      const p = m.panel, st = p.st;
      const t = ev.target.closest("[data-act]");
      if (!t || !p.el || !p.el.contains(t)) return;
      const act = t.dataset.act;
      if (act === "day") p.select(fromKey(t.dataset.d));
      else if (act === "prev" || act === "nextm") { st.month = new Date(st.month.getFullYear(), st.month.getMonth() + (act === "prev" ? -1 : 1), 1); p.draw(); }
      else if (act === "today") p.select(TODAY);
      else if (act === "join") { p.join(EVENTS.find((e) => e.id === t.dataset.id)); }
      else if (act === "row") { st.open = st.open === t.dataset.id ? null : t.dataset.id; p.draw(); if (st.open) m.tip("Details, with <strong>Open in Calendar</strong> to edit the event in Calendar, or in Google or Outlook on the web."); }
      else if (act === "cal" || act === "opencal") toast(m, "Opens the event in Calendar");
      else if (act === "copy") toast(m, "Meeting link copied");
      else if (act === "gear") toast(m, "Opens Calbar's Settings");
    });
    m.stage.addEventListener("input", (ev) => {
      const p = m.panel, st = p.st;
      if (!ev.target.matches("[data-act=q]") || !p.el.contains(ev.target)) return;
      st.q = ev.target.value; st.open = null; p.draw(true);
      m.tip(st.q ? "Searching every calendar. <strong>esc</strong> clears it." : "Type anywhere in the panel to search.");
    });
    return p;
  }

  // Keys, as in the app: arrows move days, Return joins the next meeting, typing searches, esc clears or closes.
  function keys(m, p, close) {
    m.frame.tabIndex = 0;
    m.frame.setAttribute("role", "group");
    m.frame.setAttribute("aria-label", "Calbar demo. Arrow keys move days, Return joins the next meeting, type to search.");
    m.frame.addEventListener("keydown", (ev) => {
      // A closed panel takes no keys; the menu bar item opens it again.
      if (!p.el || p.el.style.display === "none" || ev.metaKey || ev.ctrlKey || ev.altKey) return;
      const input = p.el.querySelector("[data-act=q]");
      const inInput = document.activeElement === input;
      const onFrame = ev.target === m.frame;
      const row = ev.target.matches && ev.target.matches("[data-act=row]") ? ev.target : null;
      const moves = { ArrowLeft: -1, ArrowRight: 1, ArrowUp: -7, ArrowDown: 7 };
      if (ev.key in moves && !(inInput && p.st.q)) { ev.preventDefault(); p.select(addDays(p.st.sel, moves[ev.key])); m.frame.focus({ preventScroll: true }); }
      else if (row && (ev.key === "Enter" || ev.key === " ")) { ev.preventDefault(); row.click(); }
      else if (ev.key === "Enter" && (onFrame || inInput)) {
        ev.preventDefault();
        // As in the app: with a search typed, Return opens the first result; otherwise it joins the next meeting.
        const first = p.st.q && p.el.querySelector(".cb-right [data-act=row]");
        if (p.st.q) { if (first) first.click(); } else p.join(nextMeeting());
      } else if (ev.key === "Escape") {
        ev.preventDefault();
        if (p.st.open) { p.st.open = null; p.draw(); m.frame.focus({ preventScroll: true }); }
        else if (p.st.q) { p.st.q = ""; p.draw(); m.frame.focus({ preventScroll: true }); }
        else if (close) { close(); m.frame.focus({ preventScroll: true }); }
      } else if (!inInput && ev.key.length === 1 && ev.key !== " ") {
        // Focused during keydown, the field gets this key itself, so letters land in order.
        input.focus();
        input.setSelectionRange(input.value.length, input.value.length);
      }
    });
    m.stage.addEventListener("pointerdown", (ev) => { if (!ev.target.closest("input")) setTimeout(() => m.frame.focus({ preventScroll: true }), 0); });
  }

  // ---------- 1. The panel under its menu bar item ----------

  (function () {
    const st = newState();
    let p = null, isOpen = true;
    const TIP = touch ? "This is Calbar's panel. <strong>Tap a day</strong>, or tap <strong>Join</strong>." :
      "This is Calbar's panel. <strong>Click a day</strong> or use the arrow keys, type to search, press Return to join.";
    Mini("try-panel", { wide: { W: 940, H: 590, layout: "side" }, compact: { W: 400, H: 720, layout: "stacked" } }, (m) => {
      st.layout = m.L.layout;
      st.open = null;
      m.stage.innerHTML = `${menuBar("dateNext")}
        <div class="t-win" style="left:${m.compact ? 14 : 40}px;top:70px;width:${m.compact ? 300 : 520}px;height:${m.compact ? 360 : 440}px">
          <div class="t-title"><span class="t-lights"><i></i><i></i><i></i></span><span class="name">Notes</span></div>
          <div class="t-doc"><h4>Week plan</h4><i class="c1"></i><i style="width:88%"></i><i style="width:72%"></i><i class="c2"></i><i style="width:80%"></i><i style="width:58%"></i><i class="c1" style="width:34%"></i><i style="width:76%"></i></div></div>`;
      const cal = m.stage.querySelector(".t-cal");
      const pos = () => {
        const [w] = SIZE[st.layout];
        const r = cal.offsetLeft + cal.offsetWidth;
        return { x: Math.max(14, Math.min(m.L.W - w - 14, r - w + 40)), y: 34 };
      };
      const hooks = { tip: m.tip };
      if (!m.wired) {
        m.wired = true;
        m.open = () => { isOpen = true; m.panel.el.style.display = ""; const c = m.stage.querySelector(".t-cal"); c.classList.add("on"); c.classList.remove("nudge"); c.setAttribute("aria-expanded", "true"); m.tip(TIP); };
        m.close = () => { isOpen = false; m.panel.el.style.display = "none"; const c = m.stage.querySelector(".t-cal"); c.classList.remove("on"); c.classList.add("nudge"); c.setAttribute("aria-expanded", "false");
                          m.tip(touch ? "Closed. <strong>Tap the date</strong> in the menu bar to open it again." : "Closed. <strong>Click the date</strong> in the menu bar to open it again, or press ⌥⌘D in the real app."); };
        m.stage.addEventListener("click", (ev) => {
          if (ev.target.closest("[data-act=toggle]")) { isOpen ? m.close() : m.open(); return; }
          if (isOpen && !ev.target.closest(".cb")) m.close();
        });
      }
      p = Panel(m, st, pos, hooks);
      m.panel = p;
      if (!m.keysWired) { m.keysWired = true; keys(m, { get el() { return m.panel.el; }, get st() { return st; }, select: (d) => m.panel.select(d), join: (e) => m.panel.join(e), draw: (k) => m.panel.draw(k) }, () => m.close()); }
      if (isOpen) { cal.classList.add("on"); m.tip(TIP); } else { p.el.style.display = "none"; cal.classList.add("nudge"); cal.setAttribute("aria-expanded", "false"); }
    });
  })();

  // ---------- 2. Styles, layouts and the menu bar ----------

  (function () {
    const st = newState({ layout: "side" });
    let mode = "dateNext";
    const SEGS = [
      ["Style", "look", [["glass", "Glass"], ["paper", "Paper"], ["mono", "Mono"]]],
      ["Appearance", "dark", [[false, "Light"], [true, "Dark"]]],
      ["Layout", "layout", [["side", "Side by side"], ["stacked", "Stacked"], ["agenda", "Agenda"]]],
      ["Menu bar", "mode", [["dateNext", "Date + next"], ["date", "Date"], ["next", "Next"], ["icon", "Icon"]]],
    ];
    const NAMES = { glass: "Glass", paper: "Paper", mono: "Mono", side: "side by side", stacked: "month above agenda", agenda: "agenda first" };
    Mini("try-style", { wide: { W: 1010, H: 590 }, compact: { W: 680, H: 900 } }, (m) => {
      const draw = () => {
        const [w, h] = SIZE[st.layout];
        const setW = m.compact ? 640 : 300;
        const setH = m.compact ? 222 : 404;
        m.L.H = m.compact ? 44 + setH + 20 + h + 24 : Math.max(590, 44 + h + 24);
        m.frame.classList.toggle("light-desk", !st.dark);
        const val = (k) => (k === "mode" ? mode : st[k]);
        const rows = SEGS.map(([lab, k, opts]) => `<div class="t-srow col"><div class="lab"><b>${lab}</b></div><div class="t-seg" role="radiogroup" aria-label="${lab}">${opts.map(([v, t]) =>
          `<button role="radio" aria-checked="${val(k) === v}" class="${val(k) === v ? "on" : ""}" data-k="${k}" data-v="${v}">${t}</button>`).join("")}</div></div>`);
        const body = m.compact ? `<div class="t-box" style="display:grid;grid-template-columns:1fr 1fr">${rows.join("")}</div>` : `<div class="t-box">${rows.join("")}</div>`;
        m.stage.innerHTML = `${menuBar(mode)}<div class="t-win t-set" style="left:20px;top:44px;width:${setW}px;height:${setH}px">
          <div class="t-title"><span class="t-lights"><i></i><i></i><i></i></span><span class="name">Calbar Settings</span></div><div class="t-set-body">${body}</div></div>`;
        const x = m.compact ? (m.L.W - w) / 2 : 20 + setW + 24 + Math.max(0, (m.L.W - 20 - setW - 24 - 20 - w) / 2);
        const y = m.compact ? 44 + setH + 20 : 44;
        m.panel = Panel(m, st, () => ({ x, y }), { tip: m.tip });
        m.panel.el.classList.add("settled");
        m.fit();
      };
      m.draw = draw;
      if (!m.wired) {
        m.wired = true;
        m.stage.addEventListener("click", (ev) => {
          const b = ev.target.closest("[data-k]");
          if (!b) return;
          const k = b.dataset.k, raw = b.dataset.v, v = raw === "true" ? true : raw === "false" ? false : raw;
          if (k === "mode") mode = v; else st[k] = v;
          st.open = null;
          m.draw();
          m.stage.querySelector(`[data-k="${k}"][data-v="${raw}"]`)?.focus({ preventScroll: true });
          m.tip(k === "mode" ? "The menu bar item changes with it, at the top." :
            `<strong>${NAMES[st.look]}</strong>, ${st.dark ? "dark" : "light"}, ${NAMES[st.layout]}. The panel still works: try a day or a Join button.`);
        });
      }
      draw();
      m.tip("<strong>Pick a style</strong>, light or dark, a layout and what the menu bar shows.");
    });
  })();

  // ---------- 3. Every calendar, once ----------

  (function () {
    const on = { mac: true, google: true, microsoft: true };
    const SRC = {
      mac: { name: "Mac Calendar", note: "iCloud, and the Google account in System Settings", badge: "#ff3b30", letter: "31" },
      google: { name: "Google Calendar", note: "Signed in directly: your work account", badge: "#4285f4", letter: "G" },
      microsoft: { name: "Microsoft 365", note: "Signed in directly: Contoso", badge: "#0078d4", letter: "M" },
    };
    const st = newState();
    Mini("try-sources", { wide: { W: 760, H: 452 }, compact: { W: 440, H: 860 } }, (m) => {
      const draw = () => {
        const week = EVENTS.filter((e) => e.start >= TODAY && e.start < addDays(TODAY, 4));
        let hidden = 0;
        const shown = [];
        for (const e of week) {
          const from = CALS[e.cal].from.filter((s) => on[s]);
          if (!from.length) continue;
          hidden += from.length - 1;
          // A direct sign-in wins over the copy that comes through Mac Calendar.
          shown.push({ e, via: from.find((s) => s !== "mac") || "mac" });
        }
        const rows = Object.keys(SRC).map((k) => `<div class="t-srow"><span class="src" style="background:${SRC[k].badge}">${SRC[k].letter}</span>
          <div class="lab"><b>${SRC[k].name}</b><span>${SRC[k].note}</span></div>
          <button class="t-switch${on[k] ? " on" : ""}" role="switch" aria-checked="${on[k]}" aria-label="${SRC[k].name}" data-src="${k}"></button></div>`).join("");
        const note = hidden ? `<b>${hidden} ${hidden === 1 ? "copy" : "copies"} hidden.</b> Your work calendar comes from Google directly and through Mac Calendar: each event shows once.`
          : on.mac && !on.google ? "Your work calendar still shows, through Mac Calendar." : "Duplicates come in when Mac Calendar and Google are both on.";
        const setW = m.compact ? 400 : 300;
        m.stage.innerHTML = `<div class="t-win t-set" style="left:20px;top:24px;width:${setW}px;height:${m.compact ? 316 : 404}px">
          <div class="t-title"><span class="t-lights"><i></i><i></i><i></i></span><span class="name">Calendars</span></div>
          <div class="t-set-body"><div class="t-box">${rows}</div><div class="t-note">${note}</div></div></div>`;
        const listW = m.compact ? 400 : 400, listH = m.compact ? 496 : 404;
        const lx = m.compact ? 20 : 20 + setW + 20, ly = m.compact ? 360 : 24;
        let body = "", last = null;
        const VIA = { mac: "Mac Calendar", google: "Google", microsoft: "Microsoft 365" };
        if (!shown.length) body = `<div class="cb-empty" style="padding-top:40px;text-align:center">Turn on a calendar to see its events.</div>`;
        for (const { e, via } of shown) {
          if (!last || !same(last, e.start)) { last = e.start; body += `<div class="cb-dhead${body ? " sub" : ""}"><div class="big">${esc(dayName(e.start))}</div><div class="date">${esc(fShortDate.format(e.start))}</div></div>`; }
          body += rowHTML(st, e, { static: true, subHTML: `${esc(CALS[e.cal].name)}<span class="t-pill">${VIA[via]}</span>` });
        }
        m.stage.insertAdjacentHTML("beforeend", `<div class="cb glass dark cb-list settled" style="left:${lx}px;top:${ly}px;width:${listW}px;height:${listH}px"><div class="cb-right">${body}</div></div>`);
        const n = shown.length;
        m.tip(n ? `<strong>${n} events</strong> in the next four days, from ${Object.values(on).filter(Boolean).length} ${Object.values(on).filter(Boolean).length === 1 ? "source" : "sources"}. <strong>Switch one off</strong> and watch.` : "Everything is off. <strong>Switch a calendar on.</strong>");
      };
      m.draw = draw;
      if (!m.wired) {
        m.wired = true;
        m.stage.addEventListener("click", (ev) => {
          const s = ev.target.closest("[data-src]");
          if (s) { on[s.dataset.src] = !on[s.dataset.src]; m.draw(); m.stage.querySelector(`[data-src=${s.dataset.src}]`)?.focus(); return; }
          if (ev.target.closest("[data-act=join]")) { const e = EVENTS.find((x) => x.id === ev.target.closest("[data-act=join]").dataset.id); toast(m, `Opening <b>${esc(short(e.title))}</b> in ${esc(APP[e.meet])}`); }
        });
      }
      draw();
    });
  })();
})();
