#!/usr/bin/env node
/* Runs correct.html ONCE in a real Firefox (headless) and reports what it did.
   Exit 1 on failure.

  node scripts/groundtruth/smoke_firefox.js --wav <recording.wav> [--csv <label.csv>] [--page]

test_correct_page.js checks the page's logic without a browser. This checks
what only a browser has: the pixels on the roll, the page's own listening
tools rendered offline and measured (with what its band cut really does in
this browser, next to the textbook's), a mono recording picked through its
own file field and loaded as two channels, the edits driven by DOM events,
the Save buttons, and that nothing reached for the network.

NOT checked here: sound. This Firefox has no audio device (see below), and a
live context without one never leaves "suspended". The in-page test drives the
page's clock itself for the playhead, the loop and the speed, and measures the
listening tools on an OfflineAudioContext; whether sound comes out of a
speaker has to be heard by a person.

How it stays out of the way of the machine it runs on:
  - its OWN profile, in a temporary directory, and --no-remote: it never
    touches a Firefox that is already running, and nothing of it remains
    but the run directory, whose path it prints;
  - no audio device (media.cubeb.force_null_context — which in Firefox means
    no device at all, not a silent one), so nothing can sound;
  - the only route out is a "proxy" that is this script: it counts every
    connection offered to it, notes what was asked for, and closes it. So
    neither the page nor Firefox itself can reach the network, and a run can
    say how many tried. A fresh Firefox asks its own services for things at
    start-up; to tell those from the page's, the same Firefox is then started
    once more with a BLANK page, for as long, and the two lists are compared
    (a run with the page clean does not need that, and skips it);
  - the page's source is read as text for anything that could make a request
    (source_scan.js — the same reading test_correct_page.js makes in CI);
  - it is stopped if its processes pass 1 GB (proportional set size), if the
    machine's free memory runs low, or at the deadline. `ulimit -v` cannot be
    used: Firefox reserves more address space than that at start-up (the
    script refuses to run under one).

The recording is never committed and never copied into the repository. This
script reads it where it is and hands it to the page as a File, through the
page's own file field, under Firefox's default rules for file:// pages (a
file:// page may not read the files next to it, but it may load a script): the
recording and the label travel in one script, data.js, written next to the
test page and forgotten with the run directory. The committed label covers
90-130 s of the recording, so the file must start at the recording's start.

The page reports by downloading RESULT.json; the driver waits for that file.

  --page   also takes a whole-window screenshot (label loaded, no recording)
           into the run directory, as page.png

Exit 0 only when every check passed, the page added no connection to the
proxy's list, and nothing of these Firefoxes is left running.
*/
"use strict";

const fs = require("fs");
const net = require("net");
const os = require("os");
const path = require("path");
const { spawn, spawnSync } = require("child_process");
const { scanSource } = require("./source_scan.js");

/* ------------------------------------------------------------------ arguments */
const argv = process.argv.slice(2);
const opt = { csv: null, wav: null, firefox: "/usr/bin/firefox", page: false, timeout: 150 };
for (let i = 0; i < argv.length; i++) {
  const a = argv[i];
  if (a === "--page") opt.page = true;
  else if (a === "--wav" || a === "--csv" || a === "--firefox" || a === "--timeout") {
    if (argv[i + 1] === undefined) fail(`missing value after ${a}`);
    opt[a.slice(2)] = argv[++i];
  } else fail(`unknown argument: ${a}`);
}
const here = __dirname, root = path.resolve(here, "..", "..");
opt.csv = opt.csv || path.join(root, "Tests", "Spikes", "GroundTruth", "spirit_of_god_90-130_proxy.csv");
if (!opt.wav) fail("usage: smoke_firefox.js --wav <recording.wav> [--csv <label.csv>] [--page]");
for (const f of [opt.wav, opt.csv]) if (!fs.existsSync(f)) fail(`no such file: ${f}`);
const LIMIT_KB = 1000000, deadlineMs = Number(opt.timeout) * 1000;

function fail(msg) { console.error(`smoke_firefox: ${msg}`); process.exit(2); }

// Firefox reserves far more address space than a limit meant for a Node script
// allows (reserved, not used: a running Firefox shows 15-30 GB of it). Started
// under `ulimit -v`, it inherits the limit and dies within a second. It is
// watched by the two guards further down instead, which measure real memory.
const asLimit = spawnSync("sh", ["-c", "ulimit -v"], { encoding: "utf8" }).stdout.trim();
if (asLimit !== "unlimited") fail(`running under \`ulimit -v ${asLimit}\`, which Firefox would inherit and cannot start under. Start it without a limit on address space.`);

/* ---------------------------------------------------------------- the browser */
// The machine this runs on is somebody's desk. These two numbers keep the run
// from being the thing that tips it over.
const MIN_FREE_TO_START_KB = 1100000, MIN_FREE_WHILE_RUNNING_KB = 300000;
const freeKB = () => Number((fs.readFileSync("/proc/meminfo", "utf8").match(/^MemAvailable:\s+(\d+)/m) || [])[1]);
const sleep = ms => new Promise(r => setTimeout(r, ms));
function sessionKB(sid) {                     // proportional set size of everything in the session
  let sum = 0, members = 0;
  for (const d of fs.readdirSync("/proc")) {
    if (!/^\d+$/.test(d)) continue;
    try {
      const stat = fs.readFileSync(`/proc/${d}/stat`, "utf8");
      const rest = stat.slice(stat.lastIndexOf(")") + 2).split(" ");
      if (rest[3] !== String(sid)) continue;   // field 6 of the whole line: session id
      const m = fs.readFileSync(`/proc/${d}/smaps_rollup`, "utf8").match(/^Pss:\s+(\d+)/m);
      const kb = m ? Number(m[1]) : 0;
      if (!kb) continue;                      // a process that has died and waits to be reaped
      members++; sum += kb;
    } catch (e) { /* the process ended in between: not counted */ }
  }
  sessionKB.members = members;
  return sum;
}
const quiet = { ...process.env, MOZ_UPDATER: "0", MOZ_CRASHREPORTER: "1", MOZ_CRASHREPORTER_DISABLE: "1", MOZ_DATA_REPORTING: "0" };
function firefox(args, profileDir, log) {
  // detached: the child becomes the leader of a session of its own, so that
  // the whole of it can be stopped at once — and nothing else can be.
  const child = spawn(opt.firefox, ["--headless", "--no-remote", "--profile", profileDir, ...args],
                      { detached: true, env: quiet, stdio: ["ignore", fs.openSync(log, "w"), fs.openSync(log, "a")] });
  child.unref();                              // nothing that outlives its run may keep this script waiting
  return child;
}
function killGroup(child, profileDir) {
  // Only ever a session that was started here. A live leader's command line
  // names a profile directory this run created. A leader with no command line
  // left (a zombie, empty) or no process at all (reaped already) is this
  // script's own child: a session carries its leader's number only while that
  // number is the leader's, so what remains in it can only be what it started.
  // A live process with another command line is not touched.
  let cmd = null;
  try { cmd = fs.readFileSync(`/proc/${child.pid}/cmdline`, "utf8"); } catch (e) { /* gone */ }
  const mine = cmd === null || cmd === "" || cmd.includes(`--profile\u0000${profileDir}\u0000`);
  if (!mine) {
    console.error(`smoke_firefox: NOT stopping process ${child.pid}: it is not this run's Firefox`);
    return;
  }
  for (const sig of ["SIGTERM", "SIGKILL"]) {
    try { process.kill(-child.pid, sig); } catch (e) { /* already gone */ }
    spawnSync("sleep", ["1"]);
  }
}
// Asked of the process itself, so that it is true whether or not the event loop has turned since.
const alive = pid => { try { return !/^State:\s+Z/m.test(fs.readFileSync(`/proc/${pid}/status`, "utf8")); } catch (e) { return false; } };

/* --------------------------------------------------------------------- the run */
async function main() {
  if (!(freeKB() >= MIN_FREE_TO_START_KB)) fail(`not starting Firefox: only ${Math.round(freeKB() / 1024)} MB of memory free on this machine`);
  const run = fs.mkdtempSync(path.join(os.tmpdir(), "pitchnotes-smoke-"));
  const dl = path.join(run, "dl"), profileDir = path.join(run, "profile");
  fs.mkdirSync(profileDir);
  fs.mkdirSync(dl);

  // The only route out: this script. Every connection is counted, what it
  // asked for is noted, and it is closed. The page never needs the network;
  // Firefox's own start-up requests, if any, are counted just the same.
  const asked = [];
  const proxy = net.createServer(sock => {
    let line = "", done = false;
    const shut = why => { if (done) return; done = true; asked.push({ line: line.split("\r\n")[0].trim() || "(nothing asked)", why }); sock.destroy(); };
    sock.setTimeout(2000);
    sock.on("data", d => { if (line.length < 400) line += d.toString("latin1"); });
    sock.on("timeout", () => shut("closed by the proxy after 2 s"));
    sock.on("end", () => shut("closed by the other end"));
    sock.on("error", () => shut("failed"));
  });
  await new Promise((res, rej) => { proxy.once("error", rej); proxy.listen(0, "127.0.0.1", res); });
  const port = proxy.address().port;

  const prefs = [
    // sound: none; and a page may start audio without a click
    ["media.cubeb.force_null_context", true],
    ["media.autoplay.default", 0],
    ["media.autoplay.blocking_policy", 0],
    // the network: one route, and it is this script
    ["network.proxy.type", 1], ["network.proxy.http", "127.0.0.1"], ["network.proxy.http_port", port],
    ["network.proxy.ssl", "127.0.0.1"], ["network.proxy.ssl_port", port], ["network.proxy.share_proxy_settings", true],
    ["network.proxy.no_proxies_on", ""],
    ["network.captive-portal-service.enabled", false], ["network.connectivity-service.enabled", false],
    ["toolkit.telemetry.enabled", false], ["toolkit.telemetry.unified", false],
    ["datareporting.healthreport.uploadEnabled", false], ["datareporting.policy.dataSubmissionEnabled", false],
    ["browser.safebrowsing.malware.enabled", false], ["browser.safebrowsing.phishing.enabled", false],
    ["browser.safebrowsing.downloads.enabled", false],
    // where this test's results land. Nothing about file:// is relaxed: the page
    // runs under the rules it meets when it is double-clicked.
    ["browser.download.folderList", 2], ["browser.download.dir", dl], ["browser.download.useDownloadDir", true],
    ["browser.download.alwaysOpenPanel", false], ["browser.download.managerShowWhenStarting", false],
    ["browser.download.always_ask_before_handling_new_types", false],
    ["browser.download.enable_spam_protection", false],
    ["browser.helperApps.neverAsk.saveToDisk", "text/csv,text/plain,application/json,application/octet-stream"],
    // start-up: quiet
    ["app.update.auto", false], ["browser.shell.checkDefaultBrowser", false], ["browser.startup.page", 0],
    ["browser.newtabpage.enabled", false],
  ];
  const q = v => (typeof v === "string" ? JSON.stringify(v) : String(v));
  const userJS = prefs.map(([k, v]) => `user_pref(${q(k)}, ${q(v)});`).join("\n") + "\n";
  fs.writeFileSync(path.join(profileDir, "user.js"), userJS);

  /* ------------------------------------------------------- the page under test */
  const html = fs.readFileSync(path.join(here, "correct.html"), "utf8"), hits = scanSource(html);
  const end = html.lastIndexOf("\n})();");                       // the close of the page's script
  if (end < 0 || end > html.lastIndexOf("</script>")) fail("correct.html: could not find where the page's script closes");
  const fileUrl = p => "file://" + (p.startsWith("/") ? "" : "/") + p.split("?")[0];
  const tokens = { __WAVNAME__: path.basename(opt.wav), __CSVNAME__: path.basename(opt.csv) };
  const injected = fs.readFileSync(path.join(here, "smoke_inpage.js"), "utf8").replace(/__WAVNAME__|__CSVNAME__/g, t => tokens[t]);
  fs.writeFileSync(path.join(run, "smoke.html"), html.slice(0, end) + "\n" + injected + html.slice(end));
  // The recording and the label, as one script. A file:// page may not read the
  // files next to it (XMLHttpRequest and fetch are refused); it may load a script.
  const b64 = f => fs.readFileSync(f).toString("base64");
  fs.writeFileSync(path.join(run, "data.js"), `window.__SMOKE__ = { wav: "${b64(opt.wav)}", csv: "${b64(opt.csv)}" };\n`);
  const still = path.join(run, "still.html"), stillDir = path.join(run, "profile-still");
  if (opt.page) {
    // The page as a corrector has it after a minute: the label loaded, one part focused, one of its notes selected.
    const load = `\nloadCSVText(${JSON.stringify(fs.readFileSync(opt.csv, "utf8"))}, ${JSON.stringify(tokens.__CSVNAME__)});\n`
      + `el("focus").value = "BARITONE"; el("focus").dispatchEvent(new Event("change"));\n`
      + `S.sel = S.notes.find(o => o.part === "BARITONE").id; update();\n`;
    fs.writeFileSync(still, html.slice(0, end) + load + html.slice(end));
    fs.mkdirSync(stillDir);
    fs.writeFileSync(path.join(stillDir, "user.js"), userJS);
  }

  /* ------------------------------------------------ what was asked of the proxy */
  // A fresh Firefox asks its own services (region, remote settings, push) at
  // start-up. These domains are Mozilla's; a connection to any other host is
  // not Firefox's to make, so it is the page's — and a failure.
  const MOZILLA = ["services.mozilla.com", "mozilla.com", "mozilla.org", "mozaws.net", "mozgcp.net", "firefox.com"];
  const askedHost = line => {
    let m = /^CONNECT\s+([^:\s]+):\d+/i.exec(line);
    if (m) return m[1].toLowerCase();
    if ((m = /^(?:GET|POST|PUT|HEAD|DELETE|OPTIONS|PATCH)\s+(\S+)/i.exec(line))) {
      return (m[1].replace(/^[a-z]+:\/\//i, "").split("/")[0].split(":")[0] || "").toLowerCase();
    }
    return "";
  };
  const mozillas = h => MOZILLA.some(d => h === d || h.endsWith("." + d));
  const tally = list => { const c = {}; for (const a of list) { const h = askedHost(a.line) || "(not a request the proxy could read)"; c[h] = (c[h] || 0) + 1; }
    return Object.entries(c).sort((x, y) => y[1] - x[1] || x[0].localeCompare(y[0])); };
  const listHosts = t => t.map(([h, n]) => `${h} ×${n}`).join(", ") || "nothing";
  const room = what => {
    if (freeKB() >= MIN_FREE_TO_START_KB) return true;
    say(`not started, ${what}: only ${Math.round(freeKB() / 1024)} MB of memory free on this machine`);
    return false;
  };
  // Waits for a session to empty, as long as it reasonably can; how many processes are left in it.
  async function gone(ff) {
    for (const t0 = Date.now(); sessionKB(ff.pid).members && Date.now() - t0 < 5000;) await sleep(250);
    return sessionKB(ff.pid).members;
  }
  // A Firefox on a page of its own, kept open for a while under the same guards and stopped the same way.
  async function openFor(args, profileDir, log, ms) {
    const ff = firefox(args, profileDir, log), t0 = Date.now();
    let why = "done", peakKB = 0;
    for (;;) {
      if (ff.exitCode !== null || ff.signalCode !== null || !alive(ff.pid)) { why = "exited"; break; }
      if (Date.now() - t0 > ms) { why = "done"; break; }
      const kb = sessionKB(ff.pid), free = freeKB();
      peakKB = Math.max(peakKB, kb);
      if (kb > LIMIT_KB) { why = `WATCHDOG: ${kb} KB proportional set size, over ${LIMIT_KB} — killed`; break; }
      if (free < MIN_FREE_WHILE_RUNNING_KB) { why = `WATCHDOG: under ${Math.round(free / 1024)} MB free on the machine — killed`; break; }
      await sleep(250);
    }
    killGroup(ff, profileDir);
    peakKB = Math.max(peakKB, sessionKB(ff.pid));
    const left = await gone(ff);
    return { why, left, peakKB, seconds: (Date.now() - t0) / 1000 };      // why: "done" (its time was up), "exited", or a watchdog's words
  }

  /* -------------------------------------------------------------- the first run */
  const out = [], say = line => out.push(line);
  let problems = 0;
  const report = (ok, what) => { if (!ok) problems++; say(`${ok ? "ok   " : "FAIL "} ${what}`); };
  const resultPath = path.join(dl, "RESULT.json");
  const started = Date.now();
  let peakKB = 0;
  const ff = firefox(["--window-size=1500,1000", fileUrl(path.join(run, "smoke.html"))], profileDir, path.join(run, "firefox.log"));
  let why = "done";
  while (!fs.existsSync(resultPath)) {
    if (ff.exitCode !== null || ff.signalCode !== null || !alive(ff.pid)) {
      why = `Firefox died ${((Date.now() - started) / 1000).toFixed(1)} s after starting, before the page reported (firefox.log is in the run directory)`;
      break;
    }
    const kb = sessionKB(ff.pid), free = freeKB();
    peakKB = Math.max(peakKB, kb);
    if (kb > LIMIT_KB) { why = `WATCHDOG: ${kb} KB proportional set size, over ${LIMIT_KB} — killed`; break; }
    if (free < MIN_FREE_WHILE_RUNNING_KB) { why = `WATCHDOG: under ${Math.round(free / 1024)} MB free on the machine — killed`; break; }
    if (Date.now() - started > deadlineMs) { why = "WATCHDOG: deadline — killed"; break; }
    await sleep(250);
  }
  // let the page's own downloads finish, then stop Firefox whatever happened
  for (const t0 = Date.now(); Date.now() - t0 < 8000;) {
    const files = fs.readdirSync(dl);
    if (["truth.csv", "session.csv", "RESULT.json"].every(w => files.some(f => f.endsWith(w)))) break;
    await sleep(500);
  }
  peakKB = Math.max(peakKB, sessionKB(ff.pid));
  killGroup(ff, profileDir);
  const left = await gone(ff);
  report(!left, left ? `FAIL ${left} process(es) of this run's Firefox are still alive` : "nothing of this run's Firefox is left running");
  const elapsed = (Date.now() - started) / 1000, pageAsked = asked.splice(0);   // from here on, other Firefoxes ask

  if (!fs.existsSync(resultPath)) {
    say(`FAIL  no RESULT.json: ${why}`);
    console.log(out.join("\n"));
    console.error(fs.readFileSync(path.join(run, "firefox.log"), "utf8").split("\n").filter(l => !/mimeapps|GLib-GIO/.test(l)).slice(0, 12).join("\n"));
    console.error(`smoke_firefox: run directory ${run}`);
    return 1;
  }

  /* ------------------------------------------------------------------- the report */
  let R;
  try { R = JSON.parse(fs.readFileSync(resultPath, "utf8")); } catch (e) { say(`FAIL  RESULT.json unreadable: ${e}`); console.log(out.join("\n")); return 1; }
  say(`environment: ${R.info.browser}; window ${R.info.window}`);
  say(`in the page: ${R.info.seconds} s; Firefox ${elapsed} s wall, peak ${Math.round(peakKB / 1024)} MB proportional set size`);
  say(`audio context: ${R.info.audio}`);
  if (R.fatal) report(false, `the run stopped: ${R.fatal}`);
  for (const c of R.checks) say(`${c.ok ? "ok   " : "FAIL "} ${c.what}${c.detail ? `  —  ${c.detail}` : ""}`);
  for (const k of Object.keys(R.png || {})) {
    const file = path.join(run, `roll-${k}.png`);
    fs.writeFileSync(file, Buffer.from(R.png[k].split(",")[1], "base64"));
    say(`roll as the page drew it (${k}): ${file}`);
  }
  const db = x => { const v = +x.toFixed(1) + 0; return `${v > 0 ? "+" : ""}${v.toFixed(1)} dB`; };   // 0, not -0 or +-0.0
  for (const [title, key] of [["low cut 250 Hz", "low_cut_250"], ["high cut 600 Hz", "high_cut_600"]]) {
    const r = R.info[key];
    if (!r) continue;
    say(`${title}, measured — decibels out for the same level in, at:`);
    say("    " + "".padEnd(28) + r.db_at_hz.map(x => String(x).padStart(7)).join(""));
    for (const [name, k] of [["no filter at all", "unfiltered"], ["through the page", "page"], ["the page, cut-offs pinned", "page_pinned"], ["the browser's filter, alone", "bare_filter"], ["textbook", "textbook"]]) {
      say("    " + name.padEnd(28) + r[k].map(x => `${x >= 0 ? "+" : ""}${x.toFixed(1)}`.padStart(7)).join(""));
    }
  }
  if (R.info.nearest_textbook_q) {
    say(`against the textbook's second-order filter — the Q of one that comes nearest to the ten points above, and how far it is still off, at its worst. The page sets Q 0.7071:`);
    for (const [name, k] of [["low cut 250 Hz (a high-pass)", "low_cut_250"], ["high cut 600 Hz (a low-pass)", "high_cut_600"]]) {
      const v = R.info.nearest_textbook_q[k];
      if (v) say(`    ${name.padEnd(30)} nearest: Q ${String(v.q).padEnd(7)} still ${v.still_off_db.toFixed(2)} dB off what was measured`);
    }
  }
  { const q = R.info.q;
    if (q) {
      say(`what Q does in this browser, at a 600 Hz cut-off — for the textbook's filter the level at the cut-off is Q itself:`);
      say("    " + "".padEnd(36) + q.set_q.map(x => `Q ${x}`.padStart(12)).join(""));
      for (const [name, k, cell] of [
        ["low-pass: at the cut-off, measured", "lowpass", v => db(v.at_the_cut_db)],
        ["low-pass: nearest textbook Q", "lowpass", v => String(v.nearest_q)],
        ["... still off, at its worst", "lowpass", v => `${v.still_off_db.toFixed(2)} dB`],
        ["high-pass: at the cut-off, measured", "highpass", v => db(v.at_the_cut_db)],
        ["high-pass: nearest textbook Q", "highpass", v => String(v.nearest_q)],
        ["... still off, at its worst", "highpass", v => `${v.still_off_db.toFixed(2)} dB`],
        ["textbook, at the cut-off", null, (v, i) => db(q.textbook_db_at_the_cut[i])],
      ]) {
        say("    " + name.padEnd(36) + (k ? q[k] : q.set_q).map((v, i) => cell(v, i).padStart(12)).join(""));
      }
    } }
  if (R.info.mono_to_stereo) {
    const rows = Object.entries(R.info.mono_to_stereo), w = Math.max(...rows.map(([name]) => name.length));
    say(`a one-channel recording by thirteen roads through this Firefox — level out for the same level in, left ear and right ear:`);
    for (const [name, v] of rows) say(`    ${name.padEnd(w)}   left ${db(v.left_db)}, right ${db(v.right_db)}`);
  }
  say(`in the page's source: ${hits.length ? hits.map(h => `line ${h.line} ${h.text} (${h.what})`).join("; ") : "no URL, no request or socket API, no worker, no external script, style or image"}`);

  /* --------------------------------------------- the network: the page's, or Firefox's own? */
  const pageHosts = tally(pageAsked);
  say(`connections offered to the proxy — the only route out of this Firefox:`);
  say(`  with the page, ${elapsed.toFixed(1)} s: ${pageAsked.length} — ${listHosts(pageHosts)}`);
  let blank = null;
  if (pageAsked.length && room("the same Firefox on a blank page, for comparison")) {
    const dir = path.join(run, "profile-blank"), blankPage = path.join(run, "blank.html");
    fs.mkdirSync(dir); fs.writeFileSync(path.join(dir, "user.js"), userJS);
    fs.writeFileSync(blankPage, "<!doctype html><title>nothing</title>\n");
    blank = await openFor(["--window-size=1500,1000", fileUrl(blankPage)], dir, path.join(run, "firefox-blank.log"), Math.max(10, elapsed) * 1000);
    blank.asked = asked.splice(0);
    say(`  with a BLANK page, the same Firefox started the same way, ${blank.seconds.toFixed(1)} s: ${blank.asked.length} — ${listHosts(tally(blank.asked))}`);
    report(!blank.left, blank.left ? `FAIL ${blank.left} process(es) of the blank run's Firefox are still alive` : "nothing of the blank run's Firefox is left running");
    report(blank.why === "done", blank.why === "done" ? "the blank run ran for its time and was stopped" : `the blank run ended early: ${blank.why}`);
  }
  const blankHosts = new Set((blank ? tally(blank.asked) : []).map(e => e[0])), strangers = pageHosts.filter(([h]) => !blankHosts.has(h) && !mozillas(h));
  report(hits.length === 0 && strangers.length === 0, hits.length
    ? "FAIL the page's source has a way to reach the network (see above)"
    : pageAsked.length === 0
      ? "nothing reached for the network: not the page, not Firefox — the proxy was offered no connection"
      : strangers.length
        ? `something offered the proxy a connection that is neither the blank run's nor to a Mozilla service domain: ${listHosts(strangers)}`
        : `every connection offered ${blank ? "is one the blank run also offered, or " : "is "}to a Mozilla service domain — Firefox's own start-up, not the page's`);

  // what the Save buttons wrote, compared with the committed file
  const truth = fs.readdirSync(dl).find(f => f.endsWith("_truth.csv")), session = fs.readdirSync(dl).find(f => f.endsWith("_session.csv"));
  const committed = fs.readFileSync(opt.csv);
  const same = f => f && Buffer.compare(fs.readFileSync(path.join(dl, f)), committed) === 0;
  const reached = what => (R.fatal ? `FAIL not reached — the run stopped earlier: ${what}` : null);
  report(!!truth, reached('"download truth .csv"') || (truth ? `"download truth .csv" wrote ${truth}` : `"download truth .csv" was pressed and wrote no file`));
  report(same(truth), reached("comparing the downloaded truth with the committed label") || (same(truth) ? "...and it is the committed label, byte for byte" : "...but it differs from the committed label"));
  const sess = session ? fs.readFileSync(path.join(dl, session), "utf8") : "";
  report(/^part,start_s,end_s,midi,support,checked\r?\n/.test(sess) && sess.trim().split(/\r?\n/).length === 347,
    reached('"save session .csv"') || (session ? `"save session .csv" wrote ${session} (${sess.trim().split(/\r?\n/).length - 1} rows, with the checked column)` : `"save session .csv" was pressed and wrote no file`));

  if (why !== "done") report(false, `WATCHDOG  ${why}`);

  /* -------------------------------------------------------- the whole page, once */
  const shotTaken = opt.page && room("the screenshot run");
  if (shotTaken) {
    // --screenshot mode writes the file and exits; its session is stopped the same way, in case it does not.
    const shot = path.join(run, "page.png");
    const run2 = await openFor(["--window-size=1500,1000", "--screenshot", shot, fileUrl(still)], stillDir, path.join(run, "firefox-still.log"), 90000);
    asked.splice(0);                                       // this Firefox's own start-up is not the page's either
    report(run2.why === "exited" && fs.existsSync(shot), run2.why === "exited" && fs.existsSync(shot)
      ? "the whole page with the label loaded was taken" : `could not take the whole-page screenshot (${run2.why})`);
    report(!run2.left, run2.left ? `FAIL ${run2.left} process(es) of the screenshot run's Firefox are still alive` : "nothing of the screenshot run's Firefox is left running");
  } else if (opt.page) report(false, "the whole-page screenshot was not taken");

  proxy.close();
  const bad = R.checks.filter(c => !c.ok).length;
  console.log(out.join("\n"));
  console.log(`${R.checks.length - bad} of ${R.checks.length} in-page checks passed; ${problems} other problem${problems === 1 ? "" : "s"}; ${bad || problems ? "NOT CLEAN" : "clean"}. Run directory: ${run}`);
  return bad || problems ? 1 : 0;
}

main().then(code => process.exit(code), e => { console.error(`smoke_firefox: ${e && e.stack || e}`); process.exit(1); });
