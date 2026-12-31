// Copyright (c) 2026 Bida Sim fork authors.
//
// test.mjs: accounts, tried from outside against local.mjs.   node relay/test.mjs
import { spawn } from "node:child_process";
import { readFileSync } from "node:fs";
import { A_DAY, CUPS, GIFT, PRICES, count, google } from "./account.mjs";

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

const claims = (c) => `x.${Buffer.from(JSON.stringify({ iss: "https://accounts.google.com", aud: "me", exp: 2e9, nonce: "n", sub: "7", ...c })).toString("base64url")}.x`;
ok("Google's token", google(claims({}), "me", "n", 1e12) === "7");
ok("not somebody else's", [{ iss: "https://evil" }, { aud: "you" }, { exp: 1 }, { nonce: "m" }, { sub: 7 }].every((c) => google(claims(c), "me", "n", 1e12) === null) && google("junk", "me", "n") === null);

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
  ok("the token, once", one.t === "in" && (await call(`/login/${l.id}/take`, {}, { "X-Bida-Key": l.key })).status === 404);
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
