/* Injected by scripts/groundtruth/smoke_firefox.js INSIDE the page's closure,
   just before the page's script closes, so that it can reach what the page
   keeps to itself. It is a test, not part of correct.html. __WAVNAME__ and
   __CSVNAME__ are replaced by the driver, which also puts the recording and
   the label next to the page as data.js (a page opened from file:// may not
   read other files; it may load a script).

   In a real Firefox it: picks the real recording and the committed label
   through the page's own file fields; reads the roll back from the canvas
   pixels; renders the page's OWN balance, mid/side, band and tone code on an
   OfflineAudioContext and measures what comes out; drives the page's clock to
   see the playhead, the loop and the speed do what they should (this Firefox
   has no audio device, so sound itself is not heard here); drives the edits
   with DOM events; presses the Save buttons. The result leaves the page as
   one download, RESULT.json, which the driver reads back. */
{
  const WAV_NAME = "__WAVNAME__", CSV_NAME = "__CSVNAME__";
  const R = { checks: [], info: {}, errors: [], png: {} };
  const check = (cond, what, detail) => R.checks.push({ ok: !!cond, what, detail: detail === undefined ? "" : String(detail) });
  const near = (a, b, eps) => Math.abs(a - b) <= eps;
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  const T0 = performance.now();
  window.addEventListener("error", e => R.errors.push(`${e.message} @${e.lineno}`));
  window.addEventListener("unhandledrejection", e => R.errors.push(`unhandled rejection: ${(e.reason && e.reason.message) || e.reason}`));

  (async () => {
    try {
      await sleep(500);                                 // a download clicked during start-up is dropped
      const cv = el("roll"), box = () => cv.getBoundingClientRect();
      // the two files, as this test's own script loads them (not the page)
      const data = await new Promise((res, rej) => {
        const s = document.createElement("script");
        s.src = "data.js";
        s.onload = () => (window.__SMOKE__ ? res(window.__SMOKE__) : rej(new Error("data.js gave nothing")));
        s.onerror = () => rej(new Error("data.js did not load"));
        document.head.appendChild(s);
      });
      const bytes = b64 => { const s = atob(b64), u = new Uint8Array(s.length); for (let i = 0; i < s.length; i++) u[i] = s.charCodeAt(i); return u; };
      const pick = (id, file) => {                      // what choosing a file in the field does
        const inp = el(id), dt = new DataTransfer();
        dt.items.add(file); inp.files = dt.files; inp.dispatchEvent(new Event("change"));
      };

      /* ------------------------------------------------------------ the window */
      { const v = navigator.userAgent.match(/Firefox\/([\d.]+)/);     // "Firefox 160.0 on Linux x86_64"
        R.info.browser = `${v ? "Firefox " + v[1] : navigator.userAgent}${navigator.platform ? " on " + navigator.platform : ""}`; }
      R.info.window = `${innerWidth} x ${innerHeight}, devicePixelRatio ${devicePixelRatio}`;
      let frames = 0;
      { const stop = performance.now() + 300, count = () => { frames++; if (performance.now() < stop) requestAnimationFrame(count); };
        requestAnimationFrame(count); await sleep(400); }
      check(cv.clientWidth >= 900 && cv.clientHeight >= 350, "the roll fills the window",
        `${cv.clientWidth} x ${cv.clientHeight} CSS px; ${frames} animation frames in 0.3 s`);

      /* ------------------------------------------- the recording and the label */
      el("fileStart").value = "0";
      pick("audioFile", new File([bytes(data.wav)], WAV_NAME, { type: "audio/wav" }));
      for (let i = 0; i < 1500 && !buf && !/could not decode/.test(el("msg").textContent); i++) await sleep(20);
      check(buf && near(buf.duration, 130, 0.05), "the recording is picked up by its file field and decoded",
        buf ? `${buf.numberOfChannels} channels, ${buf.duration.toFixed(2)} s, ${buf.sampleRate} Hz` : el("msg").textContent);
      check(buf && buf.numberOfChannels === 2 && buf.sampleRate === 44100, "...stereo, 44.1 kHz");
      check(/stereo, 130\.0 s/.test(el("msg").textContent), "the page says what it loaded", el("msg").textContent);

      const csvText = new TextDecoder().decode(bytes(data.csv));
      pick("csvFile", new File([csvText], CSV_NAME, { type: "text/csv" }));
      for (let i = 0; i < 400 && S.notes.length !== 346; i++) await sleep(25);
      check(S.notes.length === 346, "the label is picked up by its file field", `${S.notes.length} notes`);
      check(exportTruth() === csvText, "...and saved with no edit it is byte for byte the committed file");
      check(near(S.tMin, 90, 1e-9) && near(S.tMax, 131, 1e-9) && near(S.view.t0, S.tMin, 1e-9),
        "the view shows the whole label, rounded out to whole seconds: from the second its first note starts in to the second its last note ends in",
        `${S.view.pps.toFixed(1)} px/s over ${S.tMin.toFixed(3)}-${S.tMax.toFixed(3)} s; last note ends at ${Math.max(...S.notes.map(o => o.e)).toFixed(3)} s`);
      check(/346 notes/.test(el("counts").textContent) && !/MODIFIED/.test(el("counts").textContent),
        "the status line counts the notes and does not say modified", el("counts").textContent);

      /* --------------------------------------------------- what is on the roll */
      await sleep(150);
      const g = cv.getContext("2d"), dpr = devicePixelRatio || 1, BG = [15, 17, 22];
      // The page leaves the roll's own background to the canvas's CSS colour and paints on top with alpha,
      // so a pixel is what a viewer sees only once it is laid over that colour: #0f1116.
      const px = (x, y) => { const d = g.getImageData(Math.round(x * dpr), Math.round(y * dpr), 1, 1).data; return [0, 1, 2].map(i => (d[i] * d[3] + BG[i] * (255 - d[3])) / 255); };
      const snap = () => {                         // the roll as it is seen, not as it is stored
        const c = document.createElement("canvas"); c.width = cv.width; c.height = cv.height;
        const k = c.getContext("2d"); k.fillStyle = "#0f1116"; k.fillRect(0, 0, c.width, c.height); k.drawImage(cv, 0, 0);
        return c.toDataURL("image/png");
      };
      const off = (p, h) => Math.max(...[0, 1, 2].map(i => Math.abs(p[i] - parseInt(h.slice(1 + 2 * i, 3 + 2 * i), 16))));
      check(off(px(30, RULER + 10), "#1d222a") <= 2 && off(px(30, 5), "#171b22") <= 2, "the ruler and the name column are drawn where the page puts them");
      let named = 0;
      for (const p of PARTS) {
        const y0 = Math.round(laneTop(p));
        scan: for (let y = Math.max(0, y0 - 1); y < y0 + 13; y++) for (let x = 2; x < 40; x++) {
          if (off(px(x, y), PART_COLOUR[p]) <= 40) { named++; break scan; }
        }
      }
      check(named === PARTS.length, "every lane shows its part's name in its colour", `${named} of ${PARTS.length}`);
      const fill = n => (n.added ? ADDED : Number.isNaN(n.supN) ? NO_SUP : SUP_COLOUR[clamp(n.supN, 0, 4)]);
      const rect = n => { layout(); const y = yOf(n.part, n.midi); return { x: Math.max(X(n.s), LABEL_W), y, w: Math.max(2, (n.e - n.s) * S.view.pps), h: Math.max(2, semiH(n.part) - 1) }; };
      const long = S.notes.reduce((a, b) => (b.e - b.s > a.e - a.s ? b : a)), r0 = rect(long);
      let inside = 0;
      for (let y = Math.ceil(r0.y); y < r0.y + r0.h; y++) for (let x = Math.ceil(r0.x + 2); x < Math.min(r0.x + r0.w, r0.x + 10); x++) if (off(px(x, y), fill(long)) <= 8) inside++;
      check(inside >= 2 && off(px(r0.x + 3, r0.y - 3), fill(long)) > 40 && off(px(r0.x + 3, r0.y + r0.h + 3), fill(long)) > 40,
        "a note is drawn where the page says it is: its colour inside its rectangle, not above or below it",
        `${long.part} ${midiName(long.midi)} ${long.s.toFixed(2)}-${long.e.toFixed(2)} s; rectangle ${r0.w.toFixed(0)} x ${r0.h.toFixed(1)} px`);
      seek(110); setLoop(109, 111, true); await sleep(150);
      const at = Math.round(X(110));
      check(off(px(at, RULER / 2), "#7cc4ff") <= 2, "the playhead is drawn at its time", `${S.ph} s, pixel column ${at}`);
      check(off(px(at + 1, RULER / 2), "#7cc4ff") > 40, "...one pixel wide: the next column is the ruler again");
      check(off(px(Math.round(X(109.5)), 1), "#7cc4ff") <= 8 && off(px(Math.round(X(112)), 1), "#7cc4ff") > 40, "the loop is drawn as a band on the ruler, only inside the loop");
      R.png.whole = snap();

      /* -------------------------------------------------------- the review queue */
      el("nextBtn").click(); await sleep(150);
      const first = byId(S.sel), least = Math.min(...S.notes.map(o => (Number.isNaN(o.supN) ? 9 : o.supN)));
      check(first && first.supN === least && S.loop.on, "Next goes to a note of the least support and switches the loop on",
        first ? `${first.part} ${midiName(first.midi)}, support ${first.supN}; loop ${S.loop.a.toFixed(2)}-${S.loop.b.toFixed(2)} s` : "nothing selected");
      check(X(first.s) >= LABEL_W && X(first.e) <= L.W, "...and brings it into the window", `${X(first.s).toFixed(0)}-${X(first.e).toFixed(0)} px of ${L.W.toFixed(0)}`);
      check(/^loop \d/.test(el("loopBtn").textContent), "the loop button shows where the loop is", el("loopBtn").textContent);
      R.png.zoomed = snap();
      const wasId = S.sel;
      el("checkBtn").click();
      check(S.notes.find(o => o.id === wasId).checked && S.sel !== wasId, "Mark checked ticks the note and moves on");
      check(/checked 1 ·/.test(el("counts").textContent) && /MODIFIED/.test(el("counts").textContent), "the status line says: one checked, modified", el("counts").textContent);
      undo();
      check(!S.notes.find(o => o.id === wasId).checked, "undo unticks it");

      /* ------------------------------------------------------------ the live graph
         This Firefox was started without an audio device (see the driver), and
         a live context without one never leaves "suspended": its clock does
         not move. So what is checked here is what the page builds and tells
         the nodes it builds, and the page's own clock arithmetic (where the
         playhead is, the loop, speed, what sounds when), driven by a clock
         this test supplies in place of the context's. Sound reaching a
         speaker is NOT checked by this run. */
      setLoop(95, 96, true); seek(95.8);
      R.info.audio = `${ctx.state}, ${ctx.sampleRate} Hz — no audio device in this run, so the clock below is the test's`;
      let now = ctx.currentTime, resumed = 0, moving = false;
      const resume0 = ctx.resume.bind(ctx);
      ctx.resume = () => { resumed++; return resume0(); };
      Object.defineProperty(ctx, "currentTime", { get: () => now, configurable: true });
      const clock = on => {                                // lets the clock run with the wall clock, frame by frame
        if (on === moving) return;
        moving = on;
        if (!on) return;
        const n0 = now, w0 = performance.now();
        const step = () => { if (!moving) return; now = n0 + (performance.now() - w0) / 1000; requestAnimationFrame(step); };
        requestAnimationFrame(step);
      };
      play(); clock(true); await sleep(700); clock(false);
      check(resumed === 1, "play() asks the context to run: one that had been waiting for a key or a click starts here", `${resumed} calls of resume()`);
      check(playing && S.ph >= 95 && S.ph < 95.65, "the playhead follows the clock, and the loop brings it back",
        `0.7 s after starting at 95.80 s it is at ${S.ph.toFixed(3)} (loop 95-96 s)`);
      check(src && src.loop && src.buffer === buf && near(src.loopStart, 95, 1e-6) && near(src.loopEnd, 96, 1e-6) && near(src.playbackRate.value, 1, 1e-6),
        "what plays is the recording: one looping source over the loop, at 1x");
      check(scheduled.size > 0, "the label's notes are being given their tones", `${scheduled.size} scheduled, ${voices.size} sounding`);
      pause(); const held = S.ph; await sleep(250);
      check(!playing && near(S.ph, held, 1e-9), "pause leaves the playhead where it stopped", `${held.toFixed(3)} s`);
      el("speed").value = "0.5"; el("speed").dispatchEvent(new Event("change"));
      seek(95.2); play(); clock(true);
      const w1 = performance.now(); await sleep(600);
      clock(false);
      const adv = S.ph - 95.2, wall = (performance.now() - w1) / 1000;
      pause();
      check(near(adv, 0.5 * wall, 0.1), "half speed moves the playhead at half speed", `${adv.toFixed(3)} s of song in ${wall.toFixed(3)} s`);
      el("speed").value = "1"; el("speed").dispatchEvent(new Event("change"));
      el("stopBtn").click();
      check(near(S.ph, 95, 1e-9) && !playing, "Stop goes back to the start of the loop", S.ph.toFixed(3));

      /* ----------------------------------- the listening tools, rendered offline
         The page's own functions, run on an OfflineAudioContext so that what
         they make can be measured. The live graph is put back afterwards. */
      const live = { ctx, master, hp, lp, toneBus, mat };
      const setVal = (id, v, name = "input") => { el(id).value = String(v); el(id).dispatchEvent(new Event(name)); };
      const SR = 44100, A0 = 0.3, A1 = 0.9;                       // measured between 0.3 s and 0.9 s
      const idx = () => [Math.floor(A0 * SR), Math.floor(A1 * SR)];
      const rms = d => { let s = 0; for (let i = 0; i < d.length; i++) s += d[i] * d[i]; return Math.sqrt(s / d.length); };   // of the slice it is given
      const amp = (d, f) => { let re = 0, im = 0; const [a, b] = idx(), w = 2 * Math.PI * f / SR;
        for (let i = a; i < b; i++) { re += d[i] * Math.cos(w * i); im -= d[i] * Math.sin(w * i); } return 2 * Math.hypot(re, im) / (b - a); };
      const peakHz = d => { let best = -1, f0 = 0; for (let f = 430; f <= 456; f += 0.25) { const a = amp(d, f); if (a > best) { best = a; f0 = f; } } return f0; };
      const db = x => `${(20 * Math.log10(Math.max(x, 1e-9))).toFixed(1)} dB`;
      const rel = (d, f) => db(amp(d, f) / 0.5);                  // level of a tone relative to what went in
      const relNum = (d, f) => 20 * Math.log10(Math.max(amp(d, f) / 0.5, 1e-6));   // the same, as a number
      // What the cuts do across the band, in decibels relative to what went in: ten tones at once, each with a
      // whole number of cycles in the measuring window. Measured four ways — with no filter at all (that is
      // the measuring itself: every entry of it should be 0.00), through the chain the page builds (its
      // cut-offs set the way the page sets them), through the same chain with the cut-offs pinned, and through
      // a filter this test makes itself. The textbook's numbers stand next to them. Information for whoever
      // wonders about a number above.
      const BAND = [100, 150, 200, 300, 450, 600, 900, 1200, 1800, 3000];
      const book = (f, cut, high) => {               // a textbook second-order filter, flat passband, 12 dB per octave
        const u = Math.pow(f / cut, 4);
        return +(10 * Math.log10(high ? u / (1 + u) : 1 / (1 + u))).toFixed(2);
      };
      const bandTones = c => {
        const b = c.createBuffer(2, SR, SR), d = b.getChannelData(0);
        for (let i = 0; i < SR; i++) d[i] = 0.1 * BAND.reduce((a, f) => a + Math.sin(2 * Math.PI * f * i / SR), 0);
        const s = c.createBufferSource(); s.buffer = b; s.start(0); return s;
      };
      const decibels = d => BAND.map(f => +(20 * Math.log10(amp(d, f) / 0.1)).toFixed(2));
      // the browser's own filter, alone, on the ten tones
      const bare = async (type, cut, q) => {
        const c = new OfflineAudioContext(2, SR, SR), f = c.createBiquadFilter();
        f.type = type; f.frequency.value = cut; f.Q.value = q;
        bandTones(c).connect(f); f.connect(c.destination);
        return decibels((await c.startRendering()).getChannelData(0));
      };
      const response = async (cut, high) => {
        const page = decibels((await render(c => bandTones(c).connect(mat.in[0])))[0]);
        const pinned = decibels((await render(c => {
          bandTones(c).connect(mat.in[0]);
          for (const n of [hp, lp]) n.frequency.cancelScheduledValues(0);
          hp.frequency.value = lowcutHz() || 10; lp.frequency.value = Number.isFinite(highcutHz()) ? highcutHz() : ctx.sampleRate / 2;
        }))[0]);
        const none = decibels((await render(c => bandTones(c).connect(c.destination)))[0]);
        return { db_at_hz: BAND, unfiltered: none, page, page_pinned: pinned, bare_filter: await bare(high ? "highpass" : "lowpass", cut, 0.7071),
          textbook: BAND.map(x => book(x, cut, high)) };
      };
      async function render(feed) {
        ctx = master = hp = lp = toneBus = null; mat = null;        // the page's chain, built anew by the page's code
        ctx = new OfflineAudioContext(2, SR, SR);
        buildChain(); buildMatrix();
        feed(ctx);
        const b = await ctx.startRendering();
        return [b.getChannelData(0), b.getChannelData(1)];
      }
      // a recording to play: a 330 Hz tone in the left channel and, unless told
      // otherwise, a 520 Hz tone in the right; each at amplitude 0.5. null for
      // the right leaves that channel silent. (A mono recording goes through the
      // page's file field, further down.)
      const stereo = (fL, fR = 520) => c => {
        const b = c.createBuffer(2, SR, SR), l = b.getChannelData(0), r = b.getChannelData(1);
        for (let i = 0; i < SR; i++) { l[i] = 0.5 * Math.sin(2 * Math.PI * fL * i / SR); r[i] = fR ? 0.5 * Math.sin(2 * Math.PI * fR * i / SR) : 0; }
        const s = c.createBufferSource(); s.buffer = b; s.connect(mat.in[0]); s.start(0);
      };
      setVal("balance", 50); setVal("mode", "normal", "change"); setVal("lowcut", FREQS.length); setVal("highcut", 0);
      let o = await render(stereo(330));
      check(near(amp(o[0], 330), 0.5, 0.025) && near(amp(o[1], 520), 0.5, 0.025), "stereo, balance centred: each ear gets its own channel at full level",
        `left ${rel(o[0], 330)}, right ${rel(o[1], 520)}`);
      check(amp(o[0], 520) < 0.005 && amp(o[1], 330) < 0.005, "...and nothing of the other one", `left ${rel(o[0], 520)}, right ${rel(o[1], 330)}`);
      setVal("balance", 0); o = await render(stereo(330));
      check(near(amp(o[0], 330), Math.SQRT2 / 2, 0.035) && amp(o[1], 520) < 0.005, "balance hard left: the left channel alone, 3 dB louder", `left ${rel(o[0], 330)}, right ${rel(o[1], 520)}`);
      setVal("balance", 100); o = await render(stereo(330));
      check(near(amp(o[1], 520), Math.SQRT2 / 2, 0.035) && amp(o[0], 330) < 0.005, "balance hard right: the right channel alone", `left ${rel(o[0], 330)}, right ${rel(o[1], 520)}`);
      setVal("balance", 50); setVal("mode", "mid", "change"); o = await render(stereo(330, 330));
      check(near(amp(o[0], 330), 0.5, 0.025) && near(amp(o[1], 330), 0.5, 0.025), "mid only: what is the same in both channels comes out at full level in both ears", `left ${rel(o[0], 330)}, right ${rel(o[1], 330)}`);
      setVal("mode", "side", "change"); o = await render(stereo(330, 330));
      check(amp(o[0], 330) < 0.002 && amp(o[1], 330) < 0.002, "side only: what is the same in both channels cancels", `left ${rel(o[0], 330)}, right ${rel(o[1], 330)}`);
      o = await render(stereo(330, null));
      check(near(amp(o[0], 330), 0.25, 0.015) && near(amp(o[1], 330), 0.25, 0.015), "...and what is in one channel only comes out at half level in both", `left ${rel(o[0], 330)}, right ${rel(o[1], 330)}`);
      setVal("mode", "normal", "change"); setVal("lowcut", FREQS.indexOf(250)); o = await render(stereo(100, 1000));
      check(amp(o[0], 100) <= 0.13 && near(amp(o[1], 1000), 0.5, 0.04), "low cut 250 Hz: a 100 Hz tone is cut by more than 10 dB, a 1 kHz tone passes", `100 Hz ${rel(o[0], 100)}, 1 kHz ${rel(o[1], 1000)}`);
      check(el("lowcutV").textContent === "250 Hz", "...and the page says so", el("lowcutV").textContent);
      R.info.low_cut_250 = await response(250, true);
      setVal("lowcut", FREQS.length); setVal("highcut", FREQS.indexOf(600) + 1); o = await render(stereo(300, 3000));
      // "Not cut" is not "unchanged": this browser's filter lifts a tone near its cut-off (the tables say by
      // how much), so the tone may come out louder than it went in — up to 2.5 dB here. It must not be cut.
      { const a = amp(o[0], 300) / 0.5;
        check(amp(o[1], 3000) <= 0.13 && a >= 0.96 && a <= 1.33, "high cut 600 Hz: a 3 kHz tone is cut by more than 10 dB; a 300 Hz tone is not cut",
          `300 Hz ${rel(o[0], 300)}, 3 kHz ${rel(o[1], 3000)}`); }
      check(el("highcutV").textContent === "600 Hz", "...and the page says so", el("highcutV").textContent);
      R.info.high_cut_600 = await response(600, false);
      const offBy = key => Math.max(...R.info[key].page.map((v, i) => Math.abs(v - R.info[key].bare_filter[i]))).toFixed(2);
      check(+offBy("low_cut_250") <= 0.15 && +offBy("high_cut_600") <= 0.15,
        "at every one of the ten frequencies the page's chain does what the browser's own filter alone does — nothing else in it shapes the sound",
        `furthest apart: low cut ${offBy("low_cut_250")} dB, high cut ${offBy("high_cut_600")} dB`);
      check([R.info.low_cut_250.unfiltered, R.info.high_cut_600.unfiltered].every(r => r.every(v => Math.abs(v) <= 0.05)),
        "and with no filter in the way the same measuring reads 0.00 dB at all ten",
        `furthest from 0: ${Math.max(...[R.info.low_cut_250.unfiltered, R.info.high_cut_600.unfiltered].flat().map(Math.abs)).toFixed(3)} dB`);
      // What Q does in this browser's filter, next to the textbook's second-order filter — for which the level at
      // its cut-off IS Q, and the whole curve follows from Q. First, for the two tables above (the page sets
      // 0.7071): the Q of a textbook filter that comes nearest to the ten points, and how far it is still off at
      // its worst. Then the same for six settings of Q at one cut-off. Information only: the page does not
      // offer Q.
      const textbook2 = (f, cut, high, q) => { const u = (f / cut) ** 2; return 10 * Math.log10(high ? u * u / ((1 - u) ** 2 + u / (q * q)) : 1 / ((1 - u) ** 2 + u / (q * q))); };
      const nearest = (cut, high, measured) => {
        let best = null;
        for (let q = 0.1; q <= 20; q *= 1.0005) {
          const miss = Math.max(...BAND.map((f, i) => Math.abs(textbook2(f, cut, high, q) - measured[i])));
          if (!best || miss < best.still_off_db) best = { q: +q.toFixed(3), still_off_db: +miss.toFixed(2) };
        }
        return best;
      };
      R.info.nearest_textbook_q = {
        low_cut_250: nearest(250, true, R.info.low_cut_250.bare_filter), high_cut_600: nearest(600, false, R.info.high_cut_600.bare_filter),
      };
      const QS = [0.1, 0.5, 0.7071, 1, 2, 5], at600 = BAND.indexOf(600);
      R.info.q = { set_q: QS, textbook_db_at_the_cut: QS.map(q => +(20 * Math.log10(q)).toFixed(2)), lowpass: [], highpass: [] };
      for (const type of ["lowpass", "highpass"]) for (const q of QS) {
        const curve = await bare(type, 600, q), near = nearest(600, type === "highpass", curve);
        R.info.q[type].push({ at_the_cut_db: curve[at600], nearest_q: near.q, still_off_db: near.still_off_db });
      }
      const says = () => `${el("lowcutV").textContent} / ${el("highcutV").textContent}`;
      setVal("ear", "bass", "change");
      check(says() === "off / 500 Hz", "the ear preset 'bass' sets: low cut off, high cut 500 Hz", says());
      o = await render(stereo(100, 3000));
      check(near(amp(o[0], 100), 0.5, 0.04) && amp(o[1], 3000) <= 0.13, "...and that is what comes out", `100 Hz ${rel(o[0], 100)}, 3 kHz ${rel(o[1], 3000)}`);
      setVal("ear", "inner", "change");
      check(says() === "250 Hz / 1600 Hz", "the ear preset 'inner voices' sets 250 Hz / 1600 Hz", says());
      setVal("ear", "top", "change");
      check(says() === "600 Hz / off", "the ear preset 'top' sets 600 Hz / off", says());
      setVal("ear", "flat", "change");
      check(says() === "off / off", "the ear preset 'flat' clears both", says());
      setVal("tuning", 16, "change"); o = await render(() => tone(69, 0.2, 0.5));
      const f16 = peakHz(o[0]);
      check(near(f16, 440 * Math.pow(2, 16 / 1200), 1.5), "a tone sounds at the label's pitch, moved by the tuning (A4 at +16 c)",
        `peak at ${f16.toFixed(2)} Hz; expected ${(440 * Math.pow(2, 16 / 1200)).toFixed(2)} Hz`);
      setVal("tuning", 0, "change"); o = await render(() => tone(69, 0.2, 0.5));
      check(near(peakHz(o[0]), 440, 1.5), "...and at A = 440 Hz when the tuning is 0", `peak at ${peakHz(o[0]).toFixed(2)} Hz`);
      const sl = o[0];
      check(rms(sl.subarray(0, 0.18 * SR | 0)) < 1e-6 && rms(sl.subarray(0.78 * SR | 0)) < 1e-6 && rms(sl.subarray(0.3 * SR | 0, 0.6 * SR | 0)) > 0.05,
        "the tone starts when the note starts and is silent after it ends");

      ctx = live.ctx; master = live.master; hp = live.hp; lp = live.lp; toneBus = live.toneBus; mat = live.mat;
      setVal("mode", "normal", "change"); setVal("balance", 50); setVal("lowcut", FREQS.length); setVal("highcut", 0);
      setVal("ear", "", "change"); setVal("tuning", 16, "change");
      seek(95.5); play(); clock(true);
      const w2 = performance.now(); await sleep(400);
      clock(false);
      const adv2 = S.ph - 95.5, wall2 = (performance.now() - w2) / 1000;
      pause();
      check(near(adv2, wall2, 0.1), "after all that, the live graph still plays", `${adv2.toFixed(3)} s of song in ${wall2.toFixed(3)} s`);

      /* --------------------------------------- the edits, through real DOM events */
      cv.setPointerCapture = () => {};           // a synthetic event has no real pointer to capture
      // A real pointer reports whole CSS pixels, so these go as whole ones. The roll's left edge is a hair
      // under a whole number of them; sent as fractions, the browser cut them down to whole numbers, and every
      // click landed up to a pixel (5 ms at 200 px/s) left of where it was meant to.
      const cssPx = (x, y) => ({ clientX: Math.round(box().left + x), clientY: Math.round(box().top + y) });
      const PE = (type, x, y, buttons) => cv.dispatchEvent(new PointerEvent(type, Object.assign(cssPx(x, y), {
        pointerId: 1, pointerType: "mouse", button: 0, buttons, isPrimary: true, bubbles: true, cancelable: true })));
      const dragPx = (x0, y0, x1, y1) => { PE("pointerdown", x0, y0, 1); PE("pointermove", (x0 + x1) / 2, (y0 + y1) / 2, 1); PE("pointermove", x1, y1, 1); PE("pointerup", x1, y1, 0); };
      const click = (x, y) => { PE("pointerdown", x, y, 1); PE("pointerup", x, y, 0); };
      const ME = (type, x, y) => cv.dispatchEvent(new MouseEvent(type, Object.assign(cssPx(x, y), { button: type === "contextmenu" ? 2 : 0, bubbles: true, cancelable: true })));
      // a key arrives where a real one does: on the focused element, if any, and bubbles up to the window
      const key = (k, extra) => (document.activeElement || document.body).dispatchEvent(
        new KeyboardEvent("keydown", Object.assign({ key: k, bubbles: true, cancelable: true }, extra)));
      const row = o => exportTruth().split(/\r?\n/).find(l => l.startsWith(`${o.part},${o.s.toFixed(3)},${o.e.toFixed(3)},`));
      // A time and a pitch where the part has no note (the note to be drawn there is `len` long). With
      // `after`, no note of the part starts in that stretch either: a double-click would be cut short by it.
      const free = (part, from, len, after = 0) => {
        layout();
        for (let t = from; t < from + 30; t += 0.37) for (let m = L.ranges[part][0]; m <= L.ranges[part][1]; m++) {
          if (!S.notes.some(o => o.part === part && o.midi === m && o.s < t + len + 0.06 && o.e > t - 0.06)
              && !S.notes.some(o => o.part === part && o.s > t && o.s < t + after)) return { t: r3(t), m };
        }
        return null;
      };
      loadCSVText(csvText, CSV_NAME);
      const N0 = S.notes.length;
      // The longest T2 note that has the machine's support AND room around it: no note of that part at its
      // pitch from 0.1 s before it to 0.6 s after it. The edits below move it 0.2 s and stretch its end 0.35 s,
      // and the page takes the LAST note in the label that lies under the pointer — a neighbour at its pitch
      // would take the press meant for this note's edge. (The longest T2 note has one: chosen by length alone,
      // the test moved this note 26 ms over it, and the neighbour took the press.)
      const crowded = o => S.notes.some(p => p !== o && p.part === o.part && p.midi === o.midi && p.e > o.s - 0.1 && p.s < o.e + 0.6);
      let n = S.notes.filter(o => o.part === "T2" && o.e - o.s > 0.5 && !Number.isNaN(o.supN) && !crowded(o)).sort((a, b) => (b.e - b.s) - (a.e - a.s))[0];
      const s0 = n.s, e0 = n.e, m0 = n.midi;
      // Both edges of this note on the canvas, and where the edits below take them: from 0.3 s before it starts
      // to 0.35 s past where it ends. 200 px/s fits that in this window; a narrower one gets a slower scale.
      layout();
      S.view = { t0: r3(n.s - 0.3), pps: [200, 160, 100, 80, 50].find(p => (n.e - n.s + 0.65) * p <= L.W - LABEL_W - 60) }; update(); await sleep(80);
      const cy = () => yOf(n.part, n.midi) + semiH(n.part) / 2;
      // The time the page reads for a canvas x: a real pointer reports whole CSS pixels, so where an edge is
      // dropped is up to half a pixel (2.5 ms here) from where it was asked for. The expectations below are
      // worked out the page's way, and each still says the edge moved about as far as the drag.
      const tOfX = x => S.view.t0 + (Math.round(box().left + x) - box().left - LABEL_W) / S.view.pps;
      dragPx(X((n.s + n.e) / 2), cy(), X((n.s + n.e) / 2) + 40, cy());
      check(near(n.s, s0 + 0.2, 0.002) && near(n.e, e0 + 0.2, 0.002) && row(n) && !row({ part: n.part, s: s0, e: e0 }),
        "dragging a note moves it", `${s0.toFixed(3)}-${e0.toFixed(3)} s to ${n.s.toFixed(3)}-${n.e.toFixed(3)} s`);
      const eWant = r3(Math.max(tOfX(X(n.e) + 30), n.s + MIN_LEN));
      dragPx(X(n.e) - 2, cy(), X(n.e) + 30, cy());
      check(near(n.s, s0 + 0.2, 0.002) && near(n.e, eWant, 1e-9) && eWant > e0 + 0.3, "dragging its right edge makes it longer", `${n.e.toFixed(3)} s`);
      const sWant = r3(Math.min(Math.max(0, tOfX(X(n.s) + 10)), n.e - MIN_LEN));
      dragPx(X(n.s) + 2, cy(), X(n.s) + 10, cy());
      // The edge goes to where the pointer is (10 px = 0.05 s later), not by the distance it was dragged from the first press.
      check(near(n.s, sWant, 1e-9) && sWant > s0 + 0.24 && near(n.e, eWant, 1e-9), "...and its left edge makes it start later", `${n.s.toFixed(3)} s`);
      dragPx(X((n.s + n.e) / 2), yOf(n.part, n.midi) + 2, X((n.s + n.e) / 2), yOf(n.part, n.midi) - 2 * semiH(n.part) + 2);
      check(n.midi === m0 + 2 && Number.isNaN(n.supN), "dragging a note up two semitones changes its pitch, and it no longer has the machine's support",
        `${midiName(m0)} to ${midiName(n.midi)}`);
      key("ArrowDown"); key("ArrowDown");
      check(n.midi === m0 && near(n.supN, n.supN0, 1e-9), "the down arrow brings the pitch back, and with it the support", `${midiName(n.midi)}, support ${n.supN}`);
      key("ArrowUp", { altKey: true });
      check(n.part === "T1" && n.midi === m0, "Alt+up arrow moves the note to the part above", n.part);
      key("ArrowDown", { altKey: true });
      check(n.part === "T2", "...and Alt+down brings it back", n.part);
      key("ArrowRight");
      check(near(n.s, s0 + 0.26, 0.002) && row(n), "the right arrow nudges it 10 ms later, and the saved row follows", row(n));
      const spot = free("BASS", 100, 0.5), spot2 = free("BASS", spot.t + 1, 0.4, 0.5);
      S.view = { t0: spot.t - 2, pps: 200 }; update(); await sleep(80);
      const y = m => yOf("BASS", m) + 2;
      dragPx(X(spot.t), y(spot.m), X(spot.t + 0.5), y(spot.m));
      const added = S.notes.find(o => o.added && o.part === "BASS");
      check(added && near(added.s, spot.t, 0.002) && near(added.e, spot.t + 0.5, 0.002) && added.midi === spot.m,
        "dragging on empty space adds a note there", added ? `${midiName(added.midi)} ${added.s.toFixed(3)}-${added.e.toFixed(3)} s` : "no note added");
      const next = S.notes.filter(o => o.part === "BASS" && o.s > spot2.t).map(o => o.s).sort((a, b) => a - b)[0];
      click(X(spot2.t), y(spot2.m)); ME("dblclick", X(spot2.t), y(spot2.m));
      const added2 = S.notes.find(o => o.added && o.part === "BASS" && o !== added);
      check(added2 && near(added2.s, spot2.t, 0.002) && near(added2.e, Math.min(spot2.t + 0.4, next), 0.002),
        "a double-click adds a 0.4 s note there (shorter only where the part's next note begins)",
        added2 ? `${added2.s.toFixed(3)}-${added2.e.toFixed(3)} s; next note of the part at ${next === undefined ? "—" : next.toFixed(3)} s` : "no note added");
      n = added;
      click(X(n.s + 0.05), y(n.midi));
      seek(r3(n.s + 0.2)); key("s");
      check(S.notes.length === N0 + 3 && byId(S.sel) !== n && near(byId(S.sel).s, n.s + 0.2, 0.002) && near(n.e, n.s + 0.2, 0.002),
        "S splits the selected note at the playhead", `${byId(S.sel).s.toFixed(3)} s`);
      const second = byId(S.sel);                 // S left the second half selected; J joins from the first
      click(X(n.s + 0.05), y(n.midi));             // n is the first half: the note that was split keeps its start
      key("j");
      check(S.notes.length === N0 + 2 && !S.notes.includes(second) && near(n.e, spot.t + 0.5, 0.002) && S.sel === n.id,
        "J joins the two halves again: the first half takes the second's end", `${n.e.toFixed(3)} s`);
      key("Delete");
      check(S.notes.length === N0 + 1 && !S.notes.includes(n), "Delete removes the selected note");
      ME("contextmenu", X((added2.s + added2.e) / 2), y(added2.midi));
      check(S.notes.length === N0 && !S.notes.includes(added2), "a right-click removes the note under the pointer");
      const edited = exportTruth(), steps = undoStack.length;
      check(edited !== csvText && steps >= 10, "the label is now edited: what it would save differs from the committed file", `${steps} undo steps`);
      while (undoStack.length) undo();
      check(S.notes.length === N0 && exportTruth() === csvText, "undo, repeated, takes every one of those edits back: the file is the committed one again, byte for byte");
      while (redoStack.length) redo();
      check(exportTruth() === edited, "...and redo brings them all back");
      check(!/null/.test(exportTruth()), "...none of them with the word null where a note has no machine support (an undo step is a JSON copy, and JSON has no NaN)",
        (exportTruth().match(/^.*null.*$/m) || ["no null"])[0]);
      while (undoStack.length) undo();

      /* ------------------------------------------------------------ focusing a part
         With five equal lanes a row of the roll is (682 - 28) / 5 / 30 = 4.4 px tall
         in this window. Focusing one part gives its lane three of the seven shares. */
      const choose = part => { el("focus").value = part; el("focus").dispatchEvent(new Event("change")); };
      const tile = () => LANES.every((p, i) => near(L.tops[p], i ? L.tops[LANES[i - 1]] + L.laneHs[LANES[i - 1]] : RULER, 1e-6))
        && near(L.tops.BASS + L.laneHs.BASS, L.H, 1e-6);
      const alone = (part, o) => !S.notes.some(q => q !== o && q.part === part && q.midi === o.midi && q.s < o.e && q.e > o.s);
      const pick2 = part => S.notes.filter(o => o.part === part && o.e - o.s > 0.5 && !Number.isNaN(o.supN) && alone(part, o))
        .sort((a, b) => (b.e - b.s) - (a.e - a.s))[0];
      const rowsOf = o => {                         // pixel rows of the note's own colour, down its middle (clear of the playhead)
        const y = yOf(o.part, o.midi); let x = Math.round(X(o.s + 0.35 * (o.e - o.s)));
        if (Math.abs(x - Math.round(X(S.ph))) <= 2) x += 4;
        let k = 0; for (let r = Math.ceil(y); r < y + semiH(o.part); r++) if (off(px(x, r), fill(o)) <= 8) k++;
        return k;
      };
      const lanesNamed = () => { let k = 0; for (const p of LANES) { const y0 = Math.round(laneTop(p));
        scan: for (let y = Math.max(0, y0 - 1); y < y0 + 13; y++) for (let x = 2; x < 40; x++) if (off(px(x, y), PART_COLOUR[p]) <= 40) { k++; break scan; } }
        return k; };
      layout();
      const equalH = { ...L.laneHs }, H0 = L.H, tall = pick2("BARITONE"), thin = pick2("T1");   // the roll's height is compared as shares: a footer that wraps changes it
      const show = o => { S.view = { t0: o.s - 4, pps: 200 }; update(); };
      show(tall); await sleep(80);
      const before = rowsOf(tall);
      choose("BARITONE"); await sleep(150); layout();
      check(S.focus === "BARITONE" && near(L.laneHs.BARITONE, 3 * L.laneHs.T1, 1e-6) && tile(),
        "choosing a part makes its lane three times the others', and the five still fill the roll from edge to edge",
        LANES.map(p => `${p} ${L.laneHs[p].toFixed(0)} px`).join(", "));
      check(document.activeElement !== el("focus"), "...and the list gives the focus back to the page, so the keys work at once");
      check(lanesNamed() === LANES.length, "...every lane still shows its part's name in its colour", `${lanesNamed()} of ${LANES.length}`);
      const tallRows = rowsOf(tall);
      show(thin); await sleep(80);
      const thinRows = rowsOf(thin);
      show(tall); await sleep(80);
      // What the pixel rows can show depends on the window: a row of the roll is only a few pixels tall in this
      // one, and the page never draws a note under 2 px. The lane is three times as tall (above); that its
      // notes are drawn taller, each by more than one pixel row, is what the pixels say here.
      const boxH = (part, o) => { layout(); return Math.max(2, semiH(part) - 1); };
      check(tallRows >= before + 1 && tallRows >= thinRows + 1, "...and a note of that part is drawn taller: taller than it was, and taller than a note of the other parts",
        `${midiName(tall.midi)} in BARITONE: ${before} rows of its colour before, ${tallRows} now; ${midiName(thin.midi)} in T1: ${thinRows} rows`
        + ` (rectangles ${boxH("BARITONE", tall).toFixed(1)} px and ${boxH("T1", thin).toFixed(1)} px; a row of the roll is ${semiH("BARITONE").toFixed(1)} px and ${semiH("T1").toFixed(1)} px)`);
      show(tall); await sleep(80);
      click(X((tall.s + tall.e) / 2), yOf("BARITONE", tall.midi) + semiH("BARITONE") / 2);
      check(S.sel === tall.id, "a click finds a note in the tall lane", byId(S.sel) ? `${byId(S.sel).part}` : "nothing selected");
      show(thin); await sleep(80);
      click(X((thin.s + thin.e) / 2), yOf("T1", thin.midi) + semiH("T1") / 2);
      check(S.sel === thin.id, "...and one in a lane that is now a seventh of the roll", byId(S.sel) ? `${byId(S.sel).part}` : "nothing selected");
      const read = el("sel").textContent, readBox = el("sel").getBoundingClientRect();
      check(read.startsWith(`T1 ${midiName(thin.midi)} · ${thin.s.toFixed(3)}–${thin.e.toFixed(3)} s · ${(thin.e - thin.s).toFixed(2)} s · machine support ${thin.supN}`)
        && readBox.width > 0 && readBox.right <= innerWidth + 0.5 && readBox.bottom <= innerHeight + 0.5,
        "the footer says what is selected — part, pitch, start and end, length, the machine's support — and shows it inside the window", read);
      const foot = el("foot").getBoundingClientRect();
      check(foot.bottom <= innerHeight + 0.5 && document.documentElement.scrollHeight <= innerHeight + 0.5,
        "the footer is whole inside the window — readout, counts and the key help — with nothing to scroll for",
        `it ends at ${foot.bottom.toFixed(0)} px in a window ${innerHeight} px tall; the page is ${document.documentElement.scrollHeight} px`);
      let hops = 0, wentTo = null;
      for (; hops < 20; hops++) { key("n"); const o = byId(S.sel); if (!o || o.part !== "BARITONE") { wentTo = o ? o.part : "nothing"; break; } }
      check(hops === 20 && !wentTo, "with a part focused, Next goes through that part's notes and only those", `${hops} hops${wentTo ? ", then " + wentTo : ""}`);
      fit(); await sleep(150);
      R.png.focus = snap();
      choose(""); await sleep(150); layout();
      check(S.focus === "" && LANES.every(p => near(L.laneHs[p], L.laneHs.BASS, 1e-9)) && near(L.laneHs.BASS / L.H, equalH.BASS / H0, 1e-9) && tile(),
        "choosing all parts puts the lanes back as they were", `roll ${L.H.toFixed(0)} px, was ${H0.toFixed(0)}`);
      loadCSVText(csvText, CSV_NAME);
      el("dlTruth").click(); await sleep(1200);
      el("dlSession").click(); await sleep(600);
      check(/truth file saved/.test(el("msg").textContent), "the truth button says what it saved", el("msg").textContent);
      check(!/MODIFIED/.test(el("counts").textContent), "...and the label is not called modified", el("counts").textContent);

      /* ----------------------------------------------------------------- the keys */
      el("balance").focus();
      const had = document.activeElement === el("balance");
      el("balance").dispatchEvent(new PointerEvent("pointerup", { bubbles: true }));
      check(had && document.activeElement !== el("balance"), "releasing the pointer on a slider gives the focus back to the page");
      el("speed").focus(); el("speed").dispatchEvent(new Event("change"));
      check(document.activeElement !== el("speed"), "...choosing from the speed list does too");
      el("balance").focus(); key(" "); await sleep(300);
      check(playing && document.activeElement === el("balance"), "Space starts the song while a slider has the focus", `${S.ph.toFixed(3)} s`);
      pause();

      /* ------------------------------------ a mono recording, through the page's own file field
         Last, because it replaces the recording. A one-channel WAV made here — a 330 Hz tone at 0.5 for a
         second — is picked the way a person picks a file. The page should load it as two channels, so that it
         takes the stereo road measured above and comes out of both ears. */
      const monoFile = (() => {
        const n = SR, d = new DataView(new ArrayBuffer(44 + 2 * n)), w = (o, s) => { for (let i = 0; i < s.length; i++) d.setUint8(o + i, s.charCodeAt(i)); };
        w(0, "RIFF"); d.setUint32(4, 36 + 2 * n, true); w(8, "WAVEfmt "); d.setUint32(16, 16, true); d.setUint16(20, 1, true); d.setUint16(22, 1, true);
        d.setUint32(24, SR, true); d.setUint32(28, 2 * SR, true); d.setUint16(32, 2, true); d.setUint16(34, 16, true);
        w(36, "data"); d.setUint32(40, 2 * n, true);
        for (let i = 0; i < n; i++) d.setInt16(44 + 2 * i, Math.round(32767 * 0.5 * Math.sin(2 * Math.PI * 330 * i / SR)), true);
        return new File([d], "mono-330.wav", { type: "audio/wav" });
      })();
      const loaded = buf;
      pick("audioFile", monoFile);
      for (let i = 0; i < 500 && buf === loaded && !/could not decode/.test(el("msg").textContent); i++) await sleep(20);
      check(buf && buf !== loaded && buf.numberOfChannels === 2 && near(buf.duration, 1, 0.01),
        "a mono recording picked by its file field is loaded as two channels", buf ? `${buf.numberOfChannels} channel(s), ${buf.duration.toFixed(2)} s, ${buf.sampleRate} Hz` : el("msg").textContent);
      check(/recording: mono, 1\.0 s/.test(el("msg").textContent), "...and the page still says it is a mono recording", el("msg").textContent);
      let alike = !!buf && buf.numberOfChannels === 2, loudest = 0;
      if (alike) {
        const a = buf.getChannelData(0), b = buf.getChannelData(1);
        alike = a.length === b.length;
        for (let i = 0; alike && i < a.length; i++) { if (a[i] !== b[i]) alike = false; else loudest = Math.max(loudest, Math.abs(a[i])); }
      }
      check(alike && near(loudest, 0.5, 0.001), "...the two being the same samples: the one channel of the file in each", `loudest sample ${loudest.toFixed(4)}`);
      // what comes out of the page's chain when that recording is played
      const keep = { ctx, master, hp, lp, toneBus, mat };          // the page's live graph, as the load left it
      setVal("mode", "normal", "change"); setVal("balance", 50); setVal("lowcut", FREQS.length); setVal("highcut", 0);
      const playIt = c => { const s = c.createBufferSource(); s.buffer = buf; s.connect(mat.in[0]); s.start(0); };
      let m = await render(playIt);
      check(near(amp(m[0], 330), 0.5, 0.025) && near(amp(m[1], 330), 0.5, 0.025), "a mono recording comes out of both ears at full level",
        `left ${rel(m[0], 330)}, right ${rel(m[1], 330)}`);
      setVal("mode", "side", "change"); m = await render(playIt);
      check(amp(m[0], 330) < 0.002 && amp(m[1], 330) < 0.002, "side only on a mono recording is silence",
        `left ${rel(m[0], 330)}, right ${rel(m[1], 330)}`);
      // the same file decoded by this test alone: one channel, as it is in the file
      const raw = await keep.ctx.decodeAudioData(await monoFile.arrayBuffer());
      check(raw.numberOfChannels === 1 && near(raw.duration, 1, 0.01), "...where the file itself has one channel (the same file, decoded by this test alone)",
        `${raw.numberOfChannels} channel(s), ${raw.duration.toFixed(2)} s`);
      // Why the page copies a one-channel recording into two (its stereoCopy): what this browser does with the
      // one-channel buffer by thirteen roads, each ending at the output. Information, in decibels relative to what
      // went in. "The page's three" are its high-pass filter, its low-pass filter and its master gain, as the
      // page builds them with both cuts off; "set the page's way" is by setTargetAtTime, as the page sets gain.
      // The matrix takes the mode (the balance button, or mid / side) when it is built, so the mode is named in
      // each row and set before the road is run. "normal" is the page's default.
      const level = d => +Math.max(-120, relNum(d, 330)).toFixed(1);   // a number, for the driver to print
      const ears = b => ({ left_db: level(Array.isArray(b) ? b[0] : b.getChannelData(0)), right_db: level(Array.isArray(b) ? b[1] : b.getChannelData(1)) });
      const monoSrc = (c, buffer) => {                 // the recording, or what `buffer` gives in its place
        const s = c.createBufferSource(); s.buffer = buffer ? buffer() : raw; s.start(0); return s;
      };
      const soloRoad = async wire => { const c = new OfflineAudioContext(2, SR, SR); wire(monoSrc(c), c); return ears(await c.startRendering()); };
      const viaPage = async (wire, buffer) => ears(await render(c => wire(monoSrc(c, buffer), c)));   // through the page's chain, built by the page's code
      const gain2 = c => { const g = c.createGain(); g.channelCount = 2; g.channelCountMode = "explicit"; return g; };
      const pageFilter = (c, type) => {                // one of the page's filters, with the setting it has when its cut is off
        const f = c.createBiquadFilter(); f.type = type; f.Q.value = 0.7071; f.frequency.value = type === "highpass" ? 10 : c.sampleRate / 2; return f;
      };
      R.info.mono_to_stereo = {};
      for (const [name, mode, road] of [
        ["straight to the output", "normal", () => soloRoad((s, c) => s.connect(c.destination))],
        ["through a gain node, to the output", "normal", () => soloRoad((s, c) => { const g = c.createGain(); s.connect(g); g.connect(c.destination); })],
        ["through a high-pass filter (cut-off 10 Hz), to the output", "normal", () => soloRoad((s, c) => { const f = pageFilter(c, "highpass"); s.connect(f); f.connect(c.destination); })],
        ["through a low-pass filter (cut-off at the Nyquist rate), to the output", "normal", () => soloRoad((s, c) => { const f = pageFilter(c, "lowpass"); s.connect(f); f.connect(c.destination); })],
        ["into the page's three, as they are", "normal", () => viaPage((s) => s.connect(hp))],
        ["a gain node set to two channels, then the page's three", "normal", () => viaPage((s, c) => { const g = gain2(c); s.connect(g); g.connect(hp); })],
        ["the same, its gain set the page's way  [the page's road before the copy]", "normal", () => viaPage((s, c) => { const g = gain2(c); g.gain.setTargetAtTime(1, c.currentTime, 0.02); s.connect(g); g.connect(hp); })],
        ["a two-input merger, on both its inputs, then the page's three", "normal", () => viaPage((s, c) => { const m = c.createChannelMerger(2); s.connect(m, 0, 0); s.connect(m, 0, 1); m.connect(hp); })],
        ["the page's matrix, as it is", "normal", () => viaPage((s) => s.connect(mat.in[0]))],
        ["a gain node set to two channels, then the page's matrix", "normal", () => viaPage((s, c) => { const g = gain2(c); s.connect(g); g.connect(mat.in[0]); })],
        ["copied into two channels first, then the page's matrix  [the page now]", "normal", () => viaPage((s) => s.connect(mat.in[0]), () => stereoCopy(raw))],
        ["the page's matrix, as it is, in side mode", "side", () => viaPage((s) => s.connect(mat.in[0]))],
        ["copied into two channels first, then the page's matrix, in side mode", "side", () => viaPage((s) => s.connect(mat.in[0]), () => stereoCopy(raw))],
      ]) { setVal("mode", mode, "change"); R.info.mono_to_stereo[name] = await road(); }
      ({ ctx, master, hp, lp, toneBus, mat } = keep);
      setVal("mode", "normal", "change");

      /* -------------------------------------------------------------------- done
         Whether anything reached for the network is not for the page to say
         (a file:// load leaves no entry in the resource timing list, so an
         empty list proves nothing): the driver counts the connections offered
         to the only route out of this Firefox, its "proxy". */
      check(R.errors.length === 0, "no script error along the way", R.errors.join(" | "));
      check(!/could not|not a label|NaN|undefined/.test(el("counts").textContent + el("msg").textContent), "no complaint on the status line",
        `${el("counts").textContent} | ${el("msg").textContent}`);
    } catch (e) {
      R.fatal = e && e.name ? `${e.name}: ${e.message}\n${e.stack}` : (e && e.stack) || String(e);
    }
    R.info.seconds = ((performance.now() - T0) / 1000).toFixed(1);
    download("RESULT.json", JSON.stringify(R));
  })();
}
