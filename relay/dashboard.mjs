// Copyright (c) 2027 Bida Sim fork authors.
//
// dashboard.mjs: looks after the relay from a page on this computer (QuanLyMayChu.bat). Only this computer
// reaches it. The REPORT_KEY is typed into the page once each time; it stays in the memory of this program
// and goes nowhere but to the relay. What it can do is what moderate.mjs can.
//   node relay/dashboard.mjs [--quiet]        BIDA_AT=http://127.0.0.1:8787 for another relay, BIDA_PORT for another port
import { spawn } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { createServer } from "node:http";

const relay = process.env.BIDA_AT ?? "https://bida-relay.bidasim9.workers.dev";
const port = Number(process.env.BIDA_PORT ?? 8798), host = `127.0.0.1:${port}`, here = `http://${host}`;
const file = (path) => new URL(path, import.meta.url);
const source = (path) => readFileSync(file(path), "utf8");

// what the game knows, from the game itself
const halls = Object.fromEntries([.../const HALLS := \{([^}]*)\}/.exec(source("../game/scripts/cloth_picker.gd"))[1].matchAll(/"([a-z]+)": "([^"]+)"/g)].map((m) => [m[1], m[2]]));
const version = Number(/const VERSION := (\d+)/.exec(source("../game/scripts/online.gd"))[1]);

const FILES = {
  "/": ["dashboard/index.html", "text/html; charset=utf-8"],
  "/page.css": ["dashboard/page.css", "text/css; charset=utf-8"],
  "/page.js": ["dashboard/page.js", "text/javascript; charset=utf-8"],
  "/logo.png": ["../game/assets/logo.png", "image/png"],
  "/head.ttf": ["../game/assets/fonts/BarlowCondensed-SemiBold.ttf", "font/ttf"],
  "/body.ttf": ["../game/assets/fonts/Barlow-Medium.ttf", "font/ttf"],
  ...Object.fromEntries(Object.keys(halls).map((h) => [`/hall/${h}.webp`, [`../game/assets/halls/${h}.webp`, "image/webp"]])),
};
const SAFE = {
  "Content-Security-Policy": "default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; font-src 'self'; connect-src 'self'; form-action 'none'; base-uri 'none'; frame-ancestors 'none'",
  "X-Content-Type-Options": "nosniff", "Referrer-Policy": "no-referrer", "Cache-Control": "no-store", "Cross-Origin-Resource-Policy": "same-origin",
};

let key = "";

async function ask(path, body, with_ = key) {
  let got;
  try {
    got = await fetch(relay + path, { method: body ? "POST" : "GET", headers: { "X-Bida-Key": with_ }, body: body && JSON.stringify(body), redirect: "error", signal: AbortSignal.timeout(12_000) });
  } catch {
    return { why: "net" };
  }
  const says = await got.text();
  if (says.startsWith("Bida")) return { why: "key" };         // (the relay does not say more to who has the wrong one)
  if (got.status === 429) return { why: "later" };
  if (got.status === 404) return { why: "nobody" };
  if (!got.ok) return { why: "odd" };
  try {
    return { ok: JSON.parse(says) };
  } catch {
    return { why: "odd" };
  }
}

const DO = {
  async start() {
    const there = await ask("/switches", undefined, "");
    return { relay: new URL(relay).host, halls, version, known: key !== "", why: there.why === "key" ? "old" : there.why };
  },
  async key({ key: typed }) {
    if (typeof typed !== "string" || !/^[\x21-\x7e]{8,200}$/.test(typed.trim())) return { why: "key" };
    const got = await ask("/now", undefined, typed.trim());
    if (got.ok) key = typed.trim();
    return got;
  },
  look: () => ask("/now"),
  set: ({ what, to }) => (what === "oldest" && to > version ? { why: "newer" } : ask("/set", { what, to })),
  ban: ({ name, days }) => ask("/ban", { name, days }),
  player: (what) => ask("/player", what),
  done: ({ name }) => ask("/done", { name }),
  async leave() {
    key = "";
    return {};
  },
};

const server = createServer(async (req, res) => {
  const end = (status, type, what) => res.writeHead(status, { ...SAFE, "Content-Type": type }).end(what);
  const no = (status) => end(status, "text/plain", "no\n");
  if (req.headers.host !== host) return no(403);               // (another name that points here: a page from elsewhere)
  if (req.method === "GET") {
    const f = Object.hasOwn(FILES, req.url) ? FILES[req.url] : null;
    return f ? end(200, f[1], readFileSync(file(f[0]))) : no(404);
  }
  // only this page itself may have anything done
  if (req.method !== "POST" || req.headers.origin !== here || req.headers["content-type"] !== "application/json") return no(403);
  let said = "";
  for await (const part of req) if ((said += part).length > 4000) return req.destroy();
  const how = req.url.slice(1);
  if (!Object.hasOwn(DO, how)) return no(404);
  try {
    const what = JSON.parse(said);
    end(200, "application/json", JSON.stringify(await DO[how](what && typeof what === "object" ? what : {})));
  } catch {
    if (!res.headersSent) no(400);
  }
});

function show() {
  if (process.argv.includes("--quiet")) return;
  const edge = [process.env["ProgramFiles(x86)"], process.env.ProgramFiles].map((p) => `${p}\\Microsoft\\Edge\\Application\\msedge.exe`).find((p) => existsSync(p));
  const [what, args] = edge ? [edge, [`--app=${here}/`, "--window-size=1360,900"]] : process.platform === "win32" ? ["explorer.exe", [`${here}/`]] : [process.platform === "darwin" ? "open" : "xdg-open", [`${here}/`]];
  spawn(what, args, { detached: true, stdio: "ignore" }).on("error", () => console.log(`Mo trang nay: ${here}/`)).unref();
}

server.on("error", (e) => {
  if (e.code !== "EADDRINUSE") throw e;
  console.log("Bang quan ly dang mo san roi.");
  show();
});
server.listen(port, "127.0.0.1", () => {
  console.log(`Bang quan ly may chu: ${here}/\nXong viec thi dong cua so nay.`);
  show();
});
