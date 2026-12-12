#!/usr/bin/env node
/* Runs correct.html's own code without a browser and checks it. Exit 1 on failure.

The page is the tool a listener uses to turn the machine proxy into the
reference the R1 gate is scored against, so what it writes matters more than
how it looks. This loads the page's script into a minimal stand-in for the
DOM and drives it the way a listener would — pointer events on the roll, key
presses, files into the loaders — then reads back what it would save.

Checked here:

  - a label that is loaded and saved with no edit comes out BYTE FOR BYTE
    (the committed proxy, CRLF line endings included);
  - a session file reloads to itself, and still saves the committed file;
  - every edit: move, resize both edges, re-pitch, move to another part,
    add by dragging, add by double-click, delete by key and by right-click,
    split at the playhead, join, the keyboard nudges — and undo/redo over
    all of them;
  - support survives a time edit, goes when the pitch or part changes, and
    comes back when it is restored;
  - the review queue walks the notes least-support-first and loops around
    each one; what it marked is what the session file keeps;
  - a bad label is refused with a line number;
  - what the page saves, score.py reads (the committed scorer, run for real);
  - the keys go back to the roll after a control was used with the pointer;
  - the page holds nothing that could make a network request.

NOT checked here: anything that needs a real browser — pixels, sound, the
Web Audio graph. Those are checked by scripts/groundtruth/smoke_firefox.js,
which drives the real page in a real Firefox and reports what it measured; it
is a report, not a regression test, and it is not on CI.

    node scripts/groundtruth/test_correct_page.js
*/
"use strict";

const fs = require("fs");
const os = require("os");
const path = require("path");
const vm = require("vm");
const { execFileSync } = require("child_process");
const { scanSource } = require("./source_scan.js");

const here = __dirname;
const root = path.resolve(here, "..", "..");
const html = fs.readFileSync(path.join(here, "correct.html"), "utf8");
const script = html.match(/<script>([\s\S]*?)<\/script>/)[1];
const proxyPath = path.join(root, "Tests", "Spikes", "GroundTruth",
                            "spirit_of_god_90-130_proxy.csv");
const proxyJson = path.join(root, "Tests", "Spikes", "GroundTruth",
                            "spirit_of_god_90-130_proxy.json");
const original = fs.readFileSync(proxyPath, "utf8");

/* ------------------------------------------------------- a stand-in DOM */

// Anything drawn on the canvas is swallowed: the test reads the model, not pixels.
const swallow = new Proxy({}, { get: (t, k) => (typeof k === "symbol" ? undefined : () => swallow), set: () => true });

class FakeElement {
  constructor(tag, attrs = {}) {
    this.tagName = tag.toUpperCase();
    this.attrs = attrs;
    this.listeners = {};
    this.children = [];
    this.value = attrs.value === undefined ? "" : attrs.value;
    this.checked = "checked" in attrs;
    this.disabled = false;
    this.textContent = "";
    this.className = "";
    this.style = {};
    this.width = 0;
    this.height = 0;
    this.clientWidth = tag === "canvas" ? 1400 : 100;
    this.clientHeight = tag === "canvas" ? 830 : 20;
  }
  get classList() {
    const self = this;
    return {
      toggle(c, on) {
        const set = new Set(self.className.split(/\s+/).filter(Boolean));
        if (on) set.add(c); else set.delete(c);
        self.className = [...set].join(" ");
      },
    };
  }
  get firstChild() { return this.children[0]; }
  addEventListener(type, fn) { (this.listeners[type] ||= []).push(fn); }
  fire(type, ev = {}) { ev.preventDefault ||= () => {}; for (const fn of this.listeners[type] || []) fn(ev); }
  appendChild(c) { this.children.push(c); return c; }
  prepend(c) { this.children.unshift(c); }
  remove() {}
  blur() { this.blurred = (this.blurred || 0) + 1; }
  setPointerCapture() {}
  getBoundingClientRect() { return { left: 0, top: 0 }; }
  getContext() { return swallow; }
  disconnect() {}
}

const elements = new Map();
// Only ids that are really in the page's markup exist: a `el("typo")` in the
// script then fails here instead of silently doing nothing.
const markup = html.slice(0, html.indexOf("<script>"));
for (const m of markup.matchAll(/<(\w+)((?:\s+[^\s=>]+(?:="[^"]*")?)*)\s*>/g)) {
  const attrs = {};
  for (const a of m[2].matchAll(/([\w-]+)(?:="([^"]*)")?/g)) attrs[a[1]] = a[2] === undefined ? "" : a[2];
  if (attrs.id !== undefined) elements.set(attrs.id, new FakeElement(m[1], attrs));
}
const window_ = new FakeElement("window");

const sandbox = {
  document: {
    getElementById(id) {
      const e = elements.get(id);
      if (!e) throw new Error(`correct.html asks for #${id}, which its markup does not have`);
      return e;
    },
    createElement: tag => new FakeElement(tag),
    body: new FakeElement("body"),
  },
  window: null,                 // filled in below: the page's `window` is this sandbox
  requestAnimationFrame: fn => { sandbox.__frame = fn; },
  setTimeout: () => 1,
  clearTimeout: () => {},
  devicePixelRatio: 1,
  Blob: class {},
  URL: { createObjectURL: () => "blob:stub", revokeObjectURL() {} },
};
sandbox.window = sandbox;
sandbox.addEventListener = window_.addEventListener.bind(window_);
vm.createContext(sandbox);
vm.runInContext(script, sandbox, { filename: "correct.html<script>" });
const GT = sandbox.GT;
if (!GT) { console.log("FAIL: the page did not expose its test access"); process.exit(1); }

/* ------------------------------------------------------------- helpers */

let failures = 0, passes = 0;
function check(cond, what, detail) {
  if (cond) { passes++; return; }
  failures++;
  console.log(`FAIL  ${what}${detail === undefined ? "" : ` — got ${JSON.stringify(detail)}`}`);
}
function throws(fn, re, what) {
  try { fn(); } catch (e) { check(re.test(e.message), `${what} — got "${e.message}"`); return; }
  check(false, `${what} — nothing was thrown`);
}
const near = (a, b, eps = 1e-9) => Math.abs(a - b) <= eps;
const frame = () => { const f = sandbox.__frame; sandbox.__frame = null; if (f) f(); };
const roll = () => elements.get("roll");
const ptr = (type, x, y, button = 0) => roll().fire(type, { clientX: x, clientY: y, pointerId: 1, button });
const drag = (x0, y0, x1, y1) => { ptr("pointerdown", x0, y0); ptr("pointermove", x1, y1); ptr("pointerup", x1, y1); };
function key(k, m = {}) {
  for (const fn of window_.listeners.keydown || []) {
    fn({ key: k, target: m.target || { tagName: "BODY" }, preventDefault() {}, ctrlKey: !!m.ctrl, metaKey: !!m.meta,
         shiftKey: !!m.shift, altKey: !!m.alt });
  }
}
const reload = () => { GT.loadCSVText(original, "spirit_of_god_90-130_proxy.csv"); frame(); return GT.notes(); };
const centre = n => [GT.xOf((n.s + n.e) / 2), GT.yOf(n.part, n.midi) + 2];
const select = n => { const [x, y] = centre(n); ptr("pointerdown", x, y); ptr("pointerup", x, y); };
const snapshot = () => JSON.stringify(GT.notes());
const semis = (part = "BASS") => GT.layout().laneHs[part] / 30;   // the part's lane, 30 rows of semitones (BASS's range)

/* ---------------------------------------------------------------- tests */

console.log(`environment: node ${process.version}, ${process.platform} ${process.arch}; no browser`);

// 1. the round trip
let notes = reload();
check(notes.length === 346, `346 notes loaded (got ${notes.length})`);
check(GT.exportTruth() === original, "a label loaded and saved with no edit is byte for byte the committed proxy");
const session = GT.exportSession();
GT.loadCSVText(session, "spirit_of_god_90-130_session.csv");
check(GT.exportSession() === session, "a session file reloads to itself");
check(GT.exportTruth() === original, "...and still saves the committed proxy byte for byte");
check(/^part,start_s,end_s,midi,support,checked\r\n/.test(session), "the session file has the checked column");

// 2. pointer edits on the roll
notes = reload();
const n0 = notes.find(n => n.part === "BASS" && n.e - n.s > 2);
const pps = GT.state().view.pps;
check(pps > 5, `the whole label fits the window (${pps.toFixed(1)} px/s)`);
let [cx, cy] = centre(n0);

const s0 = n0.s, e0 = n0.e, m0 = n0.midi, sup0 = n0.supN;
drag(cx, cy, cx + 20, cy);
let n = GT.notes().find(o => o.id === n0.id);
check(near(n.s - s0, 20 / pps, 0.0011) && near(n.e - e0, 20 / pps, 0.0011), "drag moves a note in time");
check(n.midi === m0 && n.supN === sup0 && n.raw === false, "...keeping its pitch and its support");
GT.undo();
n = GT.notes().find(o => o.id === n0.id);
check(near(n.s, s0) && n.raw === true, "...and undo restores it to the loaded text");

drag(GT.xOf(n.e) - 2, cy, GT.xOf(n.e) + 10, cy);
n = GT.notes().find(o => o.id === n0.id);
check(near(n.s, s0) && near(n.e - e0, 10 / pps, 0.0011), "dragging the right edge moves the end, by as far as it is dragged");
GT.undo();
drag(GT.xOf(n.s) + 2, cy, GT.xOf(n.s) - 10, cy);
n = GT.notes().find(o => o.id === n0.id);
check(near(n.s - s0, -10 / pps, 0.0011) && near(n.e, e0), "dragging the left edge moves the start, by as far as it is dragged");
GT.undo();

[cx, cy] = centre(n0);
drag(cx, cy, cx, cy - 2 * semis());
n = GT.notes().find(o => o.id === n0.id);
check(n.midi === m0 + 2 && n.part === "BASS", "dragging a note up two rows raises it two semitones");
check(Number.isNaN(n.supN), "...and a note given another pitch has no support");
drag(...centre(n), cx, cy);
n = GT.notes().find(o => o.id === n0.id);
check(n.midi === m0 && near(n.s, s0) && near(n.supN, sup0), "...dragged back, it has its support again");
GT.undo(); GT.undo();

[cx, cy] = centre(n0);
drag(cx, cy, cx, GT.yOf("BARITONE", 50) + 2);
n = GT.notes().find(o => o.id === n0.id);
check(n.part === "BARITONE" && n.midi === 50, "dragging a note into the lane above gives it that part");
GT.undo();

// an empty spot: a time where no note of that lane is on that semitone.
// (The proxy rests no part, so "no note of the part at all" does not occur.)
function empty(lane, midi) {
  // clear of every note's grab margin too, so the click is not taken for a grab
  const margin = 4 / GT.state().view.pps + 0.02;
  const taken = t => GT.notes().some(o => o.part === lane && o.midi === midi && t >= o.s - margin && t <= o.e + margin);
  for (let t = GT.state().tMin + 0.3; t < GT.state().tMax - 1; t += 0.02) if (!taken(t)) return t;
  throw new Error(`no empty spot on ${lane} ${midi}`);
}
let t = empty("T1", 72), x = GT.xOf(t), y = GT.yOf("T1", 72) + 2;
drag(x, y, x + 40, y);
let added = GT.notes().find(o => o.added);
check(GT.notes().length === 347 && added && added.part === "T1" && added.midi === 72, "dragging on empty space adds a note there");
check(near(added.s, t, 0.0006) && near(added.e - added.s, 40 / pps, 0.0011), "...from where the drag began to where it ended");
check(GT.state().sel === added.id, "...and selects it");
key("Delete");
check(GT.notes().length === 346 && !GT.notes().some(o => o.added), "Delete removes the selected note");
t = empty("T1", 74); x = GT.xOf(t); y = GT.yOf("T1", 74) + 2;
const nextT1 = Math.min(...GT.notes().filter(o => o.part === "T1" && o.s > t).map(o => o.s));
roll().fire("dblclick", { clientX: x, clientY: y, preventDefault() {} });
added = GT.notes().find(o => o.added);
check(GT.notes().length === 347 && added && added.midi === 74 && near(added.s, t, 0.0006)
      && near(added.e - added.s, Math.min(0.4, nextT1 - t), 0.0011),
  "double-click adds a note: 0.4 s, or up to the part's next note if that is sooner");
check(near(GT.state().ph, t, 0.001), "...and puts the playhead at its start");
ptr("contextmenu", ...centre(added), 2);
check(GT.notes().length === 346, "right-click removes the note under it");

// 3. split and join
notes = reload();
n = notes.find(o => o.part === "T2" && o.e - o.s > 1.2);
const mid = (n.s + n.e) / 2;
select(n);
GT.seek(mid);
key("s");
let now = GT.notes();
check(now.length === 347, "S splits the selected note at the playhead");
const a = now.find(o => o.id === n.id), b = now.find(o => o.id !== n.id && o.part === n.part && o.midi === n.midi && near(o.s, mid, 0.001));
check(a && b && near(a.e, mid, 0.001) && near(b.e, n.e) && near(a.s, n.s) && b.supN === n.supN && b.checked === n.checked,
  "...into two notes that together are the old one, the second keeping its support");
select(a);
key("j");
now = GT.notes();
check(now.length === 346 && near(now.find(o => o.id === n.id).e, n.e, 0.001), "J joins them again");
// with nothing selected, S splits the note under the playhead in the lane last clicked
select(b);                     // now gone after the join; re-select the merged one and split again
key("s");
now = GT.notes();
check(now.length === 347, "S on the joined note splits it again");
GT.undo(); GT.undo(); GT.undo();
check(snapshot() === JSON.stringify(notes), "three undos bring the label back to what was loaded");

// 4. keyboard nudges
notes = reload();
n = notes.find(o => o.part === "BARITENOR");
select(n);
// a label's row for one note, wherever it sits in the file
const rowOf = (text, o) => text.split(/\r?\n/).find(l => l.startsWith(`${o.part},${o.s.toFixed(3)},${o.e.toFixed(3)},`));
key("ArrowRight");
let q = GT.notes().find(o => o.id === n.id);
check(near(q.s - n.s, 0.01) && near(q.e - n.e, 0.01), "→ moves a note 10 ms later");
check(q.raw === false && rowOf(GT.exportTruth(), q) !== undefined && rowOf(GT.exportTruth(), n) === undefined,
  "...and the file follows: the saved row has the new times (a nudge used to move the note on screen only)");
key("ArrowLeft", { shift: true });
q = GT.notes().find(o => o.id === n.id);
check(near(q.s, n.s - 0.09, 1e-9) && near(q.e, n.e - 0.09, 1e-9), "⇧← moves it 100 ms earlier");
for (let i = 0; i < 9; i++) key("ArrowRight");
q = GT.notes().find(o => o.id === n.id);
check(near(q.s, n.s, 1e-9) && near(q.e, n.e, 1e-9), "nine more → bring it back to the millisecond");
key("]");
q = GT.notes().find(o => o.id === n.id);
check(near(q.e, n.e + 0.01) && near(q.s, n.s), "] makes the note 10 ms longer");
key("[");
key(".");
q = GT.notes().find(o => o.id === n.id);
check(near(q.s, n.s + 0.01) && near(q.e, n.e), ". starts it 10 ms later");
key(",");
q = GT.notes().find(o => o.id === n.id);
check(near(q.s, n.s) && near(q.e, n.e) && q.raw === false, ", starts it 10 ms earlier again");
check(rowOf(GT.exportTruth(), n) !== undefined && GT.exportTruth() === original,
  "...and a note moved and moved back saves the committed file byte for byte");
check(near(q.supN, n.supN), "...a note only moved in time keeps its support");
key("ArrowUp");
q = GT.notes().find(o => o.id === n.id);
check(q.midi === n.midi + 1 && Number.isNaN(q.supN), "↑ raises a note a semitone, and it loses its support");
key("ArrowDown");
check(GT.notes().find(o => o.id === n.id).midi === n.midi && near(GT.notes().find(o => o.id === n.id).supN, n.supN), "↓ brings the note and its support back");
key("ArrowUp", { alt: true });
q = GT.notes().find(o => o.id === n.id);
check(q.part === "T2" && q.midi === n.midi, "Alt+↑ moves a note to the part above");
const finalSnapshot = snapshot();
for (let i = 0; i < 40 && GT.state().undo; i++) GT.undo();
check(snapshot() === JSON.stringify(notes) && GT.state().undo === 0, "undo walks back every key press to the loaded label");
for (let i = 0; i < 40 && GT.state().redo; i++) GT.redo();
check(snapshot() === finalSnapshot && GT.state().redo === 0, "...and redo brings every one of them back");
key("z", { ctrl: true }); key("z", { ctrl: true, shift: true });
check(snapshot() === finalSnapshot, "Ctrl+Z and Ctrl+Shift+Z are undo and redo");
{ // Not through snapshot(): JSON writes NaN as null, so it cannot tell the two apart.
  reload();
  const o = GT.notes().find(x => x.part === "T2" && !Number.isNaN(x.supN));
  select(o); key("ArrowUp");
  GT.undo(); GT.redo();
  const back = GT.notes().find(x => x.id === o.id), file = GT.exportTruth();
  check(back.midi === o.midi + 1 && Number.isNaN(back.supN) && back.supN0 === o.supN0,
    "a note given another pitch still has no machine support after undo and redo (NaN — JSON has none, and null would do)", `support ${back.supN}`);
  const line = file.split(/\r?\n/).find(l => l.startsWith(`T2,${back.s.toFixed(3)},${back.e.toFixed(3)},`));
  check(!/null/.test(file) && !!line && line.endsWith(`${back.midi},`), "...and the file keeps an empty support cell for it, not the word null", line);
}

// 5. the review queue
reload();
key("n");
let sel = GT.notes().find(o => o.id === GT.state().sel);
const least = Math.min(...GT.notes().map(o => o.supN));
check(sel.supN === least && GT.state().loop.on, "N goes to a note of the least support and loops around it");
check(near(GT.state().loop.a, sel.s - 0.75, 0.0011) && near(GT.state().ph, sel.s - 0.75, 0.0011) && GT.state().loop.b > sel.e,
  "...starting 0.75 s before it, the loop ending after it");
let marked = 0;
for (let i = 0; i < 65; i++) { if (GT.notes().some(o => !o.checked)) { key("v"); marked++; } }
sel = GT.notes().find(o => o.id === GT.state().sel);
check(GT.notes().filter(o => o.checked).length === marked, `V marks each note in turn (${marked} marked)`);
check(sel && sel.supN >= 2 && !sel.checked, "...walking through all the notes of support 0 and 1 first");
const checkedSession = GT.exportSession();
GT.loadCSVText(checkedSession, "spirit_of_god_90-130_session.csv");
check(GT.notes().filter(o => o.checked).length === marked, "the session file keeps what was marked");
check(GT.exportTruth() === original, "marking notes changes no row of the truth file");

// 5b. focusing one part: a taller lane, and next / back stay inside it
{
  const TOP_FIRST = ["T1", "T2", "BARITENOR", "BARITONE", "BASS"];
  const tiles = L => TOP_FIRST.every((p, i) => near(L.tops[p], i ? L.tops[TOP_FIRST[i - 1]] + L.laneHs[TOP_FIRST[i - 1]] : GT.RULER))
    && near(L.tops.BASS + L.laneHs.BASS, L.H);
  const rowsInside = L => TOP_FIRST.every(p => GT.notes().filter(o => o.part === p)
    .every(o => { const y = GT.yOf(p, o.midi); return y >= L.tops[p] && y < L.tops[p] + L.laneHs[p]; }));
  const focus = part => { const s = elements.get("focus"); s.value = part; s.fire("change", { target: s }); frame(); };   // a frame recomputes the layout, as it does in a browser
  const said = () => elements.get("sel").textContent;
  const name = m => ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"][m % 12] + (Math.floor(m / 12) - 1);
  reload();
  let L = GT.layout();
  check(said() === "", "with nothing selected, the footer says nothing about a note");
  check(tiles(L) && TOP_FIRST.every(p => near(L.laneHs[p], L.laneHs.BASS)), "with no part focused the five lanes are equal and tile the roll");
  focus("BARITONE");
  L = GT.layout();
  check(GT.state().focus === "BARITONE" && near(L.laneHs.BARITONE, 3 * L.laneHs.T1, 1e-6), "focusing a part makes its lane three times the others'");
  check(tiles(L), "...the lanes still tile the roll, top to bottom");
  check(rowsInside(L), "...and every note still sits inside its own lane");
  const tall = GT.notes().find(o => o.part === "BARITONE" && o.e - o.s > 0.3), thin = GT.notes().find(o => o.part === "T1" && o.e - o.s > 0.3);
  select(tall);
  check(GT.state().sel === tall.id && GT.state().active === "BARITONE", "a click finds a note in the tall lane");
  select(thin);
  check(GT.state().sel === thin.id, "...and one in a lane that is now a seventh of the roll");
  check(said().startsWith(`T1 ${name(thin.midi)} · ${thin.s.toFixed(3)}–${thin.e.toFixed(3)} s · ${(thin.e - thin.s).toFixed(2)} s · machine support ${thin.supN}`),
    "the footer says what is selected: part, pitch, where it starts and ends, how long, and the machine's support", said());
  key("n");
  const bar = GT.notes().filter(o => o.part === "BARITONE");
  let presses = 0, strayed = null;
  while (GT.notes().some(o => o.part === "BARITONE" && !o.checked) && presses < 100) {
    key("v"); presses++;
    const o = GT.notes().find(x => x.id === GT.state().sel);
    if (!o || o.part !== "BARITONE") { strayed = o; break; }
  }
  const marked = GT.notes().filter(o => o.checked);
  check(presses === bar.length && !strayed && marked.length === bar.length && marked.every(o => o.part === "BARITONE"),
    `with a part focused, V works through that part's notes and only those (${presses} marked, ${strayed ? "then it went to " + strayed.part : "never leaving it"})`);
  // the last V had no next note to step to, so nothing else refreshes the status line
  check(/ · checked$/.test(said()), "when V marks a note and there is no next one to go to, the footer still says it is checked", said());
  check(new RegExp(`checked ${bar.length} `).test(elements.get("counts").textContent), "...and so does the count of checked notes", elements.get("counts").textContent);
  key("Escape");
  check(GT.state().sel === null && said() === "", "Escape clears the selection, and the footer with it", said());
  elements.get("msg").textContent = "";
  key("v");
  check(/every note in BARITONE is checked/.test(elements.get("msg").textContent), "...and when that part has no unchecked note left, V says so");
  focus("");
  L = GT.layout();
  check(GT.state().focus === "" && tiles(L) && near(L.laneHs.BARITONE, L.laneHs.T1), "choosing all parts puts the lanes back as they were");
  key("n");
  check(GT.notes().find(o => o.id === GT.state().sel)?.part !== "BARITONE", "...and next goes wherever the next unchecked note is, in any part");
}

// 6. the ruler, the blank lane, zoom
reload();
const tA = 95, tB = 97;
drag(GT.xOf(tA), 10, GT.xOf(tB), 10);
check(GT.state().loop.on && near(GT.state().loop.a, tA, 0.0011) && near(GT.state().loop.b, tB, 0.0011), "a drag on the ruler sets the loop");
drag(GT.xOf(tB), 10, GT.xOf(tA), 10);
check(near(GT.state().loop.a, tA) && near(GT.state().loop.b, tB), "...whichever way it is dragged");
ptr("pointerdown", GT.xOf(93), 10); ptr("pointerup", GT.xOf(93), 10);
check(near(GT.state().ph, 93, 0.0011) && GT.state().loop.on, "a click on the ruler moves the playhead and leaves the loop alone");
key("l");
check(!GT.state().loop.on, "L switches the loop off");
key("l");
check(GT.state().loop.on && near(GT.state().loop.b, tB), "...and on again, where it was");
t = empty("BASS", GT.notes().find(o => o.part === "BASS").midi === 40 ? 41 : 40);
const bm = GT.notes().find(o => o.part === "BASS").midi === 40 ? 41 : 40;
ptr("pointerdown", GT.xOf(t), GT.yOf("BASS", bm) + 2); ptr("pointerup", GT.xOf(t), GT.yOf("BASS", bm) + 2);
check(near(GT.state().ph, t, 0.0011) && GT.state().sel === null && GT.notes().length === 346, "a click on an empty spot seeks there and adds nothing");
const before = GT.state().view, midT = before.t0 + (1400 - GT.LABEL_W) / 2 / before.pps;
GT.setZoom(150);
const after = GT.state().view;
check(after.pps === 150 && near(after.t0 + (1400 - GT.LABEL_W) / 2 / 150, midT, 0.01), "zooming keeps the middle of the window where it was");
GT.setZoom(10000);
check(GT.state().view.pps === 400, "...and stops at 400 px/s");
{ // F with the song paused. draw() asks the roll for its 2D context once per draw, so that counts the draws.
  frame();                                     // the zoom above left a draw pending: it is not the F key's
  let draws = 0;
  const getContext = roll().getContext;
  roll().getContext = function (...a) { draws++; return getContext.apply(this, a); };
  key("f"); frame();
  roll().getContext = getContext;
  const v = GT.state().view;
  check(v.pps === pps && near(v.t0, GT.state().tMin) && draws === 1,
    "the F key brings back the whole label and draws it at once (nothing else would, with the song paused)", `${v.pps.toFixed(1)} px/s, ${draws} draws`);
}

// 7. what is refused, and what else is accepted
throws(() => GT.loadCSVText("part,start_s,end_s,midi\nTENOR,1,2,60\n", "bad.csv"), /line 2: unknown part/,
  "an unknown part is refused with its line number");
throws(() => GT.loadCSVText("BASS,2,1,46\n", "bad.csv"), /line 1: end is not after start/, "a note that ends before it starts is refused");
throws(() => GT.loadCSVText("BASS,1,2,x\n", "bad.csv"), /line 1: a number is missing/, "a missing number is refused");
throws(() => GT.loadCSVText("# nothing\n", "bad.csv"), /no note rows/, "an empty label is refused");
throws(() => GT.loadCSVText("BASS,0,1\n", "bad.csv"), /line 1: need part,start_s,end_s,midi/,
  "a row with too few cells is refused");
GT.loadCSVText("BASS,0,1,46.4\n", "odd.csv");
check(GT.notes()[0].midi === 46 && !GT.state().hasSupport, "a header-less label loads, and a fractional MIDI number rounds as score.py rounds it");
GT.loadCSVText("part\tstart_s\tend_s\tmidi\nT1\t0\t1\t69\n", "tabs.tsv");
check(GT.notes()[0].part === "T1" && GT.notes()[0].midi === 69 && !GT.state().hasSupport, "a tab-separated label loads");
check(GT.exportTruth() === "part,start_s,end_s,midi\nT1,0,1,69\n",
  "a label without support is saved without the column, as it was loaded (its line ending and number text)");

// 8. score.py reads what the page saves — the committed scorer, run for real.
//    In score.py the REFERENCE is the CSV (or JSON) and the estimate is always
//    the per-part JSON. So the page's file is the reference, and the machine
//    proxy JSON — the same 346 notes — stands in for the estimate.
function scorerReads(referenceText, expectRef, label) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "gt-page-"));
  const file = path.join(dir, "reference.csv");
  fs.writeFileSync(file, referenceText);
  const outJson = path.join(dir, "out.json");
  try {
    execFileSync("python3", [path.join(here, "score.py"), file, proxyJson, "--json", outJson],
                 { stdio: ["ignore", "ignore", "pipe"] });
  } catch (e) {
    check(false, `${label} — score.py rejected the file: ${String(e.stderr).trim().split("\n").pop()}`);
    return;
  }
  const all = JSON.parse(fs.readFileSync(outJson, "utf8")).notes.ALL;
  const expectF1 = 2 * 346 / (346 + expectRef);
  check(all.hits === 346 && all.ref === expectRef && Math.abs(all.f1 - expectF1) < 1e-9,
    `${label} (score.py: ${all.hits} hits, ${all.ref} reference notes, F1 ${all.f1.toFixed(4)})`);
}
scorerReads(original, 346, "score.py reads the committed proxy as a reference");
reload();
notes = GT.notes();
n = notes.find(o => o.part === "T2" && o.e - o.s > 1.2);
select(n); GT.seek((n.s + n.e) / 2); key("s");
t = empty("T1", 74); roll().fire("dblclick", { clientX: GT.xOf(t), clientY: GT.yOf("T1", 74) + 2, preventDefault() {} });
check(GT.notes().length === 348, "one note split and one added make 348 notes");
scorerReads(GT.exportTruth(), 348, "score.py reads an edited reference (one note split, one added)");

// 9. the keyboard belongs to the roll again after a control was used with the pointer
notes = reload();
n = notes.find(o => o.part === "BASS");
select(n);
for (const id of ["balance", "lowcut", "highcut", "toneVol", "autoLoop"]) elements.get(id).fire("pointerup", {});
check(["balance", "lowcut", "highcut", "toneVol", "autoLoop"].every(id => elements.get(id).blurred === 1),
  "releasing the pointer on a slider or check box gives the focus back to the page");
const blursBefore = {};                                                      // the focus list was used in section 5b: count what one more choice adds
for (const id of ["speed", "mode", "ear", "order", "focus"]) { blursBefore[id] = elements.get(id).blurred || 0; elements.get(id).fire("change", { target: elements.get(id) }); }
check(["speed", "mode", "ear", "order", "focus"].every(id => (elements.get(id).blurred || 0) === blursBefore[id] + 1), "...choosing from a list does too");
const msg = () => { const t = elements.get("msg").textContent; elements.get("msg").textContent = ""; return t; };
const slider = { tagName: "INPUT", type: "range" };
msg(); key(" ", { target: slider });
check(/load the recording first/.test(msg()), "Space is play even while a slider has the focus (no recording loaded: it says so)");
key("ArrowRight", { target: slider }); key("ArrowUp", { target: slider });
q = GT.notes().find(o => o.id === n.id);
check(near(q.s, n.s, 1e-9) && q.midi === n.midi, "...and while a slider has the focus, the arrow keys are the slider's, not the note's");
key(" ", { target: { tagName: "INPUT", type: "number" } }); key("Delete", { target: { tagName: "INPUT", type: "checkbox" } });
check(msg() === "" && GT.notes().length === 346, "in a number field, and on a check box, the keys are the control's");

// 10. the page makes no network request and loads nothing external. Its whole
//     source is read as text — comments included — by the same reading
//     smoke_firefox.js makes next to a run in a real browser (source_scan.js).
const hits = scanSource(html);
check(hits.length === 0, "the page's source holds no way to reach the network: no URL, no request or socket API, no worker, no external script, style or image",
  hits.map(h => `line ${h.line}: ${h.text} (${h.what})`).join(" | "));
check((html.match(/<script\b/gi) || []).length === 1, "one script, and it is the page's own — nothing is loaded from another file");

/* ------------------------------------------------------------------ done */

console.log(`${passes} checks passed, ${failures} failed`);
process.exit(failures ? 1 : 0);
