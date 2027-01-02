// Copyright (c) 2026 Bida Sim fork authors.
//
// account.mjs: who a player is and what they have, for every device they sign in on. One Durable
// Object for each account and, for ten minutes, one for each attempt to sign in.
//
// Signing in happens in the browser; the game never sees a password (game/scripts/account.gd):
//   POST /login/new            the game begins     → {"id","key","code","url"}
//   GET  /login/<id>           what the game opens: goes straight on to Google, and from there to
//   GET  /login/back           which has Firebase say who it is and sends the browser back to the
//                              game on the same device with a proof
//   POST /login/<id>/take      the game asks, with its key and the proof, and gets its token
// The proof is there because anybody may be sent such an address by somebody else: the proof then
// ends up on the wrong device. A game that nothing can be sent back to has the page show a code
// instead, the same as the game shows, with a button to go on (POST /login/<id>/google).
// With "Authorization: Bearer <account>.<secret>":
//   POST /me/sync              what was earned, bought and played since; answers with what holds
//   POST /me/name              {"name"}: the name others see, once for each account and for one account only
//                              → {"name"}, or 409 {"why":"taken"}, or 409 {"why":"has","name"}
//   POST /me/rank              how they stand in ranked play, and how many matches are left today (rank.mjs)
//   POST /me/top               the best of this season
//   POST /me/bought            a pack paid for at the App Store (store.mjs)
//   POST /me/out, /me/delete   (deleted: the name is free again)
// For whoever runs the relay (worker.mjs, REPORT_KEY):
//   POST /ban                  {"name","days"}: kept from playing online for so long, 0: no longer → {"until"}
//   POST /player               {"name"}: how they stand → {"name","coins","things","cups","pack","barred","seen","rank"}; and with one of these it is done first:
//                              "coins": so many more, as a present; "pack": "", "table" or "all" (PACKS), given for nothing;
//                              "rename": true, the name is taken away for good and the game asks for another; "anew": true, ranked from the beginning
//
// Kept of a person: a hash of their number at Firebase, and what it takes to delete them there. Their
// name and picture only pass through to the game that asked, which shows them to nobody else; Firebase
// has them too. No e-mail address: Google is not asked for it.
// Coins are counted here: how many a day can bring and what things cost is decided by this file.

import { often } from "./worker.mjs";
import { best, inAccount, unlist } from "./rank.mjs";
import { about as whichOne, APPLE, comes_to } from "./store.mjs";

const LOGIN_MS = 10 * 60_000;
const SESSION_MS = 180 * 86_400_000;   // not used for so long: signed out
const SESSIONS = 10;                   // devices to an account
const SAID = 100_000, SAVED = 64_000;  // characters
const BACK_DAYS = 60;                  // how late a day without a network may still be told
const OWN = ["seek", "may", "played", "begin", "release", "settle", "ban", "about", "paid", "refunded"];   // asked by the relay itself, never from outside (me())
const LONGEST_BAN = 3650;              // days
const WITH_PACK = 500;                 // coins that come with the first one
const PRESENT = 5000;                  // coins at a time
const PACKS = ["", "table", "all"];    // what is to be sold (docs): none, the one for a table of one's own, all of it
const NOBODY = "-";                    // who has a name that nobody may have
const SYNCS = 30;                      // for one account in a minute
const NAME = /^[a-z0-9]{3,16}$/;       // as in game/scripts/nick.gd
const OURS = ["admin", "administrator", "bidasim", "bida", "support", "hotro", "system", "hethong", "moderator", "mod", "quantri", "nguoichoi", "player"];

// as in game/scripts/wallet.gd and earnings.gd (test.mjs compares them)
export const GIFT = 100;
export const A_DAY = 300;
export const CUPS = [150, 250, 400, 600, 1000];
export const PRICES = {
  cue_azure: 300, cue_emerald: 500, cue_lagoon: 800, cue_lotus: 1200, cue_lava: 1200, cue_amethyst: 1800, cue_brocade: 1800,
  cloth_charcoal: 120, cloth_slate: 120, cloth_powder_blue: 120, cloth_electric_blue: 120, cloth_burgundy: 120, cloth_camel: 120,
};

const hex = (bytes) => [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, "0")).join("");
const secret = () => hex(crypto.getRandomValues(new Uint8Array(32)));
const hash = async (text) => hex(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)));
const day = (ms) => new Date(ms).toISOString().slice(0, 10);
const log = (what, more = {}) => console.log(JSON.stringify({ what, ...more }));   // (never a token, a code or a whole account number)
const answer = (what, status = 200) => new Response(JSON.stringify(what), { status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff" } });
const no = (status) => answer({ error: status }, status);
const post = (stub, how, body = {}) => stub.fetch(new Request(`https://do/${how}`, { method: "POST", body: JSON.stringify(body) }));
const attempt = (env, id) => env.LOGIN.get(env.LOGIN.idFromName(id));
const account = (env, id) => env.ACCOUNT.get(env.ACCOUNT.idFromName(id));
/// The same from the number a name is kept with (me()), which is not the one in a token.
const holder = (env, number) => env.ACCOUNT.get(env.ACCOUNT.idFromString(number));
// (purchases are kept as names are: "apple-<number>" belongs to one account)
const nick = async (env, name, how, who) => (await post(env.NICK.get(env.NICK.idFromName(name)), how, { who })).json();
const bearer = (request) => /^Bearer ([0-9a-f]{64})\.([0-9a-f]{64})$/.exec(request.headers.get("Authorization") ?? "");

/// Where one can sign in. `go`: the page to send them to; `who`: who came back, {who, keep, name, photo}, or null.
export const PROVIDERS = {
  google: {
    name: "Google",
    ready: (env) => Boolean(env.GOOGLE_ID && env.GOOGLE_SECRET && env.FIREBASE_KEY),
    go: (env, back, state) => "https://accounts.google.com/o/oauth2/v2/auth?" + new URLSearchParams({
      client_id: env.GOOGLE_ID, redirect_uri: back, response_type: "code", scope: "openid profile", state, prompt: "select_account" }),
    async who(env, back, code) {
      const got = await ask("https://oauth2.googleapis.com/token", new URLSearchParams({
        client_id: env.GOOGLE_ID, client_secret: env.GOOGLE_SECRET, code, redirect_uri: back, grant_type: "authorization_code" }));
      return got?.id_token ? firebase(env, back, new URLSearchParams({ id_token: got.id_token, providerId: "google.com" })) : null;
    },
  },
};

/// What a server answers, null when it says no (which is logged).
async function ask(where, what) {
  const form = what instanceof URLSearchParams;
  const got = await fetch(where, { method: "POST", signal: AbortSignal.timeout(10_000), body: form ? what : JSON.stringify(what), headers: form ? {} : { "Content-Type": "application/json" } });
  const said = await got.json().catch(() => null);
  if (got.ok) return said ?? {};
  const why = said?.error?.message ?? said?.error;
  log("no from", { host: new URL(where).host, status: got.status, why: typeof why === "string" ? why.slice(0, 80) : "" });
  return null;
}

/// Firebase looks the provider's token over and knows the player by a number of its own.
async function firebase(env, back, token) {
  const got = await ask(`https://identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=${env.FIREBASE_KEY}`,
    { requestUri: back, postBody: token.toString(), returnSecureToken: true, returnIdpCredential: false });
  return typeof got?.localId === "string" && got.localId !== "" ? { who: `firebase:${got.localId}`, keep: got.refreshToken, ...shown(got.displayName, got.photoUrl) } : null;
}

/// A name of one line, and a picture only from where Google keeps them.
export function shown(name, photo) {
  return {
    name: typeof name === "string" ? [...name.replace(/[\p{C}\p{Zl}\p{Zp}]/gu, "").trim()].slice(0, 40).join("") : "",
    photo: typeof photo === "string" && photo.length < 1000 && /^https:\/\/lh\d\.googleusercontent\.com\/[\w\-./=]+$/.test(photo) ? photo.replace(/=s\d+-c$/, "=s192-c") : "",
  };
}

async function forget(env, keep) {
  const got = await ask(`https://securetoken.googleapis.com/v1/token?key=${env.FIREBASE_KEY}`, new URLSearchParams({ grant_type: "refresh_token", refresh_token: keep }));
  return Boolean(got?.id_token && (await ask(`https://identitytoolkit.googleapis.com/v1/accounts:delete?key=${env.FIREBASE_KEY}`, { idToken: got.id_token })));
}

/// Keeps whoever has this name from playing online, or lets them again.
export async function ban(request, env) {
  const said = await body(request, 200), days = said?.days;
  if (typeof said?.name !== "string" || !NAME.test(said.name) || !Number.isInteger(days) || days < 0 || days > LONGEST_BAN) return no(400);
  const { who } = await nick(env, said.name, "whose");
  if (!who || who === NOBODY) return no(404);
  const got = await (await post(holder(env, who), "ban", { days })).json();
  if (days > 0) await unlist(env, { name: said.name });
  await tell(env, "barred", { name: said.name, until: got.until });
  log("ban", { who: who.slice(0, 8), days });
  return answer(got);
}

/// One player, and what may be done for them: one thing at a time.
export async function player(request, env) {
  const said = await body(request, 200), { name, ...act } = said ?? {};
  const [what, more] = Object.keys(act);
  const good = what === undefined || (more === undefined && { coins: Number.isInteger(act.coins) && act.coins > 0 && act.coins <= PRESENT, pack: PACKS.includes(act.pack), rename: act.rename === true, anew: act.anew === true }[what] === true);
  if (typeof name !== "string" || !NAME.test(name) || !good) return no(400);
  const { who } = await nick(env, name, "whose");
  if (!who || who === NOBODY) return no(404);
  if (what === "rename") await nick(env, name, "void");      // (first: nobody else may get hold of it)
  const got = await (await post(holder(env, who), "about", act)).json();
  if (what === "rename" || what === "anew") await unlist(env, { name });
  if (what === "rename") await tell(env, "barred", { name, until: 0 });
  if (what !== undefined) log("player", { who: who.slice(0, 8), what });
  return answer(got);
}

/// For what the dashboard shows. Nothing waits for it to go well.
const tell = (env, how, what) => post(env.LOBBY.get(env.LOBBY.idFromName("lobby")), how, what).catch(() => log("not told", { how }));

/// Who sent this: their account and the name that belongs to them, both "" for a guest; "barred" while they are kept out.
export async function named(request, env) {
  const token = bearer(request);
  const guest = { id: "", name: "" };
  if (!token) return guest;
  try {
    const got = await post(account(env, token[1]), "who", { key: await hash(token[2]) });
    return got.status === 200 ? { id: token[1], ...(await got.json()) } : guest;
  } catch {
    return guest;
  }
}

// ---- what comes from outside -------------------------------------------------------
export async function accounts(request, env) {
  try {
    const url = new URL(request.url);
    const [area, id, how] = url.pathname.split("/").filter(Boolean);
    if (area === "me") return request.method === "POST" ? await me(request, env, id) : no(405);
    if (id === "new" && request.method === "POST") return await begin(request, env, url);
    if (id === "back" && request.method === "GET") return await back(request, env, url);
    if (!/^[0-9a-f]{64}$/.test(id ?? "")) return no(404);
    if (how === undefined && request.method === "GET") return await door(env, url, id);
    if (how === "take" && request.method === "POST") return await take(request, env, id);
    if (Object.hasOwn(PROVIDERS, how ?? "") && request.method === "POST") {
      return request.headers.get("Origin") === url.origin && PROVIDERS[how].ready(env) ? await go(env, url, id, how) : no(403);
    }
    return no(404);
  } catch (e) {
    log("error", { name: e?.name, message: String(e?.message).slice(0, 200) });
    return no(500);
  }
}

async function begin(request, env, url) {
  if (await often(env.KNOCKS, request)) return no(429);
  const said = await body(request, 200);
  const id = secret(), key = secret();
  const code = String(1000 + (crypto.getRandomValues(new Uint32Array(1))[0] % 9000));
  const port = said?.port;
  const to = Number.isInteger(port) && port > 1023 && port < 65_536 ? `http://127.0.0.1:${port}/` : said?.app === true ? "bidasim://in" : null;
  await post(attempt(env, id), "new", { key: await hash(key), code, en: said?.lang === "en", to });
  return answer({ id, key, code, url: `${url.origin}/login/${id}` });
}

/// On to Google, or the page with the code. Only the page's own button goes on from there (see
/// `accounts`), so nobody can be sent past it.
async function door(env, url, id) {
  const l = await (await post(attempt(env, id), "look")).json();
  if (!l) return page(false, "Trang này đã hết hạn", "Quay lại game và bấm Đăng nhập lần nữa.", "", 404);
  const open = Object.entries(PROVIDERS).filter(([, p]) => p.ready(env));
  if (l.to && open.length > 0) return go(env, url, id, open[0][0]);
  const words = l.en ? ["Sign in to Bida Sim", "The game shows this number now. If it does not, or you did not press Sign in, close this page.", "Continue with "]
    : ["Đăng nhập Bida Sim", "Game đang hiện đúng số này. Nếu không giống, hoặc bạn không bấm Đăng nhập trong game, hãy đóng trang này.", "Tiếp tục với "];
  const buttons = open.map(([key, p]) => `<form method="post" action="/login/${id}/${key}"><button>${words[2]}${p.name}</button></form>`).join("");
  return page(l.en, words[0], words[1], `<p class="code">${l.code}</p>${buttons || (l.en ? "<p>Signing in is not set up yet.</p>" : "<p>Máy chủ chưa bật đăng nhập.</p>")}`);
}

async function go(env, url, id, how) {
  const tie = secret();
  const l = await (await post(attempt(env, id), "go", { how, tie: await hash(tie) })).json();
  if (!l) return page(false, "Trang này đã hết hạn", "Quay lại game và bấm Đăng nhập lần nữa.", "", 404);
  return new Response("", { status: 303, headers: { Location: PROVIDERS[how].go(env, `${url.origin}/login/back`, id), "Cache-Control": "no-store",
    "Set-Cookie": `__Host-bida=${tie}; Path=/; Max-Age=600; Secure; HttpOnly; SameSite=Lax` } });
}

/// Back from Google, in the browser that went there: the cookie says so.
async function back(request, env, url) {
  const id = url.searchParams.get("state") ?? "", code = url.searchParams.get("code") ?? "";
  const tie = /(?:^|;\s*)__Host-bida=([0-9a-f]{64})(?:;|$)/.exec(request.headers.get("Cookie") ?? "")?.[1];
  const failed = (en) => (en ? page(true, "Not signed in", "Go back to the game and try again.", "", 400) : page(false, "Chưa đăng nhập được", "Quay lại game và thử lại.", "", 400));
  if (!/^[0-9a-f]{64}$/.test(id) || !tie) return failed(false);
  const l = await (await post(attempt(env, id), "back", { tie: await hash(tie) })).json();
  if (!l) return failed(false);
  const send = (what) => new Response("", { status: 303, headers: { Location: `${l.to}?${what}`, "Cache-Control": "no-store", "Referrer-Policy": "no-referrer" } });
  const got = code === "" ? null : await PROVIDERS[l.how].who(env, `${url.origin}/login/back`, code);
  if (!got) {
    log("login refused", { how: l.how });
    return l.to?.startsWith("bidasim:") ? send("no=1") : failed(l.en);
  }
  const proof = secret();
  await post(attempt(env, id), "known", { who: await hash(got.who), keep: got.keep ?? null, name: got.name ?? "", photo: got.photo ?? "", proof: await hash(proof) });
  // (Google may have sent them here with a "#" at the end. A browser hands that on to the next address, and on an
  // iPad the game gets to see it: without something in between it would be a part of the proof)
  if (l.to) return send(`k=${proof}&ok=1`);
  return l.en ? page(true, "Signed in", "You can close this page and go back to the game.") : page(false, "Đã đăng nhập", "Đóng trang này và quay lại game.");
}

async function take(request, env, id) {
  const l = await (await post(attempt(env, id), "take", { key: await hash(request.headers.get("X-Bida-Key") ?? ""), proof: await hash(request.headers.get("X-Bida-Proof") ?? "") })).json();
  if (!l) return no(404);
  if (!l.who) return answer({ t: "wait" });
  const { key, first } = await (await post(account(env, l.who), "in", { keep: l.keep })).json();
  if (first) await tell(env, "joined", {});
  log("login", { how: l.how, who: l.who.slice(0, 8) });
  return answer({ t: "in", token: `${l.who}.${key}`, how: l.how, name: l.name, photo: l.photo });
}

async function me(request, env, how) {
  const token = bearer(request);
  if (!token) return no(401);
  if (!["sync", "name", "rank", "top", "bought", "out", "delete"].includes(how)) return no(404);
  const said = await body(request, SAID);
  if (!said) return no(400);
  if (how === "bought") return bought(request, env, token, said);
  const got = await post(account(env, token[1]), how, { key: await hash(token[2]), said });
  if (got.status === 401) log("session refused", { who: token[1].slice(0, 8) });
  const says = await got.json();
  if (how === "top" && got.status === 200) return answer(await best(env, token[1]));
  if (how === "delete" && got.status === 200) {
    if (says.name) await tell(env, "barred", { name: says.name, until: 0 });
    await unlist(env, { who: token[1] }).catch(() => log("still listed", { who: token[1].slice(0, 8) }));
    const gone = says.keep ? await forget(env, says.keep).catch(() => false) : true;
    log("deleted", { who: token[1].slice(0, 8), firebase: gone });
    return answer({});
  }
  return answer(says, got.status);
}

async function bought(request, env, token, said) {
  if (typeof said.transaction !== "string" || !/^\d{1,24}$/.test(said.transaction)) return no(400);
  if (!(await named(request, env)).id) return no(401);
  if (await often(env.DOORS, request)) return no(429);
  if (!APPLE.ready(env)) return no(503);
  let t;
  try {
    t = await APPLE.look(env, said.transaction);
  } catch (e) {
    log("apple did not answer", { message: String(e?.message).slice(0, 60) });
    return no(503);                    // (the game asks again)
  }
  if (!t?.good) return answer({ why: "none" }, 409);
  const got = await post(account(env, token[1]), "paid", { id: t.id, buys: t.what });
  log("bought", { who: token[1].slice(0, 8), what: t.what, status: got.status });
  return answer(await got.json(), got.status);
}

/// Apple has something to say about a purchase: if the money has gone back, so does the pack.
export async function notified(request, env) {
  if (await often(env.DOORS, request)) return no(429);
  const number = whichOne(await body(request, SAID));
  if (!number || !APPLE.ready(env)) return answer({});
  let t;
  try {
    t = await APPLE.look(env, number);
  } catch {
    return no(503);                    // (Apple sends it again later)
  }
  if (!t || t.good) return answer({});
  const { who } = await nick(env, `apple-${t.id}`, "whose");
  if (who) {
    await post(holder(env, who), "refunded", { id: t.id });
    log("paid back", { who: who.slice(0, 8), what: t.what });
  }
  return answer({});
}

/// What was sent, when it is an object and no longer than `most`; else null.
async function body(request, most) {
  if (Number(request.headers.get("Content-Length") ?? 0) > most * 4) return null;
  const text = await request.text();
  if (text.length > most) return null;
  try {
    const what = JSON.parse(text);
    return what && typeof what === "object" && !Array.isArray(what) ? what : null;
  } catch {
    return null;
  }
}

/// All the words are this file's own: nothing from outside is ever put into a page.
function page(en, title, about, more = "", status = 200) {
  return new Response(`<!doctype html><html lang="${en ? "en" : "vi"}"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>${title}</title><style>
body{margin:0;min-height:100vh;display:grid;place-items:center;background:#0d1b24;color:#efe9dc;font:18px/1.5 system-ui,sans-serif}
main{max-width:26rem;padding:2rem;text-align:center}h1{font-size:1.7rem;margin:0 0 .5rem}.code{font-size:3.4rem;font-weight:700;letter-spacing:.2em;margin:1rem 0;color:#e8b84a}
button{font:inherit;font-weight:600;padding:.8rem 1.6rem;border:0;border-radius:.4rem;background:#e8b84a;color:#14100a;cursor:pointer}</style><main><h1>${title}</h1><p>${about}</p>${more}</main></html>`,
  { status, headers: { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store", "Referrer-Policy": "same-origin", "X-Content-Type-Options": "nosniff", "X-Frame-Options": "DENY",
    "Strict-Transport-Security": "max-age=31536000", "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; form-action 'self' https://accounts.google.com; frame-ancestors 'none'; base-uri 'none'" } });
}

// ---- one attempt to sign in ----------------------------------------------------------
/// new → go (to Google) → back, once → known → take, once.
export class Login {
  constructor(ctx) {
    this.kept = ctx.storage;
  }

  async fetch(request) {
    const how = new URL(request.url).pathname.slice(1), said = await request.json();
    if (how === "new") {
      await this.kept.put("login", { ...said, until: Date.now() + LOGIN_MS });
      await this.kept.setAlarm(Date.now() + LOGIN_MS);
      return answer({});
    }
    const l = await this.kept.get("login");
    if (!l || l.until < Date.now()) return answer(null);
    if (how === "look") return answer(l.who ? null : { code: l.code, en: l.en, to: l.to });
    if (how === "go") {
      if (l.who) return answer(null);
      await this.kept.put("login", { ...l, how: said.how, tie: said.tie });
      return answer({});
    }
    if (how === "back") {
      if (l.who || !l.tie || l.tie !== said.tie) return answer(null);
      await this.kept.put("login", { ...l, tie: null });
      return answer({ how: l.how, en: l.en, to: l.to });
    }
    if (how === "known") {
      await this.kept.put("login", { ...l, who: said.who, keep: said.keep, name: said.name, photo: said.photo, proof: said.proof });
      return answer({});
    }
    if (how === "take") {
      if (l.key !== said.key) return answer(null);
      if (!l.who || (l.to && l.proof !== said.proof)) return answer({ who: null });
      await this.kept.deleteAll();
      return answer({ who: l.who, how: l.how, keep: l.keep, name: l.name, photo: l.photo });
    }
    return no(404);
  }

  async alarm() {
    await this.kept.deleteAll();
  }
}

// ---- one account -----------------------------------------------------------------------
export class Account {
  constructor(ctx, env) {
    this.ctx = ctx;
    this.env = env;
    this.kept = ctx.storage;
    this.times = [];
  }

  // (one thing at a time: two devices may be telling their stories at once)
  fetch(request) {
    return this.ctx.blockConcurrencyWhile(() => this.answer(request));
  }

  async answer(request) {
    const how = new URL(request.url).pathname.slice(1), sent = await request.json(), { key, said, keep } = sent;
    const now = Date.now();
    let sessions = ((await this.kept.get("sessions")) ?? []).filter((s) => now - s.seen < SESSION_MS);
    if (how === "in") {
      const fresh = secret();
      sessions = [...sessions, { key: await hash(fresh), seen: now }].sort((a, b) => b.seen - a.seen).slice(0, SESSIONS);
      const first = !(await this.kept.get("purse"));
      if (first) await this.kept.put("purse", { coins: GIFT, bought: {}, cups: [], days: {}, batches: [], told: false });
      await this.kept.put("sessions", sessions);
      if (keep) await this.kept.put("keep", keep);
      return answer({ key: fresh, first });
    }
    if (how === "ban") {
      const until = sent.days > 0 ? now + sent.days * 86_400_000 : 0;
      await this.bar(until);
      return answer({ until });
    }
    if (how === "about") return answer(await this.about(sent, sessions, now));
    if (how === "paid") return this.paid(sent);
    if (how === "refunded") return this.refunded(sent.id);
    if (OWN.includes(how)) return answer(await inAccount(this.kept, this.env, how, sent, now));
    const session = sessions.find((s) => s.key === key);
    if (!session) return no(401);
    if (how === "who") {
      const barred = (await this.kept.get("barred")) ?? 0;
      return answer({ name: (await this.kept.get("name")) ?? "", ...(barred > now ? { barred } : {}) });
    }
    if (how === "out") {
      await this.kept.put("sessions", sessions.filter((s) => s !== session));
      return answer({});
    }
    if (how === "delete") {
      const last = (await this.kept.get("keep")) ?? null, name = (await this.kept.get("name")) ?? "", barred = (await this.kept.get("barred")) ?? 0;
      for (const k of ["name", "wants"]) await this.give(await this.kept.get(k));
      for (const id of Object.keys((await this.kept.get("paid")) ?? {})) await this.give(`apple-${id}`);      // (whoever paid can have it back on a new account)
      await this.kept.deleteAll();
      this.times = [];
      if (barred > now) await this.bar(barred);      // (or one could come back at once by deleting the account)
      return answer({ keep: last, name });
    }
    this.times = this.times.filter((t) => now - t < 60_000);
    if (this.times.length >= SYNCS) return no(429);
    this.times.push(now);
    if (how === "name") return this.call(said.name);
    if (how === "top") return answer({});
    if (how === "rank") return answer(await inAccount(this.kept, this.env, "rank", {}, now));
    if (now - session.seen > 3_600_000) {
      session.seen = now;
      await this.kept.put("sessions", sessions);
    }
    const purse = await this.kept.get("purse");
    if (count(purse, said, now)) await this.kept.put("purse", purse);
    const save = (await this.kept.get("save")) ?? { rev: 0, data: {} };
    const mine = said.save && typeof said.save === "object" && !Array.isArray(said.save) ? said.save : null;
    const holds = { coins: purse.coins, bought: Object.keys(purse.bought), days: lately(purse), name: (await this.kept.get("name")) ?? "", pack: (await this.kept.get("pack")) ?? "" };
    if (!mine || said.rev !== save.rev) return answer({ ...holds, rev: save.rev, save: save.data });   // another device was here first: the game puts the two together
    if (JSON.stringify(mine).length > SAVED) return no(413);
    await this.kept.put("save", { rev: save.rev + 1, data: mine });
    return answer({ ...holds, rev: save.rev + 1 });
  }

  /// A pack is theirs, and the first time coins with it.
  async gets(pack, purse) {
    await this.kept.put("pack", pack);
    if (purse.packed) return;
    purse.packed = true;
    purse.coins += WITH_PACK;
    await this.kept.put("purse", purse);
  }

  /// This purchase is theirs, unless another account has it.
  async paid({ id, buys }) {
    if (!(await nick(this.env, `apple-${id}`, "take", this.me())).got) return answer({ why: "other" }, 409);
    const paid = { ...((await this.kept.get("paid")) ?? {}), [id]: buys }, purse = await this.kept.get("purse");
    await this.kept.put("paid", paid);
    const pack = comes_to(paid, (await this.kept.get("pack")) ?? "");
    if (pack) await this.gets(pack, purse);
    return answer({ pack, coins: purse.coins });
  }

  /// The pack goes back to what is still paid for. (One that was a present as well goes too: it can be given again.)
  async refunded(id) {
    const { [id]: gone, ...paid } = (await this.kept.get("paid")) ?? {};
    if (!gone) return answer({});
    await this.kept.put("paid", paid);
    await this.give(`apple-${id}`);
    const pack = comes_to(paid);
    if (pack) await this.kept.put("pack", pack);
    else await this.kept.delete("pack");
    return answer({});
  }

  /// For whoever runs the relay: does what is asked and says how they stand.
  async about({ coins, pack, rename, anew }, sessions, now) {
    const purse = (await this.kept.get("purse")) ?? { coins: GIFT, bought: {}, cups: [], days: {}, batches: [], told: false };
    if (coins) {
      purse.coins += coins;
      await this.kept.put("purse", purse);
    }
    if (pack === "") await this.kept.delete("pack");
    else if (pack) await this.gets(pack, purse);
    if (rename) await this.kept.delete("name");
    if (anew) await inAccount(this.kept, this.env, "anew", {}, now);
    const barred = (await this.kept.get("barred")) ?? 0;
    return { name: (await this.kept.get("name")) ?? "", coins: purse.coins, things: Object.keys(purse.bought).length, cups: purse.cups.length, pack: (await this.kept.get("pack")) ?? "",
      barred: barred > now ? barred : 0, seen: Math.max(0, ...sessions.map((s) => s.seen)), rank: await inAccount(this.kept, this.env, "rank", {}, now) };
  }

  async bar(until) {
    if (!until) return void (await this.kept.delete("barred"));
    await this.kept.put("barred", until);
    await this.kept.setAlarm(until);
  }

  /// Nothing is left of a ban that is over.
  async alarm() {
    const until = (await this.kept.get("barred")) ?? 0;
    if (until > Date.now()) await this.kept.setAlarm(until);
    else await this.kept.delete("barred");
  }

  /// The player's name from now on, unless they have one or somebody else has this one.
  async call(name) {
    if (typeof name !== "string" || !NAME.test(name)) return no(400);
    const has = await this.kept.get("name");
    if (has) return has === name ? answer({ name }) : answer({ why: "has", name: has }, 409);
    const wants = await this.kept.get("wants");            // (broken off half way the last time)
    if (wants && wants !== name) await this.give(wants);
    await this.kept.put("wants", name);
    if (OURS.includes(name) || !(await nick(this.env, name, "take", this.me())).got) {
      await this.kept.delete("wants");
      return answer({ why: "taken" }, 409);
    }
    await this.kept.put("name", name);
    await this.kept.delete("wants");
    return answer({ name });
  }

  async give(name) {
    if (name) await nick(this.env, name, "drop", this.me());
  }

  me() {
    return String(this.ctx.id);
  }
}

// ---- one name ------------------------------------------------------------------------------
/// Whose it is: whoever asks first.
export class Nick {
  constructor(ctx) {
    this.ctx = ctx;
    this.kept = ctx.storage;
  }

  fetch(request) {
    return this.ctx.blockConcurrencyWhile(async () => {
      const how = new URL(request.url).pathname.slice(1), { who } = await request.json();
      const holds = await this.kept.get("who");
      if (how === "whose") return answer({ who: holds ?? null });
      if (how === "void") {
        await this.kept.put("who", NOBODY);
        return answer({});
      }
      if (how === "drop") {
        if (holds === who) await this.kept.deleteAll();
        return answer({});
      }
      if (holds && holds !== who) return answer({ got: false });
      await this.kept.put("who", who);
      return answer({ got: true });
    });
  }
}

/// What the last days have brought on all devices, so that each knows what is left of today.
const lately = (purse) => Object.fromEntries(Object.keys(purse.days).sort().slice(-3).map((d) => [d, brought(purse.days[d])]));

/// The coins of a day. (Games from before 2027-01-02 tell of matches online and of goals apart.)
const brought = (d) => ["play", "net", "goal"].reduce((sum, k) => sum + (Number.isSafeInteger(d?.[k]) && d[k] > 0 ? Math.min(d[k], 10_000) : 0), 0);

/// Puts what a device has to tell into the purse, once for each batch. True when it changed.
export function count(purse, said, now) {
  const batch = said.batch;
  if (typeof batch !== "string" || !/^[0-9a-f]{32}$/.test(batch) || purse.batches.includes(batch)) return false;
  const latest = day(now + 14 * 3_600_000), earliest = purse.told ? day(now - BACK_DAYS * 86_400_000) : "2026-12-01";   // (a first time brings all from before the account)
  const days = said.days && typeof said.days === "object" ? said.days : {};
  for (const d of Object.keys(days).sort().slice(-400)) {
    if (!/^\d{4}-\d\d-\d\d$/.test(d) || d > latest || d < earliest) continue;
    const had = brought(purse.days[d]);
    const got = Math.max(0, Math.min(brought(days[d]), A_DAY - had));
    purse.days[d] = { play: had + got };
    purse.coins += got;
  }
  for (const c of Array.isArray(said.cups) ? said.cups.slice(0, CUPS.length) : []) {
    if (!Number.isInteger(c) || !(c in CUPS) || purse.cups.includes(c)) continue;
    purse.cups.push(c);
    purse.coins += CUPS[c];
  }
  for (const what of Array.isArray(said.buys) ? said.buys.slice(0, 50) : []) {
    if (typeof what !== "string" || !Object.hasOwn(PRICES, what) || Object.hasOwn(purse.bought, what) || purse.coins < PRICES[what]) continue;
    purse.bought[what] = true;
    purse.coins -= PRICES[what];
  }
  purse.told = true;
  purse.batches = [...purse.batches, batch].slice(-50);
  for (const d of Object.keys(purse.days)) if (d < day(now - (BACK_DAYS + 2) * 86_400_000)) delete purse.days[d];
  return true;
}
