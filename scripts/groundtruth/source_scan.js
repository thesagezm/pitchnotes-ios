/* What in a page's source could reach the network. Read as text, nothing more:
   no browser is opened here.

   Used twice. test_correct_page.js reads the committed correct.html with it in
   every CI run. smoke_firefox.js reads the same page again, next to what a real
   Firefox did with it. A page with none of these in its source has no way to ask
   for anything; the scan is read by a person when it finds something, since a
   comment can contain a word as well as code can. */
"use strict";

const WAYS = [
  ["a URL", /\b(?:https?|wss?|ftp):\/\/[^\s"'`)<>]+/gi],
  ["a request, socket or beacon API", /\b(?:fetch|XMLHttpRequest|WebSocket|EventSource|importScripts|sendBeacon|WebTransport|RTCPeerConnection)\b/g],
  ["a worker or stored state", /\b(?:Worker|SharedWorker|ServiceWorker|indexedDB|caches)\b/g],
  ["an external script, style, image or frame", /<(?:script|link|img|iframe|audio|video|source|object|embed|frame)\b[^>]*?\b(?:src|href)\s*=/gi],
  ["a script or style address set from code", /\.\b(?:src|href|action)\s*=\s*["'`]/g],
  ["a module import", /\bimport\s*\(/g],
  ["a page another one is navigated to", /\blocation\s*=\s*["'`]|(?:document\.location|window\.location|location\.(?:href|assign|replace))\s*[(=]\s*["'`]/g],
];
// Every hit, with the line it is on, in the order they come.
function scanSource(text) {
  const found = [];
  for (const [what, re] of WAYS) {
    re.lastIndex = 0;
    for (let m; (m = re.exec(text));) {
      found.push({ what, text: m[0].slice(0, 80), line: text.slice(0, m.index).split("\n").length });
    }
  }
  return found.sort((a, b) => a.line - b.line || a.what.localeCompare(b.what));
}
module.exports = { scanSource };
