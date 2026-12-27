// Check a lesson page in headless Edge, no packages needed (Node 22+ has WebSocket): load it, collect JavaScript
// errors, step through every tour (.tour) and check each step's picture loaded, optionally screenshot tour steps.
//
//   node scripts/page_check.mjs lessons/01_what_is_fpga/index.html [--lang he] [--shots DIR]
//
// Prints one line per tour and OK / FAIL; exit 0 only when no script error and every tour picture loaded.
import { spawn } from "node:child_process";
import { mkdirSync, writeFileSync, existsSync } from "node:fs";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";

const args = process.argv.slice(2);
const page = resolve(args[0]);
const lang = args.includes("--lang") ? args[args.indexOf("--lang") + 1] : "en";
const shots = args.includes("--shots") ? resolve(args[args.indexOf("--shots") + 1]) : null;
const edges = ["C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe", "C:/Program Files/Microsoft/Edge/Application/msedge.exe"];
const edge = edges.find(existsSync);
const port = 9300 + Math.floor(Math.random() * 500);
const profile = resolve(process.env.TEMP || ".", `page_check_${port}`);
const proc = spawn(edge, ["--headless=new", "--disable-gpu", `--remote-debugging-port=${port}`, `--user-data-dir=${profile}`,
  "--window-size=1280,900", "about:blank"], { stdio: "ignore" });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

let ws, id = 0;
const pending = new Map(), errors = [];
function send(method, params = {}) {
  return new Promise((res) => { const n = ++id; pending.set(n, res); ws.send(JSON.stringify({ id: n, method, params })); });
}
async function evaluate(expr) {
  const r = await send("Runtime.evaluate", { expression: expr, awaitPromise: true, returnByValue: true });
  if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text);
  return r.result.value;
}

try {
  let targets;
  for (let i = 0; i < 50; i++) {
    try { targets = await (await fetch(`http://127.0.0.1:${port}/json`)).json(); if (targets.some((t) => t.type === "page")) break; } catch {}
    await sleep(200);
  }
  ws = new WebSocket(targets.find((t) => t.type === "page").webSocketDebuggerUrl);
  await new Promise((r) => (ws.onopen = r));
  ws.onmessage = (m) => {
    const d = JSON.parse(m.data);
    if (d.id && pending.has(d.id)) { pending.get(d.id)(d.result || d); pending.delete(d.id); }
    if (d.method === "Runtime.exceptionThrown") errors.push(d.params.exceptionDetails.exception?.description || d.params.exceptionDetails.text);
    if (d.method === "Log.entryAdded" && d.params.entry.level === "error") errors.push(d.params.entry.text + " " + (d.params.entry.url || ""));
  };
  await send("Runtime.enable"); await send("Log.enable"); await send("Page.enable");
  await send("Page.navigate", { url: pathToFileURL(page).href + `?lang=${lang}` });
  await sleep(2500);
  const tours = await evaluate(`Array.from(document.querySelectorAll('.tour')).map(f => f.getAttribute('data-tour'))`);
  let bad = 0;
  if (shots) mkdirSync(shots, { recursive: true });
  for (let t = 0; t < tours.length; t++) {
    const n = await evaluate(`document.querySelectorAll('.tour')[${t}].querySelectorAll('.tour-dots i').length`);
    const problems = [];
    for (let k = 0; k < n; k++) {
      if (k > 0) await evaluate(`document.querySelectorAll('.tour')[${t}].querySelector('[data-a=next]').click()`);
      await sleep(700);
      const st = await evaluate(`(async () => { const f = document.querySelectorAll('.tour')[${t}], img = f.querySelector('img');
        if (!img.complete) await new Promise(r => { img.onload = img.onerror = r; });
        const h = f.querySelector('.tour-hot').getBoundingClientRect(), s = f.querySelector('.tour-stage').getBoundingClientRect();
        return { ok: img.naturalWidth > 0, src: img.getAttribute('src'), inside: h.left >= s.left - 2 && h.right <= s.right + 2 && h.top >= s.top - 2 && h.bottom <= s.bottom + 2,
                 text: f.querySelector('.tour-txt').textContent.slice(0, 60) }; })()`);
      if (!st.ok) problems.push(`step ${k + 1}: picture ${st.src} did not load`);
      if (!st.inside) problems.push(`step ${k + 1}: the highlight is outside the picture`);
      if (shots) {
        await evaluate(`document.querySelectorAll('.tour')[${t}].scrollIntoView({block: 'start'})`);
        await sleep(600);
        const shot = await send("Page.captureScreenshot", { format: "png" });
        writeFileSync(`${shots}/${tours[t]}_${k + 1}.png`, Buffer.from(shot.data, "base64"));
      }
    }
    bad += problems.length;
    console.log(`${problems.length ? "FAIL" : "OK  "} tour ${tours[t]}: ${n} steps${problems.length ? ": " + problems.join("; ") : ""}`);
  }
  const imgs = await evaluate(`Array.from(document.images).filter(i => !i.closest('.tour') && i.naturalWidth === 0).map(i => i.getAttribute('src'))`);
  for (const i of imgs) { console.log(`FAIL picture did not load: ${i}`); bad++; }
  for (const e of errors) { console.log(`FAIL script error: ${e}`); bad++; }
  console.log(bad ? `FAIL: ${bad} problem(s)` : `ALL OK (${tours.length} tours, lang ${lang})`);
  process.exitCode = bad ? 1 : 0;
} catch (e) {
  console.log("FAIL: " + e.message); process.exitCode = 1;
} finally {
  try { ws?.close(); } catch {}
  proc.kill();
}
