// Copyright (c) 2026 Bida Sim fork authors.
//
// worker.mjs: the relay two friends play through. A Cloudflare Worker with one Durable
// Object for each room. It hands out the room code, seats two players and passes what one
// says on to the other. It knows nothing of the game and keeps nothing of it: the two games
// referee themselves (game/scripts/online.gd).
//
//   /new          open a room            → {"t":"room","code","seat":0,"key","peer":false}
//   /new/plain    the same for a table in the plain hall, which needs no pack (packs.gd). Nobody gets in before it is in the hall
//   /join/12345   take the other seat    → the same with seat 1, or {"t":"no","why"}
//   header X-Bida-Key: a player who was cut off comes back to their own seat
//   /hall/10      the tables of the open halls, for that version of the game, and every change from then on:
//                 {"t":"hall","first":true,"more":true,"size":{"plain":50,"club":24},"tables":[...]}, see Lobby
//   /list/9       the open rooms, for the game as it was before the halls
//   /rank/12      look for a ranked match: rank.mjs. Its room is one of these too, with both seats already given away
//   /report       a player reports another (POST)
//   /switches     what is open at the moment: switches.mjs
//   /now          all there is to look at, for dashboard.mjs: {"at","switches","tables","watching","seeking","peaks","reports","disputes"}
//   /now, /reports, /disputes, /ban, /player, /done, /set    for whoever has REPORT_KEY (moderate.mjs asks them): what was reported, ranked
//                 matches the two games did not agree on, keeping somebody out, looking after one player (account.mjs), reports that are dealt with ({"name"}), and the switches
//
// A room is private until its host says {"t":"open", "hall", "table", ...}: then it is a table in a hall
// where anybody may sit down. The host is told which, {"t":"table","hall","n"}: the one asked for, or
// the next free one. While two play there the table stays, with both names and {"t":"score"} as the host
// tells it. The halls are one more Durable Object, the Lobby.
//
// The name a player gives (in "open" and "hello") is not taken on trust: who is signed in sends their token with
// /new and /join and is shown with the name that is theirs (account.mjs), anybody else with four digits
// behind it, "teo99#4821", whatever their game says.
//
// The relay itself says: room, no, peer, table. Everything else is the players'.

// /login and /me are the accounts: account.mjs.
import { accounts, ban, named, notified, player } from "./account.mjs";
export { Account, Login, Nick } from "./account.mjs";
import { begun, comes, goes, hear, judge, ladder, next, ofAccount, once, seek, settle, told } from "./rank.mjs";
export { Ladder } from "./rank.mjs";
import { rankOpen, set, shown, switches } from "./switches.mjs";

const EMPTY_MS = 120_000;     // a room both have left is kept this long
const LONGEST = 16_384;       // characters in one message
const NO_ROOM = "no-room", FULL = "full";
const LISTED_MS = 15 * 60_000;       // the host says it again every five minutes
const REPORT_MS = 90 * 86_400_000;   // as the privacy policy has it
const PEAKS = 30;                    // days of which it is known how many were here
const REPORTS = 1000;                // no more than this are kept
// the halls: so many tables, and so many more as soon as fewer than `spare` are free
const HALLS = { plain: { size: 50, more: 50, spare: 6 }, club: { size: 24, more: 12, spare: 6 } };
const MOST_TABLES = 1000;            // in one hall
const AT_ONCE = 60;                  // tables in one message: the game takes none over 16 KB
const WATCHERS = 3000;
// what only the relay says to a player
const RELAYS = ["room", "peer", "no", "table", "wait", "match", "rank"];
const OURS = new RegExp(`"t"\\s*:\\s*"(${RELAYS.join("|")})"`);

const digits = () => String(10_000 + (crypto.getRandomValues(new Uint32Array(1))[0] % 90_000));
const lobby = (env, how, body) => env.LOBBY.get(env.LOBBY.idFromName("lobby")).fetch(new Request(`https://lobby/${how}`, body === undefined ? {} : { method: "POST", body: JSON.stringify(body) }));
const text = (v, most) => (typeof v === "string" ? v.slice(0, most) : "");
const whole = (v) => (Number.isInteger(v) && v >= 0 && v < 1000 ? v : 0);
/// What a guest calls themselves, in the letters a name may have.
const plain = (v) => text(v, 64).normalize("NFD").toLowerCase().replaceAll("đ", "d").replace(/[^a-z0-9]/g, "").slice(0, 16);
const four = (v) => String([...v].reduce((h, c) => Math.imul(h ^ c.charCodeAt(0), 16_777_619) >>> 0, 2_166_136_261) % 10_000).padStart(4, "0");
const secret = () => [...crypto.getRandomValues(new Uint8Array(16))].map((b) => b.toString(16).padStart(2, "0")).join("");

export default {
  async fetch(request, env) {
    const [what, code] = new URL(request.url).pathname.split("/").filter(Boolean);
    if ((request.headers.get("Upgrade") ?? "").toLowerCase() !== "websocket") {
      if (what === "login" || what === "me") return accounts(request, env);
      if (what === "apple" && code === "notify" && request.method === "POST") return notified(request, env).catch(() => new Response("later\n", { status: 503 }));
      if (what === "list" && /^\d{1,4}$/.test(code ?? "")) return lobby(env, `list/${code}`);
      if (what === "report" && request.method === "POST") return (await often(env.KNOCKS, request)) ? new Response("later\n", { status: 429 }) : report(request, env);
      if (what === "switches") return shown(env);
      // (counted before the key is looked at, right or wrong: else who guesses would still be told of the right one)
      const keyed = ["now", "set", "ban", "player", "done", "reports", "disputes"].includes(what) && Boolean(env.REPORT_KEY) && Boolean(request.headers.get("X-Bida-Key"));
      if (keyed && (await often(env.KEYS, request))) return new Response("later\n", { status: 429 });
      const mine = keyed && request.headers.get("X-Bida-Key") === env.REPORT_KEY;
      if (what === "now" && mine) return look(env);
      if (what === "ban" && request.method === "POST" && mine) return ban(request, env);
      if (what === "player" && request.method === "POST" && mine) return player(request, env);
      if (what === "done" && request.method === "POST" && mine) {
        const said = await request.json().catch(() => null);
        return typeof said?.name === "string" ? lobby(env, "done", { name: text(said.name, 24) }) : new Response("no\n", { status: 400 });
      }
      if (what === "set" && request.method === "POST" && mine) {
        const answer = await set(request, env);
        if (!rankOpen(await switches(env))) await ladder(env).fetch(new Request("https://ladder/shut"));
        return answer;
      }
      if (what === "reports" && mine) return lobby(env, "reports");
      if (what === "disputes" && mine) return ladder(env).fetch(new Request("https://ladder/disputes"));
      return new Response("Bida relay\n");
    }
    const shutNow = async () => (await switches(env)).online === false;
    if (what === "hall" && /^\d{1,4}$/.test(code ?? "")) {
      if (await often(env.DOORS, request)) return new Response("later\n", { status: 429 });
      if (await shutNow()) return new Response("shut\n", { status: 503 });
      return env.LOBBY.get(env.LOBBY.idFromName("lobby")).fetch(new Request(`https://lobby/hall/${code}`, request));
    }
    const ask = async (room, how) => env.ROOM.get(env.ROOM.idFromName(room)).fetch(new Request(`https://room/${how}/${room}/${who.name || "-"}/${who.id}`, request));
    let who = { name: "", id: "" };       // (letters and digits only)
    if (what === "rank" && /^\d{1,4}$/.test(code ?? "")) {
      if (await often(env.DOORS, request)) return new Response("later\n", { status: 429 });
      return seek(request, env, (await named(request, env)).id, code);
    }
    if (env.GUESTS === "0" && !who.id && (what === "new" || what === "join") && !(who = await named(request, env)).id) return once({ t: "no", why: "sign-in" });
    const may = () => ofAccount(env, who.id, "may");
    const spent = async () => who.id !== "" && (await switches(env)).free > 0 && !(await may()).ok;
    if (what === "join" && /^\d{5}$/.test(code ?? "")) {
      // (so that nobody goes through all the codes; who comes back to their seat has a key)
      if (!request.headers.get("X-Bida-Key") && (await often(env.DOORS, request))) return new Response("later\n", { status: 429 });
      who = await named(request, env);
      if (!request.headers.get("X-Bida-Key") && (await shutNow())) return once({ t: "no", why: "shut" });
      if (!request.headers.get("X-Bida-Key") && who.barred) return once({ t: "no", why: "barred", until: who.barred });
      if (!request.headers.get("X-Bida-Key") && (await spent())) return once({ t: "no", why: "day" });
      return ask(code, "join");
    }
    if (what === "new") {
      who = await named(request, env);
      if (await shutNow()) return once({ t: "no", why: "shut" });
      if (who.barred) return once({ t: "no", why: "barred", until: who.barred });
      if (await spent()) return once({ t: "no", why: "day" });
      if (code !== "plain" && (await switches(env)).shop && !(who.id && (await may()).pack)) return once({ t: "no", why: "pack" });
      for (let i = 0; i < 8; i++) {
        const answer = await ask(digits(), code === "plain" ? "plain" : "new");
        if (answer.status !== 409) return answer;   // 409: somebody plays there
      }
    }
    return new Response("not here\n", { status: 404 });
  },
};

/// More than `limit` (wrangler.toml) from one address.
export async function often(limit, request) {
  return limit ? !(await limit.limit({ key: request.headers.get("CF-Connecting-IP") ?? "" })).success : false;
}

/// Everything at once: looked at often, and each question counts on the free plan.
async function look(env) {
  const of = async (answer) => (await answer).json(), at = (how) => ladder(env).fetch(new Request(`https://ladder/${how}`));
  const [halls, reports, disputes, { n }, all] = await Promise.all([of(lobby(env, "now")), of(lobby(env, "reports")), of(at("disputes")), of(at("seeking")), switches(env)]);
  return json({ at: Date.now(), switches: all, ...halls, seeking: n, reports, disputes: disputes.map(({ at, names, said }) => ({ at, names, said })) });
}

async function report(request, env) {
  const said = await request.text();
  let r;
  try {
    r = said.length <= 1000 ? JSON.parse(said) : null;
  } catch {}
  if (!r || typeof r !== "object") return new Response("no\n", { status: 400 });
  return lobby(env, "report", { who: text(r.who, 32), name: text(r.name, 24), why: text(r.why, 16), by: text(r.by, 32) });
}

export class Room {
  constructor(ctx, env) {
    this.ctx = ctx;
    this.env = env;
    // answered without waking the room, which is what the free plan counts
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  async fetch(request) {
    const [how, code, as = "-", id = ""] = new URL(request.url).pathname.split("/").filter(Boolean);
    const who = as === "-" ? "" : as;
    const room = (await this.ctx.storage.get("room")) ?? null;
    if (how === "new" || how === "plain") {
      if (room) return new Response("taken\n", { status: 409 });
      return this.seat({ code, keys: [secret(), null], ...(how === "plain" ? { plain: true } : {}) }, 0, who, id);
    }
    if (how === "rank") {                  // (only the Ladder asks this)
      if (room) return new Response("taken\n", { status: 409 });
      const { keys, match } = await request.json();
      const made = { code, keys, rank: begun(match, Date.now()) };
      await this.ctx.storage.put("room", made);
      await this.ctx.storage.setAlarm(next(made.rank));
      return new Response("{}");
    }
    if (how === "drop") {
      if (room?.rank?.id === as) await this.ctx.storage.deleteAll();
      return new Response("{}");
    }
    if (!room) return this.refuse(NO_ROOM);
    const key = request.headers.get("X-Bida-Key");
    if (key) {
      const seat = room.keys.indexOf(key);
      return seat < 0 ? this.refuse(FULL) : this.seat(room, seat, room.rank ? room.rank.names[seat] : who, id);
    }
    if (room.plain && !room.open) return this.refuse(NO_ROOM);
    if (room.keys[1]) return this.refuse(FULL);
    room.keys[1] = secret();
    return this.seat(room, 1, who, id);
  }

  async seat(room, seat, who, id) {
    if (room.rank?.over) return this.refuse(NO_ROOM);
    if (!room.rank) await this.ctx.storage.put("room", room);
    const [client, server] = Object.values(new WebSocketPair());
    const before = this.at(seat);
    this.ctx.acceptWebSocket(server, [String(seat), `who:${who}`, `four:${four(room.keys[seat])}`, `id:${id}`, ...(room.rank ? ["rank"] : [])]);
    for (const old of before) shut(old, 4001, "came back");
    const others = this.at(1 - seat);
    say(server, { t: "room", code: room.code, seat, key: room.keys[seat], peer: others.length > 0, open: room.open === true, ...(room.rank ? { rank: told(room.rank) } : {}) });
    for (const o of others) say(o, { t: "peer", on: true });
    await this.match((k, now) => comes(k, seat, now));
    await this.show(room);
    return new Response(null, { status: 101, webSocket: client });
  }

  // (a refused handshake would not tell the game why)
  refuse(why) {
    const [client, server] = Object.values(new WebSocketPair());
    server.accept();
    say(server, { t: "no", why });
    setTimeout(() => shut(server, 4004, why), 3000);   // (at once, and the game would lose the message; it hangs up itself)
    return new Response(null, { status: 101, webSocket: client });
  }

  at(seat) {
    return this.ctx.getWebSockets(String(seat)).filter((s) => s.readyState === 1);
  }

  async webSocketMessage(ws, message) {
    if (typeof message !== "string" || message.length > LONGEST) return shut(ws, 1009, "too long");
    const seat = Number(this.ctx.getTags(ws)[0]);
    // (looked into only when there may be a name in it, however that is written, or it is meant for the hall)
    let m = null;
    if (/name|\\|"t":"score"|"t":"state"/.test(message) || OURS.test(message) || (this.ctx.getTags(ws).includes("rank") && /"t":"(bye|dispute|shot)"/.test(message))) {
      try {
        m = JSON.parse(message);
      } catch {}
      if (!m || typeof m !== "object") return;
      if (RELAYS.includes(m.t)) return;              // (nobody speaks for the relay)
      if ("name" in m) m.name = this.name(ws, m);
      message = JSON.stringify(m);
    }
    for (const o of this.at(1 - seat)) o.send(message);
    if (m && this.ctx.getTags(ws).includes("rank")) await this.referee(seat, m);
    else if (m) {          // (one after the other: two that come together must not both find the rack uncounted)
      this.heard = (this.heard ?? Promise.resolve()).catch(() => {}).then(() => this.listen(seat, m));
      await this.heard;
    }
  }

  /// The player's own name, or what a guest calls themselves with four digits behind it.
  name(ws, m) {
    const tag = (k) => this.ctx.getTags(ws).find((t) => t.startsWith(k))?.slice(k.length) ?? "";
    const says = plain(m.name);
    return tag("who:") || (says && `${says}#${text(m.id, 32) ? four(text(m.id, 32)) : tag("four:")}`);
  }

  /// What the players say that the hall shows: where the host sits, the guest's name, the score.
  async listen(seat, m) {
    const room = await this.ctx.storage.get("room");
    if (!room) return;
    if (m.t === "state") return this.played(m, room);
    if (m.t === "open" && seat === 0) {
      if (room.plain && (m.hall === "club" || m.game !== "nine")) return;
      room.open = true;
      room.card = { ...room.card, v: whole(m.v), id: text(m.id, 32), name: text(m.name, 24), game: text(m.game, 8), race: whole(m.race), secs: whole(m.secs), place: text(m.place, 12), hall: m.hall === "club" || m.game !== "nine" ? "club" : "plain", table: room.card?.table ?? whole(m.table) };
    } else if (m.t === "hello" && seat === 1 && room.card) Object.assign(room.card, { id2: text(m.id, 32), name2: text(m.name, 24) });
    else if (m.t === "score" && seat === 0 && room.card && Array.isArray(m.s)) room.card.s = [whole(m.s[0]), whole(m.s[1])];
    else return;
    await this.ctx.storage.put("room", room);
    await this.show(room);
  }

  /// A match with a friend is one of the day's as soon as a rack of it is done.
  async played(m, room) {
    if (!Array.isArray(m.score)) return;
    const begins = m.score.every((x) => x === 0);
    if (begins === !room.counted) return;
    room.counted = !begins;
    await this.ctx.storage.put("room", room);
    if (begins) return;
    const ids = [0, 1].flatMap((s) => this.at(s).slice(0, 1).map((ws) => this.ctx.getTags(ws).find((t) => t.startsWith("id:"))?.slice(3))).filter(Boolean);
    await Promise.all([...new Set(ids)].map((id) => ofAccount(this.env, id, "played")));
    await lobby(this.env, "played", {});
  }

  // ---- a ranked match: what it is worth is decided by what both say (rank.mjs)
  async referee(seat, m) {
    if (m.t === "shot" || m.t === "state") return this.ctx.storage.put(`last:${m.t}`, { seat, m });   // (to look at when they do not agree)
    if (m.t === "score") return this.match((k, now) => hear(k, seat, m.s, now));
    if (m.t === "bye") return this.match((k, now) => goes(k, seat, now));
    if (m.t === "dispute") return this.match((k) => (k.over ??= { why: "argued", won: -1 }));
  }

  /// Changes the match, one change at a time, and sees to what follows from it.
  match(change) {
    this.line = (this.line ?? Promise.resolve()).catch(() => {}).then(async () => {
      const room = await this.ctx.storage.get("room");
      if (!room?.rank) return;
      const k = room.rank, now = Date.now();
      if (!k.over) {
        change(k, now);
        judge(k, now);
        await this.ctx.storage.put("room", room);
      }
      if (!k.over) return this.ctx.storage.setAlarm(next(k));
      if (k.paid) return;
      await this.ctx.storage.setAlarm(now + 10_000);      // (should an account not answer)
      const says = await settle(this.env, k);
      if (k.over.why === "argued") await ladder(this.env).fetch(new Request("https://ladder/dispute", { method: "POST", body: JSON.stringify({ id: {
        at: now, names: k.names, said: k.said, shot: await this.ctx.storage.get("last:shot"), state: await this.ctx.storage.get("last:state") } }) }));
      if (k.over.won >= 0) await lobby(this.env, "played", {}).catch(() => {});
      k.paid = true;
      await this.ctx.storage.put("room", room);
      await this.ctx.storage.setAlarm(now + EMPTY_MS);
      for (const s of [0, 1]) for (const ws of this.at(s)) say(ws, says[s]);
    });
    return this.line;
  }

  /// Puts this table in the hall as it is now.
  async show(room) {
    if (!room.open || !room.card) return;
    // everybody in the hall hears of it: not as often as somebody may like
    const now = Date.now();
    this.tokens = Math.min(20, (this.tokens ?? 20) + (now - (this.shown ?? now)) / 5000);
    this.shown = now;
    if (this.tokens < 1) return;
    this.tokens -= 1;
    const { n } = await (await lobby(this.env, `put/${room.code}`, { ...room.card, two: room.keys[1] !== null })).json();
    const then = await this.ctx.storage.get("room");      // (somebody may have sat down meanwhile)
    if (!then?.card || then.card.n === n) return;
    then.card.n = n;
    await this.ctx.storage.put("room", then);
    for (const o of this.at(0)) say(o, { t: "table", hall: then.card.hall, n });
  }

  async webSocketClose(ws) {
    await this.gone(ws);
  }

  async webSocketError(ws) {
    await this.gone(ws);
  }

  async gone(ws) {
    const seat = Number(this.ctx.getTags(ws)[0]);
    shut(ws, 1000, "bye");
    if (this.at(seat).some((s) => s !== ws)) return;   // already back
    const others = this.at(1 - seat);
    for (const o of others) say(o, { t: "peer", on: false });
    const room = await this.ctx.storage.get("room");
    if (room?.rank && !room.rank.paid) return this.match((k, now) => (k.away[seat] ||= now));
    if (room?.open && (others.length === 0 || (seat === 0 && !room.keys[1]))) await lobby(this.env, `drop/${room.code}`);
    if (others.length === 0) await this.ctx.storage.setAlarm(Date.now() + EMPTY_MS);
  }

  async alarm() {
    const room = await this.ctx.storage.get("room");
    if (room?.rank && !room.rank.paid) return this.match(() => {});
    if (this.at(0).length + this.at(1).length === 0) await this.ctx.storage.deleteAll();
  }
}

/// The tables of the halls with those who watch them, and what players report about each other.
/// A table: {"hall","n","game","race","secs","place","id","name"}, and "code" while one may sit down,
/// else "id2","name2","s". One that is empty again: {"hall","n"}.
export class Lobby {
  constructor(ctx) {
    this.ctx = ctx;
    this.kept = ctx.storage;
    this.rooms = null;     // code → what is kept of it
    this.peak = null;      // today: {day, most: for each hour}
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  async load() {
    if (this.rooms) return;
    const all = await this.kept.list({ prefix: "room:" });
    this.rooms ??= new Map([...all].map(([key, r]) => [key.slice(5), r]));
  }

  of(v, hall) {
    return [...this.rooms.values()].filter((r) => r.v === v && r.hall === hall);
  }

  size(v, hall) {
    const { size, more, spare } = HALLS[hall], here = this.of(v, hall), last = Math.max(0, ...here.map((r) => r.n));
    let n = size;
    while (n < MOST_TABLES && (n < last || n - here.length < spare)) n += more;
    return Math.min(n, MOST_TABLES);
  }

  /// The table asked for, or the first free one; 0: there is none.
  free(v, hall, wanted) {
    const taken = new Set(this.of(v, hall).map((r) => r.n)), size = this.size(v, hall);
    if (wanted > 0 && wanted <= size && !taken.has(wanted)) return wanted;
    for (let n = 1; n <= size; n++) if (!taken.has(n)) return n;
    return 0;
  }

  told(code, r) {
    const card = { hall: r.hall, n: r.n, game: r.game, race: r.race, secs: r.secs, place: r.place ?? "", id: r.id, name: r.name };
    return r.two ? { ...card, id2: r.id2 ?? "", name2: r.name2 ?? "", s: r.s ?? [0, 0] } : { ...card, code };
  }

  sizes(v) {
    return Object.fromEntries(Object.keys(HALLS).map((h) => [h, this.size(v, h)]));
  }

  news(v, tables) {
    const what = { t: "hall", size: this.sizes(v), tables };
    for (const ws of this.ctx.getWebSockets(`v${v}`)) if (ws.readyState === 1) say(ws, what);
  }

  async drop(code) {
    const r = this.rooms.get(code);
    if (!r) return;
    this.rooms.delete(code);
    await this.kept.delete(`room:${code}`);
    if (r.n > 0) this.news(r.v, [{ hall: r.hall, n: r.n }]);
  }

  /// Those whose host has not been heard of for too long.
  async sweep(now) {
    for (const [code, r] of [...this.rooms]) if (now - r.at > LISTED_MS) await this.drop(code);
  }

  async put(code, { table, n: _, ...card }, now) {
    await this.sweep(now);
    const old = this.rooms.get(code);
    const stays = old && old.hall === card.hall && old.v === card.v && old.n > 0;
    if (old && !stays) await this.drop(code);
    const r = { ...card, n: stays ? old.n : this.free(card.v, card.hall, table), at: now };
    this.rooms.set(code, r);
    await this.kept.put(`room:${code}`, r);
    if (r.n > 0) this.news(r.v, [this.told(code, r)]);
    return r.n;
  }

  watching() {
    return this.ctx.getWebSockets().filter((ws) => ws.readyState === 1).length;
  }

  /// The most who were in the halls at once, hour by hour, in Vietnam: when is there anybody to play with?
  async count(now) {
    const d = new Date(now + 7 * 3_600_000), day = d.toISOString().slice(0, 10), h = d.getUTCHours();
    const n = this.watching() + [...this.rooms.values()].reduce((sum, r) => sum + (r.two ? 2 : 1), 0);
    if (this.peak?.day !== day) {
      const most = (await this.kept.get(`peak:${day}`)) ?? Array(24).fill(0);
      if (this.peak?.day !== day) this.peak = { day, most };
      const old = [...(await this.kept.list({ prefix: "peak:" })).keys()].slice(0, -PEAKS);
      for (const key of old) await this.kept.delete(key);
    }
    if (n <= this.peak.most[h]) return;
    this.peak.most[h] = n;
    await this.kept.put(`peak:${day}`, this.peak.most);
  }

  /// How many came for the first time and how many matches there were, day by day. Numbers, nobody's name.
  async tally(what, now) {
    const key = `day:${new Date(now + 7 * 3_600_000).toISOString().slice(0, 10)}`;
    const d = (await this.kept.get(key)) ?? { joined: 0, played: 0 };
    await this.kept.put(key, { ...d, [what]: d[what] + 1 });
    for (const old of [...(await this.kept.list({ prefix: "day:" })).keys()].slice(0, -PEAKS)) await this.kept.delete(old);
  }

  watch(v) {
    const [client, server] = Object.values(new WebSocketPair());
    if (this.ctx.getWebSockets(`v${v}`).length >= WATCHERS) return new Response("full\n", { status: 503 });
    this.ctx.acceptWebSocket(server, [`v${v}`]);
    const all = [...this.rooms].filter(([, r]) => r.v === v && r.n > 0).map(([code, r]) => this.told(code, r));
    for (let i = 0; i === 0 || i < all.length; i += AT_ONCE) say(server, { t: "hall", first: i === 0, more: i + AT_ONCE < all.length, size: this.sizes(v), tables: all.slice(i, i + AT_ONCE) });
    return new Response(null, { status: 101, webSocket: client });
  }

  // (who watches has nothing to say)
  webSocketMessage(ws) {
    shut(ws, 1008, "only look");
  }

  webSocketClose(ws) {
    shut(ws, 1000, "bye");
  }

  webSocketError(ws) {
    shut(ws, 1011, "bye");
  }

  async fetch(request) {
    const [how, which] = new URL(request.url).pathname.split("/").filter(Boolean);
    const now = Date.now();
    await this.load();
    if (how === "put") {
      const n = await this.put(which, await request.json(), now);
      await this.count(now);
      return json({ n });
    }
    if (how === "now") {
      await this.sweep(now);
      const tables = [...this.rooms.values()].filter((r) => r.n > 0).map(({ v, hall, n, game, race, secs, place = "", name, two, name2 = "", s = [0, 0] }) => ({ v, hall, n, game, race, secs, place, name, ...(two ? { name2, s } : {}) }));
      const peaks = Object.fromEntries([...(await this.kept.list({ prefix: "peak:" }))].map(([key, most]) => [key.slice(5), most]));
      const days = Object.fromEntries([...(await this.kept.list({ prefix: "day:" }))].map(([key, d]) => [key.slice(4), d]));
      const barred = [...(await this.kept.list({ prefix: "barred:" }))].map(([key, until]) => ({ name: key.slice(7), until }));
      for (const b of barred) if (b.until <= now) await this.kept.delete(`barred:${b.name}`);
      return json({ tables, watching: this.watching(), peaks, days, barred: barred.filter((b) => b.until > now) });
    }
    if (how === "joined" || how === "played") await this.tally(how, now);
    if (how === "barred") {                // (account.mjs keeps who is; this is to look at)
      const { name, until } = await request.json();
      if (until > now) await this.kept.put(`barred:${name}`, until);
      else await this.kept.delete(`barred:${name}`);
    }
    if (how === "done") {
      const { name } = await request.json();
      for (const [key, r] of await this.kept.list({ prefix: "report:" })) if (r.name === name) await this.kept.delete(key);
      return json({});
    }
    if (how === "drop") await this.drop(which);
    if (how === "switches") return json((await this.kept.get("switches")) ?? {});
    if (how === "switch") {
      const all = { ...(await this.kept.get("switches")), ...(await request.json()) };
      await this.kept.put("switches", all);
      return json(all);
    }
    if (how === "hall") {
      await this.sweep(now);
      const answer = this.watch(Number(which));
      await this.count(now);
      return answer;
    }
    if (how === "list") {
      await this.sweep(now);
      const open = [...this.rooms].filter(([, r]) => r.v === Number(which) && !r.two).sort(([, a], [, b]) => b.at - a.at).slice(0, 50);
      return json(open.map(([code, r]) => ({ code, id: r.id, name: r.name, game: r.game, race: r.race, secs: r.secs })));
    }
    if (how === "report" || how === "reports") {
      const all = await this.kept.list({ prefix: "report:" });
      for (const [key, r] of all) {
        if (now - r.at > REPORT_MS) {
          all.delete(key);
          await this.kept.delete(key);
        }
      }
      if (how === "reports") return json([...all.values()].map((r) => ({ ...r, at: new Date(r.at).toISOString() })));
      if (all.size < REPORTS) await this.kept.put(`report:${now}:${secret()}`, { ...(await request.json()), at: now });
    }
    return new Response("ok\n");
  }
}

function json(what) {
  return new Response(JSON.stringify(what), { headers: { "Content-Type": "application/json", "Cache-Control": "no-store" } });
}

function say(ws, what) {
  try {
    ws.send(JSON.stringify(what));
  } catch {}   // it has just gone; its close comes next
}

function shut(ws, code, why) {
  try {
    ws.close(code, why);
  } catch {}
}
