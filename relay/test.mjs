// Copyright (c) 2026 Bida Sim fork authors.
//
// test.mjs: accounts, tried from outside against local.mjs.   node relay/test.mjs
import { spawn } from "node:child_process";
import { readFileSync } from "node:fs";
import { A_DAY, CUPS, GIFT, PRICES, PROVIDERS, count, shown } from "./account.mjs";

let bad = 0;
const ok = (what, good) => {
  console.log(good ? "ok   " : "FAIL ", what);
  bad += good ? 0 : 1;
};
const here = (path) => new URL(path, import.meta.url);

// the game and the server must agree on the numbers
const wallet = readFileSync(here("../game/scripts/wallet.gd"), "utf8"), earnings = readFileSync(here("../game/scripts/earnings.gd"), "utf8");
const num = (name) => Number(new RegExp(`const ${name} := (\\d+)`).exec(wallet)?.[1]);
const prices = {};
for (const kind of ["cue", "cloth"]) {
  const line = new RegExp(`"${kind}": \\{(.*?)\\}`).exec(wallet)[1];
  for (const [, id, cost] of line.matchAll(/"(\w+)": (\d+)/g)) prices[`${kind}_${id}`] = Number(cost);
}
ok("same prices as the game", JSON.stringify(Object.entries(prices).sort()) === JSON.stringify(Object.entries(PRICES).sort()));
ok("same limits", num("GIFT") === GIFT && num("A_DAY") === A_DAY.play && num("NET_WIN") * num("NET_WINS") === A_DAY.net && num("GOALS_A_DAY") === A_DAY.goal);
ok("same cups", /const CUP := (\[.*?\])/.exec(earnings)[1].replaceAll(" ", "") === JSON.stringify(CUPS));

// Google and Firebase, played by a few lines: what is sent to them, and what comes of it
{
  const env = { GOOGLE_ID: "id", GOOGLE_SECRET: "s", FIREBASE_KEY: "k" }, real = globalThis.fetch, sent = [], quiet = console.log;
  let firebase = [200, { localId: "abc", refreshToken: "r", displayName: "Tí", photoUrl: "https://lh3.googleusercontent.com/a/x-1=s96-c" }];
  globalThis.fetch = async (where, { body }) => {
    sent.push([where, body]);
    const [status, what] = where.includes("oauth2") ? [200, { id_token: "a.b.c" }] : firebase;
    return new Response(JSON.stringify(what), { status });
  };
  console.log = () => {};
  const who = () => PROVIDERS.google.who(env, "https://x/login/back", "code");
  const good = await who(), form = new URLSearchParams(JSON.parse(sent[1][1]).postBody);
  firebase = [400, { error: { message: "USER_DISABLED" } }];
  const banned = await who();
  firebase = [200, {}];
  const odd = await who();
  globalThis.fetch = real;
  console.log = quiet;
  ok("Google's token goes to Firebase", good.who === "firebase:abc" && good.keep === "r" && sent[0][1].get("code") === "code" && form.get("id_token") === "a.b.c" && form.get("providerId") === "google.com");
  ok("their name and picture come along", good.name === "Tí" && good.photo === "https://lh3.googleusercontent.com/a/x-1=s192-c");
  ok("no odd names or pictures from elsewhere", shown("a\n\u202eb".padEnd(99, "x")).name === "ab" + "x".repeat(38) && shown(undefined, 5).name === "" && ["https://evil.example/a", "http://lh3.googleusercontent.com/a", "https://lh3.googleusercontent.com.evil.example/a", "https://lh3.googleusercontent.com@evil.example/a"].every((u) => shown("", u).photo === ""));
  ok("nobody unless Firebase says so", banned === null && odd === null);
}

const now = Date.parse("2027-03-01T12:00:00Z"), id = (n) => String(n).padStart(32, "0");
const purse = () => ({ coins: 100, bought: {}, cups: [], days: {}, batches: [], told: true });
let p = purse();
count(p, { batch: id(1), days: { "2027-03-01": { play: 9999, net: 9999, goal: 9999, other: 9999 } } }, now);
ok("no more than a day gives", p.coins === 100 + 200 + 200 + 600);
count(p, { batch: id(2), days: { "2027-03-01": { play: 50 } } }, now);
ok("not on another device either", p.coins === 1100);
ok("a batch counts once", !count(p, { batch: id(1), days: { "2027-02-28": { play: 50 } } }, now) && p.coins === 1100);
count(p, { batch: id(3), days: { "2027-04-01": { play: 50 }, "2026-12-20": { play: 50 }, "__proto__": { play: 50 }, "2027-02-27": { play: -50, net: 1.5, goal: "9" } } }, now);
ok("no days to come, none long gone, no odd numbers", p.coins === 1100);
count(p, { batch: id(4), cups: [0, 0, 9, -1, "1"], buys: ["cue_lotus", "cue_lotus", "cue_dragon", "constructor", "cue_azure"] }, now);
ok("cups once, buys at the price here", p.coins === 1100 + 150 - 1200 && Object.keys(p.bought).join() === "cue_lotus");

// ---- over the wire
const port = 8791, at = process.env.BIDA_AT ?? `http://127.0.0.1:${port}`;   // (another: one that has the stand-in for Google too)
const env = { ...process.env, BIDA_WHO: "tester" };
delete env.GOOGLE_ID;
const relay = spawn(process.execPath, [here("local.mjs").pathname.replace(/^\/(\w:)/, "$1"), String(port)], { env, stdio: ["ignore", "ignore", "inherit"] });
const call = (path, body, headers = {}) => fetch(at + path, { method: "POST", body: typeof body === "string" ? body : JSON.stringify(body ?? {}), headers, redirect: "manual" });
try {
  for (let i = 0; i < 50 && !(await fetch(at).catch(() => null)); i++) await new Promise((r) => setTimeout(r, 100));
  const signIn = async () => {
    const l = await (await call("/login/new", { lang: "en" })).json();
    const sent = await call(`/login/${l.id}/trial`, "", { Origin: at });
    const cookie = sent.headers.get("Set-Cookie").split(";")[0];
    const done = await fetch(sent.headers.get("Location"), { headers: { Cookie: cookie } });
    return { l, sent, cookie, done, got: await (await call(`/login/${l.id}/take`, {}, { "X-Bida-Key": l.key })).json() };
  };
  const l = await (await call("/login/new", { lang: "en" })).json();
  const door = await fetch(l.url);
  const html = await door.text();
  ok("the page shows the game's code and may not be framed", html.includes(l.code) && html.includes("Sign in") && door.headers.get("X-Frame-Options") === "DENY");
  ok("nobody goes on from another site", (await call(`/login/${l.id}/trial`, "", { Origin: "https://evil.example" })).status === 403 && (await call(`/login/${l.id}/trial`, "")).status === 403 && (await fetch(`${at}/login/${l.id}/trial`)).status === 404);
  ok("not yet", (await (await call(`/login/${l.id}/take`, {}, { "X-Bida-Key": l.key })).json()).t === "wait");
  const sent = await call(`/login/${l.id}/trial`, "", { Origin: at });
  ok("the cookie is well kept", /^__Host-bida=.*Secure; HttpOnly; SameSite=Lax$/.test(sent.headers.get("Set-Cookie")));
  ok("another browser cannot finish it", (await fetch(sent.headers.get("Location"))).status === 400 && (await fetch(sent.headers.get("Location"), { headers: { Cookie: `__Host-bida=${"0".repeat(64)}` } })).status === 400);
  const cookie = { Cookie: sent.headers.get("Set-Cookie").split(";")[0] };
  ok("this one can, once", (await fetch(sent.headers.get("Location"), { headers: cookie })).status === 200 && (await fetch(sent.headers.get("Location"), { headers: cookie })).status === 400);
  ok("the token only for the game's key", (await call(`/login/${l.id}/take`, {}, { "X-Bida-Key": "x" })).status === 404);
  const one = await (await call(`/login/${l.id}/take`, {}, { "X-Bida-Key": l.key })).json();
  ok("the token, once, and a name to show", one.t === "in" && typeof one.name === "string" && typeof one.photo === "string" && (await call(`/login/${l.id}/take`, {}, { "X-Bida-Key": l.key })).status === 404);
  const two = (await signIn()).got;
  ok("two devices, one account", one.token.split(".")[0] === two.token.split(".")[0] && one.token !== two.token);

  const as = (who, how, what) => call(`/me/${how}`, what, { Authorization: `Bearer ${who.token}` });
  const today = new Date().toISOString().slice(0, 10);
  let a = await (await as(one, "sync", { batch: id(1), days: { [today]: { play: 150 } }, rev: 0, save: { n: 1 } })).json();
  ok("the first tells", a.coins === 250 && a.rev === 1 && a.save === undefined);
  let b = await (await as(two, "sync", { batch: id(2), days: { [today]: { play: 150 } }, rev: 0, save: { n: 2 } })).json();
  ok("the second hears of it", b.coins === 300 && b.rev === 1 && b.save.n === 1);
  b = await (await as(two, "sync", { batch: id(2), days: { [today]: { play: 150 } }, rev: 1, save: { n: 3 } })).json();
  ok("and then tells, nothing twice", b.coins === 300 && b.rev === 2);
  ok("nobody without a token", (await call("/me/sync")).status === 401 && (await call("/me/sync", {}, { Authorization: `Bearer ${one.token.split(".")[0]}.${"0".repeat(64)}` })).status === 401 && (await fetch(`${at}/me/sync`)).status === 405);
  ok("nothing odd or huge", (await as(one, "sync", "[]")).status === 400 && (await as(one, "sync", "{")).status === 400 && (await as(one, "sync", { save: { x: "x".repeat(70_000) }, rev: 2 })).status === 413 && (await as(one, "sync", "x".repeat(200_000))).status === 400);
  ok("signed out is out", (await as(one, "out")).status === 200 && (await as(one, "sync")).status === 401 && (await as(two, "sync")).status === 200);

  // the way the game goes: straight on, and back to the device it began on
  const direct = async (how) => {
    const d = await (await call("/login/new", how)).json();
    const on = await fetch(d.url, { redirect: "manual" });
    const end = await fetch(on.headers.get("Location"), { headers: { Cookie: on.headers.get("Set-Cookie").split(";")[0] }, redirect: "manual" });
    return { d, to: end.headers.get("Location"), take: async (proof) => (await call(`/login/${d.id}/take`, {}, { "X-Bida-Key": d.key, "X-Bida-Proof": proof })).json() };
  };
  const pc = await direct({ port: 50123 });
  ok("no page between, back to the game's own port", /^http:\/\/127\.0\.0\.1:50123\/\?k=[0-9a-f]{64}$/.test(pc.to));
  ok("no token without the proof", (await pc.take("")).t === "wait" && (await pc.take("0".repeat(64))).t === "wait");
  ok("with it", (await pc.take(pc.to.split("k=")[1])).t === "in");
  ok("or to the app", (await direct({ app: true })).to.startsWith("bidasim://in?k="));
  const odd = await (await call("/login/new", { port: "80@evil.example" })).json();
  ok("nowhere else", (await fetch(odd.url, { redirect: "manual" })).status === 200);

  // ---- the halls
  const wire = at.replace(/^http/, "ws");
  const open = (path) => new Promise((done, no) => {
    const ws = new WebSocket(wire + path), heard = [];
    Object.assign(ws, { heard, tell: (m) => ws.send(JSON.stringify(m)), until: async (is) => {
      for (let i = 0; i < 100; i++) {
        const m = heard.find(is);
        if (m) return m;
        await new Promise((r) => setTimeout(r, 20));
      }
      return null;
    } });
    ws.onmessage = (e) => heard.push(JSON.parse(e.data));
    ws.onopen = () => done(ws);
    ws.onerror = no;
  });
  const sit = (more = {}) => ({ t: "open", v: 77, id: "h", name: "Chủ", game: "nine", race: 5, secs: 30, hall: "plain", table: 12, ...more });
  const on = (n, hall = "plain") => (m) => m.t === "hall" && !m.first && m.tables.some((t) => t.n === n && t.hall === hall);
  const seen = async (ws, is) => (await ws.until((m) => on(...is)(m)))?.tables[0];
  const eye = await open("/hall/77");
  const first = await eye.until((m) => m.first);
  ok("an empty hall", first.tables.length === 0 && first.more === false && first.size.plain === 50 && first.size.club === 24);
  const h1 = await open("/new"), h2 = await open("/new"), h3 = await open("/new"), other = await open("/new");
  h1.tell(sit());
  const got1 = await h1.until((m) => m.t === "table");
  h2.tell(sit({ name: "Hai" }));
  const got2 = await h2.until((m) => m.t === "table");
  h3.tell(sit({ game: "ten", table: 999 }));
  const got3 = await h3.until((m) => m.t === "table");
  other.tell(sit({ v: 78 }));
  ok("the table asked for, else a free one", got1.n === 12 && got2.n === 1 && got2.hall === "plain");
  ok("only 9-ball in the plain hall", got3.hall === "club" && got3.n === 1);
  ok("other versions are elsewhere", (await other.until((m) => m.t === "table")).n === 12 && !eye.heard.some((m) => m.tables.some((t) => t.v === 78)));
  const card = await seen(eye, [12]);
  ok("who waits there, and the way in", card.name === "Chủ" && /^\d{5}$/.test(card.code) && card.race === 5);
  const guest = await open(`/join/${card.code}`);
  eye.heard.length = 0;
  guest.tell({ t: "hello", id: "g", name: "Khách", game: { x: 1 } });
  const both = (await eye.until((m) => m.tables?.some((t) => t.name2 === "Khách")))?.tables[0];
  ok("two sit there, nobody else gets in", both?.n === 12 && both.code === undefined && (await (await open(`/join/${card.code}`)).until((m) => m.t === "no"))?.why === "full");
  eye.heard.length = 0;
  h1.tell({ t: "score", s: [2, 1] });
  ok("the score", (await seen(eye, [12]))?.s.join() === "2,1" && (await guest.until((m) => m.t === "score")) !== null);
  guest.tell({ t: "score", s: [9, 9] });
  const late = await open("/hall/77");
  const all = (await late.until((m) => m.first)).tables;
  ok("only as the host tells it; who comes later sees it all", all.length === 3 && all.find((t) => t.n === 12).s.join() === "2,1");
  ok("old games still have their list", (await (await fetch(`${at}/list/77`)).json()).length === 2);
  eye.heard.length = 0;
  guest.close();
  await new Promise((r) => setTimeout(r, 100));
  ok("one cut off: the table stays", eye.heard.length === 0);
  h1.close();
  const gone = await seen(eye, [12]);
  ok("both gone: it is free", gone && gone.name === undefined);
  eye.heard.length = 0;
  for (let i = 0; i < 60; i++) h2.tell(sit({ name: `x${i}` }));
  await new Promise((r) => setTimeout(r, 300));
  ok("nobody floods the hall", eye.heard.length > 0 && eye.heard.length <= 21);
  const many = await Promise.all([...Array(45)].map(() => open("/new")));
  for (const m of many) m.tell(sit({ table: 0 }));
  await Promise.all(many.map((m) => m.until((x) => x.t === "table")));
  const full = await open("/hall/77"), a1 = await full.until((m) => m.first), a2 = await full.until((m) => m.t === "hall" && !m.first);
  ok("more tables before it is full, told in pieces if need be", a1.size.plain === 100 && new Set([...a1.tables, ...(a2?.tables ?? [])].filter((t) => t.hall === "plain").map((t) => t.n)).size === 46);
  for (const ws of [eye, late, full, h2, h3, other, ...many]) ws.close();

  let last = 0;
  for (let i = 0; i < 40; i++) last = (await as(two, "sync")).status;
  ok("not too often", last === 429);
  ok("deleted is gone", (await as(two, "delete")).status === 200 && (await as(two, "sync")).status === 401);
  const three = (await signIn()).got;
  a = await (await as(three, "sync", { rev: 0 })).json();
  ok("and starts anew", a.coins === 100 && a.rev === 0 && a.bought.length === 0);
} finally {
  relay.kill();
}
console.log("bad", bad);
process.exit(bad ? 1 : 0);
