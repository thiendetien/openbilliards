// Copyright (c) 2026 Bida Sim fork authors.
//
// test.mjs: accounts, tried from outside against local.mjs.   node relay/test.mjs
import { spawn } from "node:child_process";
import { readFileSync } from "node:fs";
import { Ladder, after, begun, comes, ends, goes, hear, inSeason, judge, next, ranked, season } from "./rank.mjs";
import { rankOpen } from "./switches.mjs";
import { APPLE, BUNDLE, PRODUCTS, comes_to, pass } from "./store.mjs";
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
ok("same limits", num("GIFT") === GIFT && num("A_DAY") === A_DAY);
ok("same cups", /const CUP := (\[.*?\])/.exec(earnings)[1].replaceAll(" ", "") === JSON.stringify(CUPS));

// Apple, played by a few lines
{
  const pair = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]), b64 = (b) => Buffer.from(b).toString("base64url"), jws = (o) => `${b64("{}")}.${b64(JSON.stringify(o))}.x`;
  const pem = `-----BEGIN PRIVATE KEY-----\n${Buffer.from(await crypto.subtle.exportKey("pkcs8", pair.privateKey)).toString("base64").replace(/(.{64})/g, "$1\n")}\n-----END PRIVATE KEY-----\n`;
  const env = { APPLE_KEY: pem, APPLE_KEY_ID: "KID", APPLE_ISSUER: "iss" }, [head, mid, sig] = (await pass(env)).split("."), read = (t) => JSON.parse(Buffer.from(t, "base64url"));
  ok("our pass for Apple is signed and short", await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, pair.publicKey, Buffer.from(sig, "base64url"), Buffer.from(`${head}.${mid}`)) && read(head).alg === "ES256" && read(head).kid === "KID" && read(mid).bid === BUNDLE && read(mid).exp - read(mid).iat === 300);
  const real = globalThis.fetch, t = { bundleId: BUNDLE, productId: `${BUNDLE}.all`, originalTransactionId: "77" }, asked = [];
  const look = async (...answers) => {
    globalThis.fetch = async (where) => (asked.push(where), answers.length > 1 ? answers.shift() : answers[0])();
    return APPLE.look(env, "78").catch(() => "no answer").finally(() => (globalThis.fetch = real));
  };
  const says = (o) => () => new Response(JSON.stringify({ signedTransactionInfo: jws({ ...t, ...o }) })), none = () => new Response("{}", { status: 404 });
  const first = await look(says({}));
  ok("a purchase", first.id === "77" && first.what === "all" && first.good === true && asked.length === 1 && asked[0].endsWith("/inApps/v1/transactions/78"));
  ok("one made while trying", (await look(none, says({}))).good === true && asked.at(-1).includes("sandbox"));
  ok("nothing of another app's, nothing unknown, nothing paid back", (await look(says({ bundleId: "x" }))) === null && (await look(says({ productId: "toString" }))) === null && (await look(none)) === null && (await look(says({ revocationDate: 5 }))).good === false);
  ok("no answer is not a no", (await look(() => new Response("", { status: 401 }))) === "no answer" && (await look(() => new Response("", { status: 500 }))) === "no answer");
  ok("what purchases come to", comes_to({}) === "" && comes_to({ 1: "table" }) === "table" && comes_to({ 1: "all" }) === "all" && comes_to({ 1: "upgrade" }) === "" && comes_to({ 1: "upgrade", 2: "table" }) === "all" && comes_to({ 1: "upgrade" }, "table") === "all" && comes_to({ 1: "table" }, "all") === "all");
  const ids = [...readFileSync(here("../game/scripts/store.gd"), "utf8").matchAll(/"(vn\.[\w.]+)"/g)].map((m) => m[1]).sort();
  ok("the game asks for the same things", ids.join() === Object.keys(PRODUCTS).sort().join());
}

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
ok("no more than a day gives", p.coins === 100 + 300);
count(p, { batch: id(2), days: { "2027-03-01": { play: 50 } } }, now);
ok("not on another device either", p.coins === 400);
ok("a batch counts once", !count(p, { batch: id(1), days: { "2027-02-28": { play: 50 } } }, now) && p.coins === 400);
count(p, { batch: id(3), days: { "2027-04-01": { play: 50 }, "2026-12-20": { play: 50 }, "__proto__": { play: 50 }, "2027-02-27": { play: -50, net: 1.5, goal: "9" } } }, now);
ok("no days to come, none long gone, no odd numbers", p.coins === 400);
count(p, { batch: id(4), cups: [0, 0, 9, -1, "1"], buys: ["cue_azure", "cue_azure", "cue_dragon", "constructor", "cue_emerald"] }, now);
ok("cups once, buys at the price here", p.coins === 400 + 150 - 300 && Object.keys(p.bought).join() === "cue_azure");
p = purse();
p.days["2027-03-01"] = { play: 200, net: 120, goal: 60 };      // from when there were three kinds
ok("an old day that gave more gives no more, and takes nothing", count(p, { batch: id(5), days: { "2027-03-01": { play: 50 } } }, now) && p.coins === 100);

// ---- ranked: the points and who has won
{
  const r = (points, games = 9) => ({ points, games });
  ok("the stronger the other, the more", after(r(1500), 1900, true) > after(r(1500), 1500, true) && after(r(1500), 1500, true) === 1525 && after(r(1500), 1500, false) === 1475 && after(r(1000), 1000, false) === 980);
  const newYear = Date.UTC(2026, 11, 31, 17);     // midnight in Vietnam
  ok("a season is a quarter, by the clock of Vietnam", season(newYear - 1) === "2026-4" && season(newYear) === "2027-1" && ends(newYear - 1) === newYear && season(ends(newYear)) === "2027-2");
  const old = { points: 1900, games: 40, wins: 22, season: "2026-4", past: null, left: [1] }, anew = inSeason(old, newYear);
  ok("with a new one half way back, and placed anew", anew.points === 1350 && anew.games === 0 && anew.wins === 0 && anew.past.points === 1900 && anew.past.season === "2026-4" && anew.left.length === 1 && inSeason(anew, newYear) === anew);
  ok("who has not played loses nothing, and the first season takes nothing", inSeason(anew, ends(newYear)).points === 1350 && inSeason(anew, ends(newYear)).past.points === 1900 && inSeason({ points: 900, games: 3, season: "" }, newYear).points === 900);
  const row = (who, points, wins = 1) => ({ who, points, wins, games: 9 });
  ok("the best first, each once", ranked([row("a", 5), row("b", 9)], [row("a", 12), row("c", 9, 3)]).map((x) => x.who).join("") === "acb" && ranked(Array.from({ length: 400 }, (_, i) => row(`p${i}`, i)), []).length === 300);
  globalThis.WebSocketRequestResponsePair ??= class {};
  const shelf = new Map(), board = new Ladder({ storage: { get: async (x) => shelf.get(x), put: async (x, v) => void shelf.set(x, v) }, setWebSocketAutoResponse() {} }, {});
  const tell = async (how, what) => (await board.fetch(new Request(`https://do/${how}`, { method: "POST", body: JSON.stringify(what) }))).json();
  const s = { season: season(Date.now()), name: "dan01", points: 1200, games: 6, wins: 4 };
  await tell("stand", [{ who: "a", ...s }, { who: "b", ...s, name: "eve01", points: 1300 }, { who: "c", ...s, season: "2020-1" }]);
  const seen = await tell("top", { who: "a" });
  ok("the list: no account numbers, one's own place, nothing of another season", seen.top.map((x) => x.name).join() === "eve01,dan01" && seen.me === 2 && !JSON.stringify(seen).includes("who") && (await tell("top", { who: "z" })).me === 0);
  await tell("forget", { who: "b" });
  ok("deleted: off the list", (await tell("top", { who: "a" })).top.length === 1);
  await tell("forget", { name: "dan01" });
  ok("or by their name", (await tell("top", { who: "a" })).top.length === 0);
  shelf.set("best", { season: "2020-1", all: [{ who: "a", ...s }] });
  ok("a new season begins with an empty list", (await tell("top", { who: "a" })).top.length === 0);
  ok("always something, never below nothing", after(r(9000), 0, true) === 9001 && after(r(5), 5, false) === 0);
  let p = 800, q = 800;
  for (let i = 0; i < 5; i++) [p, q] = [after(r(p, i), 900, true), after(r(q, i), 700, false)];
  ok(`the first five move far: ${p}, ${q}`, p >= 1200 && q <= 400);
  const at = 1e12, two = () => {
    const k = begun({ id: "x", who: ["a", "b"], names: ["a", "b"], points: [1, 2], games: [9, 9] }, at);
    k.sat = [true, true];
    return k;
  };
  const over = (k, s) => JSON.stringify(k.over) === JSON.stringify(s);
  let k = two();
  hear(k, 0, [3, 1], at), judge(k, at + 29_000);
  ok("one word is not enough", k.over === null && next(k) === at + 30_000);
  hear(k, 1, [3, 1], at);
  ok("two are", over(k, { why: "played", won: 0 }));
  k = two(), hear(k, 0, [3, 1], at), hear(k, 1, [1, 3], at), judge(k, at + 30_000);
  ok("they do not agree: nobody wins", over(k, { why: "argued", won: -1 }));
  k = two(), hear(k, 0, [3, 3], at), hear(k, 0, [9, 0], at), hear(k, 0, ["3", 0], at), hear(k, 0, null, at);
  ok("odd scores are not heard", k.said[0].join() === "0,0" && k.argue === 0);
  k = two(), k.away[1] = at, judge(k, at + 59_000);
  const still = k.over === null;
  judge(k, at + 60_000);
  ok("a minute to come back", still && over(k, { why: "left", won: 0 }));
  k = two(), k.away = [at, at + 20_000], judge(k, at + 60_000);
  ok("both gone: the first has lost", over(k, { why: "left", won: 1 }));
  k = two(), k.away = [at, at + 3000], judge(k, at + 60_000);
  ok("both at once: nobody", over(k, { why: "cut", won: -1 }));
  k = two(), goes(k, 0, at);
  const walked = over(k, { why: "left", won: 1 });
  k = two(), k.away[1] = at, goes(k, 0, at + 30_000), judge(k, at + 60_000);
  ok("who walks out has lost, unless the other went first", walked && over(k, { why: "left", won: 0 }));
  k = two(), hear(k, 0, [3, 1], at), k.away[1] = at - 1000, judge(k, at + 40_000);
  const waits = k.over === null && next(k) === at + 59_000;
  judge(k, at + 59_000);
  ok("pulling the plug on the last rack does not save anybody", waits && over(k, { why: "left", won: 0 }));
  k = two(), hear(k, 0, [3, 1], at), k.away[1] = at, comes(k, 1, at + 50_000), judge(k, at + 50_001), hear(k, 1, [3, 1], at + 55_000);
  ok("who comes back may still say how it ended", over(k, { why: "played", won: 0 }));
  k = two(), hear(k, 0, [3, 1], at), goes(k, 0, at + 1), k.away[0] = at + 1, judge(k, at + 20_000);
  const winner = k.over === null;
  hear(k, 1, [3, 1], at + 21_000);
  ok("the winner may go at once", winner && over(k, { why: "played", won: 0 }));
  k = two(), k.sat[1] = false, judge(k, at + 30_000);
  ok("one never came: the other has won", over(k, { why: "absent", won: 0 }));
  k = two(), k.sat = [false, false], judge(k, at + 30_000);
  ok("neither came: nobody", over(k, { why: "absent", won: -1 }));
}

// ---- guessing the key
{
  const { default: worker } = await import("./worker.mjs");
  let left = 3;
  const env = { REPORT_KEY: "right", KEYS: { limit: async () => ({ success: left-- > 0 }) }, LOBBY: { idFromName: (n) => n, get: () => ({ fetch: async () => new Response("[]") }) } };
  const knock = async (key) => (await worker.fetch(new Request("https://x/reports", { headers: key ? { "X-Bida-Key": key } : {} }), env)).status;
  const first = [await knock("a"), await knock("right"), await knock("b")];
  ok("who tries keys is stopped, even with the right one", first.join() === "200,200,200" && (await knock("c")) === 429 && (await knock("right")) === 429);
  left = 1;
  ok("and it is open again later; who has no key does not count", (await knock()) === 200 && left === 1 && (await knock("right")) === 200);
}

// ---- over the wire
const port = 8791, at = process.env.BIDA_AT ?? `http://127.0.0.1:${port}`;   // (another: one that has the stand-in for Google too)
const env = { ...process.env, BIDA_WHO: "tester", FREE_A_DAY: "2", RANK: "on", REPORT_KEY: "k".repeat(32) };
delete env.GOOGLE_ID;
const relay = spawn(process.execPath, [here("local.mjs").pathname.replace(/^\/(\w:)/, "$1"), String(port)], { env, stdio: ["ignore", "ignore", "inherit"] });
const call = (path, body, headers = {}) => fetch(at + path, { method: "POST", body: typeof body === "string" ? body : JSON.stringify(body ?? {}), headers, redirect: "manual" });
try {
  for (let i = 0; i < 50 && !(await fetch(at).catch(() => null)); i++) await new Promise((r) => setTimeout(r, 100));
  const signIn = async (code = "x") => {       // (another code: another player)
    const l = await (await call("/login/new", { lang: "en" })).json();
    const sent = await call(`/login/${l.id}/trial`, "", { Origin: at });
    const cookie = sent.headers.get("Set-Cookie").split(";")[0];
    const done = await fetch(sent.headers.get("Location").replace("code=x", `code=${code}`), { headers: { Cookie: cookie } });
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
  ok("the second hears of it", b.coins === 400 && b.rev === 1 && b.save.n === 1 && b.days[today] === 300);
  b = await (await as(two, "sync", { batch: id(2), days: { [today]: { play: 150 } }, rev: 1, save: { n: 3 } })).json();
  ok("and then tells, nothing twice", b.coins === 400 && b.rev === 2);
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
  ok("no page between, back to the game's own port", /^http:\/\/127\.0\.0\.1:50123\/\?k=[0-9a-f]{64}&ok=1$/.test(pc.to));
  ok("no token without the proof", (await pc.take("")).t === "wait" && (await pc.take("0".repeat(64))).t === "wait");
  ok("with it", (await pc.take(new URL(pc.to).searchParams.get("k"))).t === "in");
  ok("or to the app", /^bidasim:\/\/in\?k=[0-9a-f]{64}&ok=1$/.test((await direct({ app: true })).to));
  const odd = await (await call("/login/new", { port: "80@evil.example" })).json();
  ok("nowhere else", (await fetch(odd.url, { redirect: "manual" })).status === 200);

  // ---- the halls
  const wire = at.replace(/^http/, "ws");
  const open = (path, token) => new Promise((done, no) => {
    const ws = new WebSocket(wire + path, token ? { headers: { Authorization: `Bearer ${token}` } } : {}), heard = [];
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
  const sit = (more = {}) => ({ t: "open", v: 77, id: "h", name: "Chủ", game: "nine", race: 5, secs: 30, hall: "plain", table: 12, place: "street", ...more });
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
  ok("who waits there, and the way in", /^chu#\d{4}$/.test(card.name) && /^\d{5}$/.test(card.code) && card.race === 5);
  const guest = await open(`/join/${card.code}`);
  eye.heard.length = 0;
  guest.tell({ t: "hello", id: "g", name: "Khách", game: { x: 1 } });
  const both = (await eye.until((m) => m.tables?.some((t) => /^khach#\d{4}$/.test(t.name2))))?.tables[0];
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

  // ---- names
  const says = async (r) => [r.status, await r.json()];
  const ann = (await signIn("ann")).got, bob = (await signIn("bob")).got;
  await as(ann, "sync", { rev: 0 });
  const [s1, r1] = await says(await as(ann, "name", { name: "teo99" })), [s2, r2] = await says(await as(bob, "name", { name: "teo99" }));
  ok("a name is for who asks first", s1 === 200 && r1.name === "teo99" && s2 === 409 && r2.why === "taken");
  const [s3] = await says(await as(ann, "name", { name: "teo99" })), [s4, r4] = await says(await as(ann, "name", { name: "other" }));
  ok("asked again it is still theirs; no second one", s3 === 200 && s4 === 409 && r4.why === "has" && r4.name === "teo99");
  const odds = await Promise.all(["ab", "Teo", "té", "a b c", "x".repeat(17), "", 5, null, "a/b"].map((name) => as(bob, "name", { name })));
  ok("only a-z and 0-9, 3 to 16", odds.every((r) => r.status === 400) && (await as(bob, "name", { name: "admin" })).status === 409);
  const race = await Promise.all([as(bob, "name", { name: "nhanh1" }), as(two, "name", { name: "nhanh1" })]);
  ok("two at once: one gets it", race.map((r) => r.status).sort().join() === "200,409");
  ok("told with what the account holds", (await (await as(ann, "sync", { rev: 0 })).json()).name === "teo99");
  const room = await open("/new", ann.token), code = (await room.until((m) => m.t === "room")).code;
  const liar = await open(`/join/${code}`);
  room.tell({ t: "hello", id: "", name: "somebody" });
  ok("signed in: the name that is theirs, whatever the game says", (await liar.until((m) => m.t === "hello"))?.name === "teo99");
  for (const raw of ['{"t":"hello","name":"teo99"}', '{"t" : "hello", "name" : "Tèo99"}', '{"t":"hell\\u006f","n\\u0061me":"teo99"}'.replaceAll("\\\\", "\\"), '{"name":"x","t":"hello","name":"teo99#0000"}']) {
    room.heard.length = 0;
    liar.send(raw);
    const got = (await room.until((m) => m.t === "hello"))?.name;
    ok(`a guest cannot pass for them: ${got}`, /^teo99(0000)?#\d{4}$/.test(got));
  }
  room.heard.length = 0;
  liar.send('{"t":"hello","name":');
  liar.tell({ t: "aim", a: 1.5 });
  ok("nonsense goes nowhere, the rest as it was", (await room.until((m) => m.t === "aim"))?.a === 1.5 && room.heard.length === 1);
  for (const bad of ["0".repeat(64) + "." + "0".repeat(64), "x"]) {
    const g = await open("/new", bad), c = (await g.until((m) => m.t === "room")).code, e = await open(`/join/${c}`);
    g.tell({ t: "hello", id: "", name: "teo99" });
    ok("a made-up token is a guest", /^teo99#\d{4}$/.test((await e.until((m) => m.t === "hello"))?.name));
    g.close(), e.close();
  }
  room.close(), liar.close();
  ok("deleted: the name is free again", (await as(ann, "delete")).status === 200 && (await as((await signIn("cat")).got, "name", { name: "teo99" })).status === 200);

  // ---- ranked, over the wire (two matches a day are free here)
  const named = async (name) => {
    const who = (await signIn(name)).got;
    await as(who, "name", { name });
    return who;
  };
  const why = async (path, token) => (await (await open(path, token)).until((m) => m.t === "no" || m.t === "wait"))?.why;
  const stands = async (who) => (await as(who, "rank")).json();
  const [dan, eve, fay] = await Promise.all(["dan01", "eve01", "fay01"].map(named));
  ok("ranked is for who has signed in and has a name", (await why("/rank/77")) === "sign-in" && (await why("/rank/77", bob.token.replace(/.$/, (c) => (c === "0" ? "1" : "0")))) === "sign-in" && (await why("/rank/77", (await signIn("nameless")).got.token)) === "name");
  const begin = async () => {
    const q = [await open("/rank/77", dan.token), await open("/rank/77", eve.token)];
    const m = await Promise.all(q.map((w) => w.until((x) => x.t === "match")));
    for (const w of q) w.close();
    const sits = await Promise.all(m.map((x) => new Promise((done) => {
      const ws = new WebSocket(`${wire}/join/${x.code}`, { headers: { "X-Bida-Key": x.key } });
      ws.heard = [], ws.onmessage = (e) => ws.heard.push(JSON.parse(e.data)), ws.onopen = () => done(ws);
      ws.tell = (w) => ws.send(JSON.stringify(w));
      ws.until = async (is) => {
        for (let i = 0; i < 100 && !ws.heard.some(is); i++) await new Promise((r) => setTimeout(r, 20));
        return ws.heard.find(is);
      };
    })));
    return { m, sits };
  };
  const alone = await open("/rank/78", fay.token);
  const g1 = await begin(), [d, e] = g1.sits;
  const in1 = await d.until((m) => m.t === "room"), in2 = await e.until((m) => m.t === "room");
  ok("two who look find each other, in one room", g1.m[0].code === g1.m[1].code && g1.m[0].key !== g1.m[1].key && in1.seat + in2.seat === 1 && in1.rank.race === 3 && in1.rank.points.join() === "-1,-1");
  ok("not one with another version", !alone.heard.some((m) => m.t === "match"));
  ok("nobody else gets in", (await (await open(`/join/${g1.m[0].code}`)).until((m) => m.t === "no"))?.why === "full");
  const again = await open("/rank/77", dan.token);
  ok("who comes back is sent to their match", (await again.until((m) => m.t === "match"))?.key === g1.m[0].key);
  d.tell({ t: "hello", id: "", name: "liar" });
  ok("under their own name", (await e.until((m) => m.t === "hello"))?.name === "dan01");
  for (const raw of ['{"t":"rank","points":9}', '{"t" : "no","why":"full"}', '{"\\u0074":"peer","on":false}']) e.send(raw);
  e.tell({ t: "here" });
  ok("nobody speaks for the relay", (await d.until((m) => m.t === "here")) && !d.heard.some((m) => m.t === "rank" || m.t === "no" || m.on === false));
  const s = in1.seat === 0 ? [3, 1] : [1, 3];
  d.tell({ t: "score", s });
  await new Promise((r) => setTimeout(r, 150));
  ok("not on one word", !d.heard.some((m) => m.t === "rank") && (await stands(dan)).games === 0);
  e.tell({ t: "score", s });
  const w1 = await d.until((m) => m.t === "rank"), l1 = await e.until((m) => m.t === "rank");
  ok(`the points: ${w1?.points}, ${l1?.points}`, w1.won === true && l1.won === false && w1.points === 900 && l1.points === 700 && w1.left === 1 && l1.left === 1);
  e.tell({ t: "score", s: [3, 0] }), d.tell({ t: "score", s: [3, 0] }), d.tell({ t: "bye" });
  await new Promise((r) => setTimeout(r, 150));
  const now1 = await stands(dan);
  const top1 = await (await as(dan, "top")).json();
  ok("nobody is listed before they are placed", top1.top.length === 0 && top1.me === 0 && (await fetch(`${at}/me/top`, { method: "POST", body: "{}" })).status === 401);
  ok("once", now1.points === 900 && now1.games === 1 && now1.wins === 1 && (await stands(eve)).points === 700);
  for (const ws of [d, e, again]) ws.close();

  const g2 = await begin();
  await Promise.all(g2.sits.map((ws) => ws.until((m) => m.t === "room")));
  g2.sits[1].tell({ t: "bye" });
  const w2 = await g2.sits[0].until((m) => m.t === "rank");
  ok("who walks out loses, and only they lose a turn", w2?.why === "left" && w2.won && w2.left === 1 && (await stands(eve)).left === 0);
  ok("no turn left today: neither ranked nor with friends", (await why("/rank/77", eve.token)) === "day" && (await why("/new", eve.token)) === "day");
  for (const ws of g2.sits) ws.close();
  const f1 = await open("/new", dan.token), f2 = await open(`/join/${(await f1.until((m) => m.t === "room")).code}`, fay.token);
  const state = (score, rack) => ({ t: "state", n: 1, r: { rack }, rules: "{\"a\":1}", score });
  f1.tell(state([0, 0], true)), f1.tell(state([0, 0], false));
  await f2.until((m) => m.t === "state");
  await new Promise((r) => setTimeout(r, 100));
  const before = (await stands(dan)).left;
  f2.tell(state([0, 1], false)), f1.tell(state([0, 1], true)), f2.tell(state([0, 2], false));
  for (let i = 0; i < 30 && !((await stands(dan)).left === 0 && (await stands(fay)).left === 1); i++) await new Promise((r) => setTimeout(r, 100));
  ok("a match with a friend is one turn, after its first rack", before === 1 && (await stands(dan)).left === 0 && (await stands(fay)).left === 1);
  const [gil, hoa] = await Promise.all(["gil01", "hoa01"].map(named));
  const look = [await open("/rank/77", gil.token), await open("/rank/77", gil.token)];
  ok("looking on two devices: the first is told", (await look[0].until((m) => m.t === "no"))?.why === "busy");
  const third = await open("/rank/77", hoa.token), found = await third.until((m) => m.t === "match");
  ok("the second finds", (await look[1].until((m) => m.t === "match"))?.code === found?.code && Boolean(found));
  ok("what goes on inside is not for outside", (await Promise.all(["settle", "begin", "played", "seek", "stand", "forget"].map((how) => as(gil, how, { won: true, id: "x", theirs: 9000 })))).every((r) => r.status === 404) && (await fetch(`${at}/disputes`)).status === 200 && !(await (await fetch(`${at}/disputes`)).text()).startsWith("["));
  for (const ws of [alone, f1, f2, third, ...look]) ws.close();

  // ---- kept out
  {
    let bad1 = await signIn("rude"), rude = bad1.got;
    const ban = (what, key = "k".repeat(32)) => call("/ban", what, { "X-Bida-Key": key });
    const met = async (path, token) => {
      const ws = await open(path, token), m = await ws.until((x) => x.t === "no" || x.t === "room" || x.t === "wait");
      ws.close();
      return m;
    };
    await as(rude, "name", { name: "rude01" });
    ok("only who has the key keeps anybody out", (await (await ban({ name: "rude01", days: 7 }, "x")).text()).startsWith("Bida") && (await (await call("/ban", { name: "rude01", days: 7 })).text()).startsWith("Bida") && (await as(rude, "ban", { days: 0 })).status === 404 && (await met("/new", rude.token)).t === "room");
    ok("nothing odd", (await ban({ name: "nobody99", days: 7 })).status === 404 && (await ban({ name: "rude01", days: -1 })).status === 400 && (await ban({ name: "rude01", days: 1.5 })).status === 400 && (await ban({ name: "../x", days: 1 })).status === 400 && (await ban({ name: "rude01" })).status === 400);
    const { until } = await (await ban({ name: "rude01", days: 7 })).json();
    const shutOut = async () => {
      const all = [await met("/new", rude.token), await met("/join/12345", rude.token), await met("/rank/77", rude.token)];
      return all.every((m) => m?.why === "barred" && m.until === until);
    };
    ok("kept out of rooms, tables and ranked, and told for how long", Math.abs(until - Date.now() - 7 * 86_400_000) < 5000 && (await shutOut()));
    ok("but not out of their own things", (await as(rude, "sync", { rev: 0 })).status === 200);
    await as(rude, "delete");
    rude = (await signIn("rude")).got;
    ok("deleting the account does not help", await shutOut());
    await as(rude, "name", { name: "rude02" });
    const sees = async () => (await (await fetch(`${at}/now`, { headers: { "X-Bida-Key": "k".repeat(32) } })).json());
    await ban({ name: "rude02", days: 7 });
    ok("who is kept out is listed", (await sees()).barred.map((b) => b.name).join() === "rude02");
    ok("and let in again", (await (await ban({ name: "rude02", days: 0 })).json()).until === 0 && (await met("/new", rude.token)).t === "room" && (await met("/rank/77", rude.token)).t === "wait");
  }

  // ---- one player
  {
    const key = { "X-Bida-Key": "k".repeat(32) }, about = (what, k = key) => call("/player", what, k), see = async () => (await fetch(`${at}/now`, { headers: key })).json();
    const before = await see(), today = new Date(Date.now() + 7 * 3_600_000).toISOString().slice(0, 10), joined = (s) => s.days[today]?.joined ?? 0;
    const lan = (await signIn("lan")).got;
    await signIn("lan");
    ok("new players are counted, once", joined(await see()) === joined(before) + 1 && before.days[today].played > 0);
    await as(lan, "name", { name: "lan01" });
    ok("only who has the key", (await (await about({ name: "lan01" }, {})).text()).startsWith("Bida") && (await (await about({ name: "lan01", coins: 5 }, { "X-Bida-Key": "x" })).text()).startsWith("Bida") && (await as(lan, "about", { coins: 5 })).status === 404);
    const odd = [{ coins: 0 }, { coins: -5 }, { coins: 1e6 }, { coins: "5" }, { pack: "gold" }, { rename: 1 }, { anew: false }, { coins: 5, pack: "all" }, { constructor: 1 }, { barred: 0 }];
    ok("nothing odd", (await Promise.all(odd.map((o) => about({ name: "lan01", ...o })))).every((r) => r.status === 400) && (await about({ name: "nobody99" })).status === 404);
    const was = await (await about({ name: "lan01" })).json();
    ok("how they stand", was.name === "lan01" && was.coins === 100 && was.pack === "" && was.barred === 0 && was.rank.left === 2 && Date.now() - was.seen < 60_000);
    ok("a present", (await (await about({ name: "lan01", coins: 500 })).json()).coins === 600 && (await (await as(lan, "sync", { rev: 0 })).json()).coins === 600);
    ok("a pack: as many matches as one likes", (await (await about({ name: "lan01", pack: "all" })).json()).rank.left === -1 && (await (await as(lan, "rank")).json()).left === -1);
    const took = (await (await as(lan, "sync", { rev: 0 })).json());
    await about({ name: "lan01", pack: "table" });
    const again = (await (await as(lan, "sync", { rev: 0 })).json());
    ok("the game hears of it, and the coins come once", took.pack === "all" && took.coins === 1100 && again.pack === "table" && again.coins === 1100);
    ok("and taken back", (await (await about({ name: "lan01", pack: "" })).json()).rank.left === 2);
    await about({ name: "lan01", rename: true });
    ok("a name taken away: the game hears of it, and nobody gets it", (await (await as(lan, "sync", { rev: 0 })).json()).name === "" && (await as(lan, "name", { name: "lan01" })).status === 409 && (await about({ name: "lan01" })).status === 404 && (await call("/ban", { name: "lan01", days: 1 }, key)).status === 404);
    ok("they choose another, and have all that was theirs", (await as(lan, "name", { name: "lan02" })).status === 200 && (await (await about({ name: "lan02" })).json()).coins === 1100);
    const climbed = await (await about({ name: "dan01" })).json(), back = await (await about({ name: "dan01", anew: true })).json();
    ok("ranked from the beginning", climbed.rank.games > 0 && climbed.rank.points !== 800 && back.rank.points === 800 && back.rank.games === 0 && back.rank.left === climbed.rank.left);
    const tell = (name) => call("/report", { who: "x", name, why: "name", by: "y" });
    await tell("lan02"), await tell("lan02"), await tell("other1");
    await call("/done", { name: "lan02" }, {});
    const kept = (await see()).reports.filter((r) => r.name === "lan02").length;
    await call("/done", { name: "lan02" }, key);
    const now = (await see()).reports;
    ok("reports that are dealt with go, by who has the key", kept === 2 && !now.some((r) => r.name === "lan02") && now.some((r) => r.name === "other1"));
  }

  // ---- paid for
  {
    const ann = (await signIn("ann")).got, ben = (await signIn("ben")).got, buy = async (who, transaction) => { const r = await as(who, "bought", { transaction }); return { status: r.status, ...(await r.json()) }; };
    const has = async (who) => (await (await as(who, "sync", { rev: 0 })).json()), part = (o) => `e30.${Buffer.from(JSON.stringify(o)).toString("base64url")}.x`;
    const notify = (id) => call("/apple/notify", { signedPayload: part({ data: { signedTransactionInfo: part({ transactionId: id }) } }) });
    ok("nobody buys without an account, or with an odd number", (await call("/me/bought", { transaction: "1000" })).status === 401 && (await buy(ann, "../1")).status === 400 && (await buy(ann, 1000)).status === 400 && (await as(ann, "paid", { id: "1000", buys: "all" })).status === 404);
    ok("nothing for what was never bought, or paid back", (await buy(ann, "8880")).why === "none" && (await buy(ann, "1009")).why === "none" && (await has(ann)).pack === "");
    const first = await buy(ann, "1000"), twice = await buy(ann, "1000");
    ok("the small pack and its coins, once", first.pack === "table" && first.coins === 600 && twice.pack === "table" && twice.coins === 600 && (await has(ann)).pack === "table");
    ok("not for a second account", (await buy(ben, "1000")).why === "other" && (await has(ben)).pack === "");
    ok("the step up", (await buy(ann, "3000")).pack === "all" && (await has(ann)).coins === 600);
    ok("and alone it is nothing", (await buy(ben, "3100")).pack === "" && (await has(ben)).pack === "");
    await notify("5555"), await call("/apple/notify", "x"), await notify("3000");
    ok("Apple saying something changes nothing by itself", (await has(ann)).pack === "all");
    await notify("3009");
    const less = (await has(ann)).pack;
    await notify("1009");
    ok("the money back, the pack gone", less === "table" && (await has(ann)).pack === "");
    await buy(ann, "2000"), await as(ann, "delete");
    ok("whoever deletes the account can have it on a new one", (await buy(ben, "2000")).pack === "all");
  }

  // ---- the switches
  {
    const key = { "X-Bida-Key": "k".repeat(32) }, turn = (what, to, k = key) => call("/set", { what, to }, k), now = async () => (await fetch(`${at}/switches`)).json();
    const met = async (path, token) => {
      const ws = await open(path, token), m = await ws.until((x) => ["no", "room", "wait"].includes(x.t));
      ws.close();
      return m;
    };
    const vn = (h, m = 0) => Date.UTC(2027, 0, 5, h - 7, m);
    ok("the hours are those in Vietnam", rankOpen({ rank: "20-22" }, vn(20)) && rankOpen({ rank: "20-22" }, vn(21, 59)) && !rankOpen({ rank: "20-22" }, vn(22)) && !rankOpen({ rank: "20-22" }, vn(19, 59)));
    ok("also over midnight, and until it", rankOpen({ rank: "22-2" }, vn(23)) && rankOpen({ rank: "22-2" }, vn(1)) && !rankOpen({ rank: "22-2" }, vn(2)) && rankOpen({ rank: "20-24" }, vn(23)) && !rankOpen({ rank: "20-24" }, vn(0)));
    ok("closed unless it is said", !rankOpen({ rank: "off" }) && !rankOpen({}) && rankOpen({ rank: "on" }));
    ok("only who has the key turns them", (await (await turn("rank", "off", {})).text()).startsWith("Bida") && (await (await turn("rank", "off", { "X-Bida-Key": "x" })).text()).startsWith("Bida") && (await now()).rank === "on");
    const odd = [["rank", "maybe"], ["rank", "20-20"], ["rank", "0-24"], ["rank", 1], ["free", -1], ["free", "5"], ["places", []], ["places", ["../x"]], ["news", "hi"], ["news", { vi: "a" }], ["news", { vi: "a\nb", en: "b" }], ["oldest", 1.5], ["online", 0], ["shop", "on"], ["constructor", 1]];
    ok("nothing odd", (await Promise.all(odd.map(([w, to]) => turn(w, to)))).every((r) => r.status === 400));
    const kim = (await signIn("kim")).got;
    await as(kim, "name", { name: "kim01" });
    const waits = await open("/rank/77", kim.token);
    await waits.until((m) => m.t === "wait");
    await turn("rank", "off");
    ok("closed: who waits is told, and who comes", (await waits.until((m) => m.t === "no")).why === "closed" && (await met("/rank/77", kim.token)).why === "closed" && (await now()).rank === "off");
    ok("and friends still meet", (await met("/new", kim.token)).t === "room");
    await turn("rank", "on"), await turn("oldest", 78);
    ok("an old game is told so", (await met("/rank/77", kim.token)).why === "old" && (await met("/rank/78", kim.token)).t === "wait");
    await turn("oldest", 0), await turn("online", false);
    ok("all of it closed, and open again", (await met("/new", kim.token)).why === "shut" && (await met("/join/12345", kim.token)).why === "shut" && (await met("/rank/77", kim.token)).why === "closed" && (await now()).online === false
      && (await new Promise((done) => { const ws = new WebSocket(at.replace("http", "ws") + "/hall/77"); ws.onopen = () => done(false); ws.onerror = () => done(true); })));
    await turn("online", true), await turn("oldest", 78);
    ok("open", (await met("/new", kim.token)).t === "room" && (await now()).online === true);
    await turn("shop", true);
    const host = await open("/new/plain", kim.token), card = { t: "open", v: 77, id: "h", name: "x", race: 3, secs: 30, place: "street", table: 40 };
    const code = (await host.until((m) => m.t === "room"))?.code;
    ok("on sale: a room of one's own takes a pack, a table in the plain hall does not", (await met("/new", kim.token)).why === "pack" && /^\d{5}$/.test(code));
    host.tell({ ...card, game: "ten", hall: "plain" }), host.tell({ ...card, game: "nine", hall: "club" });
    await new Promise((r) => setTimeout(r, 200));
    ok("and that is no way round it", (await met(`/join/${code}`, kim.token)).why === "no-room");
    host.tell({ ...card, game: "nine", hall: "plain" });
    await host.until((m) => m.t === "table");
    ok("in the hall anybody may come", (await met(`/join/${code}`, kim.token)).t === "room");
    host.close();
    await call("/player", { name: "kim01", pack: "table" }, key);
    ok("with a pack", (await met("/new", kim.token)).t === "room");
    await call("/player", { name: "kim01", pack: "" }, key), await turn("shop", false);
    await turn("free", 7), await turn("places", ["studio"]), await turn("news", { vi: "Tối nay bảo trì", en: "Maintenance tonight" });
    const all = await now();
    ok("the others", (await (await as(kim, "rank")).json()).limit === 7 && all.places.join() === "studio" && all.news.vi === "Tối nay bảo trì" && all.oldest === 78 && !("free" in all));
    await turn("news", null), await turn("oldest", 0), await turn("free", 2);
    ok("and no more", (await now()).news === null);

    // ---- for the dashboard
    ok("who looks has the key", (await (await fetch(`${at}/now`)).text()).startsWith("Bida") && (await (await fetch(`${at}/now`, { headers: { "X-Bida-Key": "x" } })).text()).startsWith("Bida"));
    const see = async () => (await fetch(`${at}/now`, { headers: key })).json(), was = await see();
    const eye = await open("/hall/77"), looks = await open("/rank/77", kim.token), sits = await open("/new", kim.token);
    await eye.until((m) => m.t === "hall"), await looks.until((m) => m.t === "wait"), await sits.until((m) => m.t === "room");
    sits.tell({ t: "open", v: 77, id: "h", name: "x", game: "nine", race: 3, secs: 30, hall: "plain", table: 33, place: "street" });
    await sits.until((m) => m.t === "table");
    const sees = await see(), mine = sees.tables.find((t) => t.name === "kim01");
    ok("the tables, and who looks", mine?.hall === "plain" && !("code" in mine) && !("id" in mine) && sees.watching === was.watching + 1 && sees.seeking === was.seeking + 1 && sees.switches.free === 2);
    const day = new Date(Date.now() + 7 * 3_600_000);
    ok("the most at once, by the hour", sees.peaks[day.toISOString().slice(0, 10)]?.length === 24 && sees.peaks[day.toISOString().slice(0, 10)][day.getUTCHours()] >= sees.watching);
    for (const ws of [eye, looks, sits]) ws.close();
  }

  let last = 0;
  for (let i = 0; i < 40; i++) last = (await as(two, "sync")).status;
  ok("not too often", last === 429);
  ok("deleted is gone", (await as(two, "delete")).status === 200 && (await as(two, "sync")).status === 401);
  const three = (await signIn()).got;
  a = await (await as(three, "sync", { rev: 0 })).json();
  ok("and starts anew", a.coins === 100 && a.rev === 0 && a.bought.length === 0);
  // ---- a relay that takes no guests
  const strict = spawn(process.execPath, [here("local.mjs").pathname.replace(/^\/(\w:)/, "$1"), "8792"], { env: { ...env, GUESTS: "0" }, stdio: ["ignore", "ignore", "inherit"] });
  try {
    for (let i = 0; i < 50 && !(await fetch("http://127.0.0.1:8792").catch(() => null)); i++) await new Promise((r) => setTimeout(r, 100));
    const turned = await Promise.all(["/new", "/join/12345"].map((p) => new Promise((done) => {
      const ws = new WebSocket(`ws://127.0.0.1:8792${p}`);
      ws.onmessage = (m) => done(JSON.parse(m.data).why);
    })));
    ok("no guests where there are to be none", turned.join() === "sign-in,sign-in");
  } finally {
    strict.kill();
  }
} finally {
  relay.kill();
}
console.log("bad", bad);
process.exit(bad ? 1 : 0);
