// Real programs play the demo's game together through the relay (tools/relay/relay.mjs), several matches at the same time:
// browser with browser on a bad network, and browser with the Windows program when there is one. Both sides of a match must end with
// the same checksum. First build with tools/web/build_web.ps1 (and tools/windows/run_windows.ps1).
//   node tools/web/net_test.mjs <folder of index.html> <output folder> [--windows <folder of data.win>] [--room NAME] [--frames 1800]
// --room NAME: also one browser in that room, for a program you start yourself, on another computer for example.
import { spawn } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const [site, out, ...rest] = process.argv.slice(2), here = path.dirname(fileURLToPath(import.meta.url));
const option = (name, fallback) => { const i = rest.indexOf("--" + name); return i < 0 ? fallback : rest[i + 1]; };
const frames = option("frames", "1800"), windows = option("windows"), room = option("room"), port = "7790";
fs.mkdirSync(out, { recursive: true });
const relay = spawn(process.execPath, [path.join(here, "../relay/relay.mjs"), port], { stdio: "ignore" });
const lines = (text) => text.split(/\r?\n/).filter((l) => /NET frame|player \d|RESULT=/.test(l)).map((l) => l.replace(/^.*?(NET frame|player \d|RESULT=)/, "$1").replace(/(\d)\.00\b/g, "$1"));      // a browser writes big whole numbers with .00
const collect = (child, name) => new Promise((done) => {
  let text = "";
  child.stdout.on("data", (d) => (text += d));
  const stop = setTimeout(() => child.kill(), 150000);
  child.on("close", () => { clearTimeout(stop); done({ name, lines: lines(text) }); });
});
const browser = (name, query) => collect(spawn(process.execPath, [path.join(here, "run.mjs"), site, path.join(out, name), "--query", "net=relay&port=" + port + "&frames=" + frames + "&" + query, "--until", "RESULT=", "--timeout", "130"]), name);
const program = (name, settings) => {
  const root = "C:/ProgramData/GameMakerStudio2/Cache/runtimes", version = (n) => n.replace("runtime-", "").split(".").map((v) => v.padStart(6, "0")).join(".");
  const runtime = fs.readdirSync(root).filter((n) => n.startsWith("runtime-")).sort((a, b) => (version(a) < version(b) ? 1 : -1))[0];
  return collect(spawn(path.join(root, runtime, "windows/x64/Runner.exe"), ["-game", path.join(windows, "data.win"), "net=relay", "port=" + port, "frames=" + frames, ...settings], { cwd: windows }), name);
};
const matches = [["browser and browser", browser("web1", "room=web&lag=40&jitter=30&loss=0.1"), browser("web2", "room=web&lag=40&jitter=30&loss=0.1")]];
if (windows) matches.push(["browser and Windows", browser("web3", "room=win&lag=40&jitter=30&loss=0.1"), program("windows", ["tag=relay", "room=win", "lag=40", "jitter=30", "loss=0.1"])]);
if (room) matches.push(["browser and somebody", browser("web4", "lag=20&jitter=10&loss=0.05&room=" + room)]);
let bad = 0;
for (const [title, ...sides] of matches) {
  const results = await Promise.all(sides);
  console.log("--- " + title);
  for (const r of results) console.log(r.name + ": " + r.lines.join(" | "));
  if (!results.every((r) => r.lines.some((l) => l.startsWith("RESULT=PASS")) && r.lines[0] === results[0].lines[0])) bad++;
}
relay.kill();
console.log(bad ? "NET TEST FAIL" : "NET TEST PASS");
process.exit(bad ? 1 : 0);
