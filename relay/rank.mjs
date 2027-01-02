// Copyright (c) 2026 Bida Sim fork authors.
//
// rank.mjs: ranked play. Who meets whom (the Ladder, one Durable Object for all who are looking), what a
// match is worth, and how many matches a day is free. The points are kept with the account (account.mjs);
// the match itself is played in a Room like any other (worker.mjs), which has both games say how it stands.
//
//   /rank/12  (WebSocket, "Authorization: Bearer ...")   look for a match, for that version of the game
//       {"t":"wait","n"}              so many are looking, this one included
//       {"t":"match","code","key"}    go to /join/<code> with the key; also for one who comes back to a match
//       {"t":"no","why"}              sign-in, name, day (no free match left), locked ("until"), barred ("until"), busy (again elsewhere),
//                                 closed (ranked is not open now), old (this game must be updated)
//   POST /me/rank                     {"points","placed","games","wins","left","limit","until","season","ends","last"}
//   POST /me/top                      {"top":[{"name","points","games","wins"}],"me"}: the best of this season, and one's own place among them, 0: none
//
// The points: 100 to a step, four steps to a tier. The first PLACING matches move them far.
// A season is a quarter of a year. With a new one everybody goes half way back to where they began and is placed anew.

import { rankOpen, switches } from "./switches.mjs";

const PLACING = 5;
export const START = 800;
export const RULES = { race: 3, secs: 30, exts: 1 };
const DAY_MS = 86_400_000;
const WIDTH = 200, WIDER = 20;           // how far apart two may be, and so much more for each second of waiting
const ANYBODY_MS = 60_000;
const LOOK_MS = 3000;
const MEET = 5;                          // the same two in a day
const LOCKS = [0, 0, 5, 30, 120];        // minutes, by how often one has walked out within a day
const DISPUTES = 3;                      // within a week: locked for a day
const LONGEST_MS = 3 * 3_600_000;        // no match is longer
const SEEKERS = 3000, KEPT = 200;
const SHOWN = 100, LISTED = 300;         // of the best (more are kept than shown: some will fall)

const say = (ws, what) => {
  try {
    ws.send(JSON.stringify(what));
  } catch {}
};
const secret = () => [...crypto.getRandomValues(new Uint8Array(16))].map((b) => b.toString(16).padStart(2, "0")).join("");
const today = (now) => new Date(now + 7 * 3_600_000).toISOString().slice(0, 10);   // (the day begins at midnight in Vietnam)
const json = (what) => new Response(JSON.stringify(what), { headers: { "Content-Type": "application/json", "Cache-Control": "no-store" } });
const post = async (stub, how, body = {}) => (await stub.fetch(new Request(`https://do/${how}`, { method: "POST", body: JSON.stringify(body) }))).json();
const account = (env, id) => env.ACCOUNT.get(env.ACCOUNT.idFromName(id));
export const ladder = (env) => env.LADDER.get(env.LADDER.idFromName("ladder"));
export const ofAccount = (env, id, how, body) => post(account(env, id), how, body);

// ---- the seasons ------------------------------------------------------------------------
/// "2027-1": the first quarter of that year, as it is in Vietnam.
export function season(now) {
  const d = new Date(now + 7 * 3_600_000);
  return `${d.getUTCFullYear()}-${Math.floor(d.getUTCMonth() / 3) + 1}`;
}

/// When it is over.
export function ends(now) {
  const d = new Date(now + 7 * 3_600_000);
  return Date.UTC(d.getUTCFullYear(), Math.floor(d.getUTCMonth() / 3) * 3 + 3) - 7 * 3_600_000;
}

/// What an account holds, as it is in the season of `now`.
export function inSeason(r, now) {
  const s = season(now);
  if (r.season === s) return r;
  if (!r.season) return { ...r, season: s };
  const last = r.games >= PLACING ? { season: r.season, points: r.points } : r.past;
  return { ...r, season: s, past: last, points: r.games > 0 ? Math.round((r.points + START) / 2) : r.points, games: 0, wins: 0 };
}

// ---- what a match is worth ------------------------------------------------------------
/// The points after a match against somebody with `theirs`.
export function after({ points, games }, theirs, won) {
  const expected = 1 / (1 + 10 ** ((theirs - points) / 1000));
  const most = games < PLACING ? 200 : 50;
  let change = most * ((won ? 1 : 0) - expected);
  if (!won && points < 1200 && games >= PLACING) change *= 0.8;       // (below gold it is a little easier to rise than to fall)
  change = won ? Math.max(1, Math.round(change)) : Math.min(-1, Math.round(change));
  return Math.max(0, points + change);
}

// ---- kept with the account: these run inside it ------------------------------------------
const fresh = () => ({ points: START, games: 0, wins: 0, left: [], argued: [], met: [], last: [], match: null, days: {}, season: "", past: null });

const until = (r, now) => {
  const left = r.left.filter((t) => now - t < DAY_MS), argued = r.argued.filter((t) => now - t < 7 * DAY_MS);
  return Math.max(left.length ? left.at(-1) + LOCKS[Math.min(left.length, LOCKS.length - 1)] * 60_000 : 0, argued.length >= DISPUTES ? argued.at(-1) + DAY_MS : 0);
};
const free = (r, pack, most, now) => (pack || most === 0 ? -1 : Math.max(0, most - (r.days[today(now)] ?? 0)));   // -1: as many as one likes

/// What the account knows of ranked play. null: not one of its questions.
export async function inAccount(kept, env, how, said, now) {
  const most = (await switches(env)).free;      // (0: no limit. Before anything is read here: others may come in between)
  const r = inSeason({ ...fresh(), ...(await kept.get("rank")) }, now);
  const left = free(r, (await kept.get("pack")) ?? "", most, now), lock = until(r, now);
  if (r.match && now - r.match.at > LONGEST_MS + 600_000) r.match = null;
  switch (how) {
    case "rank":
      return { points: r.points, placed: Math.min(r.games, PLACING), placing: PLACING, games: r.games, wins: r.wins, left, limit: most, until: lock > now ? lock : 0,
        season: r.season, ends: ends(now), last: r.past };
    case "seek": {
      const name = (await kept.get("name")) ?? "";
      if (r.match) return { match: { code: r.match.code, key: r.match.key } };
      if (((await kept.get("barred")) ?? 0) > now) return { why: "barred", until: await kept.get("barred") };
      if (!name) return { why: "name" };
      if (lock > now) return { why: "locked", until: lock };
      return left === 0 ? { why: "day" } : { name, points: r.points, games: r.games };
    }
    case "may":                            // a match with a friend
      return { ok: left !== 0, pack: (await kept.get("pack")) ?? "" };
    case "played":
      count(r, now);
      break;
    case "begin":                          // (two devices may be looking at once)
      if (r.match) return { ok: false, why: "busy" };
      if (r.met.filter((m) => m.who === said.rival && m.day === today(now)).length >= MEET) return { ok: false, why: "met" };
      r.match = { id: said.id, code: said.code, key: said.key, at: now };
      break;
    case "anew":                           // (a match they are in is played to its end, and counts)
      await kept.put("rank", { ...fresh(), season: r.season, match: r.match, met: r.met, days: r.days, last: r.last });
      return { ok: true };
    case "release":
      if (r.match?.id === said.id) r.match = null;
      break;
    case "settle": {                       // (told again when the room did not hear the answer)
      const told = r.last.find((m) => m.id === said.id);
      if (told) return told.says;
      if (!(await kept.get("sessions"))) return {};       // (deleted meanwhile)
      const before = r.points;
      if (said.won !== null) {
        r.points = after(r, said.theirs, said.won);
        r.games += 1;
        r.wins += said.won ? 1 : 0;
        r.met = [...r.met.filter((m) => m.day === today(now)), { who: said.rival, day: today(now) }].slice(-100);
      }
      if (said.counts) count(r, now);
      if (said.left) r.left = [...r.left, now].slice(-10);
      if (said.argued) r.argued = [...r.argued, now].slice(-10);
      if (r.match?.id === said.id) r.match = null;
      const says = { before, points: r.points, placed: Math.min(r.games, PLACING), placing: PLACING, left: free(r, (await kept.get("pack")) ?? "", most, now) };
      if (r.games >= PLACING) says.stand = { season: r.season, name: (await kept.get("name")) ?? "", points: r.points, games: r.games, wins: r.wins };
      r.last = [...r.last, { id: said.id, says }].slice(-5);
      await kept.put("rank", r);
      return says;
    }
    default:
      return null;
  }
  await kept.put("rank", r);
  return { ok: true };
}

function count(r, now) {
  const d = today(now);
  r.days = { [d]: (r.days[d] ?? 0) + 1 };
}

// ---- the match, inside its room -------------------------------------------------------------
const AWAY_MS = 60_000, COME_MS = 30_000, ARGUE_MS = 30_000, TOGETHER_MS = 5000;
const RESULT = ([a, b]) => (a === RULES.race && b < RULES.race ? 0 : b === RULES.race && a < RULES.race ? 1 : -1);

/// What the players are told of it: the rules, and the points of both, -1 while somebody is being placed.
export const told = (k) => ({ ...RULES, points: k.points.map((p, i) => (k.games[i] < PLACING ? -1 : p)) });

/// What a room keeps of a ranked match.
export const begun = (m, now) => ({ ...m, said: [[0, 0], [0, 0]], sat: [false, false], away: [0, 0], at: now, argue: 0, over: null, paid: false });

/// A player says how it stands.
export function hear(k, seat, s, now) {
  if (k.over || !Array.isArray(s) || s.length !== 2 || !s.every((x) => Number.isInteger(x) && x >= 0 && x <= RULES.race) || (s[0] === RULES.race && s[1] === RULES.race)) return;
  k.said[seat] = [s[0], s[1]];
  const same = k.said[0].join() === k.said[1].join();
  if (same) k.argue = 0;
  if (same && RESULT(s) >= 0) k.over = { why: "played", won: RESULT(s) };
  else if (!same && !k.argue && k.said.some((x) => RESULT(x) >= 0)) k.argue = now + ARGUE_MS;   // (the other may be a moment behind)
}

/// Since when a player is away from a match that is not over for them; 0: they are here, or have said how it ended.
const gone = (k, seat) => (RESULT(k.said[seat]) < 0 ? k.away[seat] : 0);

export function comes(k, seat, now) {
  k.sat[seat] = true;
  k.away[seat] = 0;
  if (k.argue) k.argue = now + ARGUE_MS;        // (time to say what they missed)
}

/// Whoever goes while the other is there has lost, unless they have said how it ended; if the other was gone
/// first, that is looked at in its time.
export function goes(k, seat, now) {
  if (k.over || RESULT(k.said[seat]) >= 0) return;
  if (k.sat[1 - seat] && !k.away[1 - seat]) k.over = { why: "left", won: 1 - seat };
  else k.away[seat] ||= now;
}

/// Time has passed.
export function judge(k, now) {
  if (k.over) return;
  if (!k.sat[0] || !k.sat[1]) {
    if (now >= k.at + COME_MS) k.over = { why: "absent", won: k.sat[0] ? 0 : k.sat[1] ? 1 : -1 };   // (who came has won)
    return;
  }
  const a = gone(k, 0), b = gone(k, 1), first = a && b ? Math.min(a, b) : a || b;
  if (first && now >= first + AWAY_MS) {
    // both at once: that was the network or this server
    k.over = a && b && Math.abs(a - b) <= TOGETHER_MS ? { why: "cut", won: -1 } : { why: "left", won: first === a ? 1 : 0 };
  } else if (k.argue && now >= k.argue && !first) k.over = { why: "argued", won: -1 };
  else if (now >= k.at + LONGEST_MS) k.over = { why: "long", won: -1 };
}

/// When to look again.
export function next(k) {
  if (!k.sat[0] || !k.sat[1]) return k.at + COME_MS;
  const away = [gone(k, 0), gone(k, 1)].filter(Boolean);
  return Math.min(k.at + LONGEST_MS, ...away.map((t) => t + AWAY_MS), ...(k.argue && !away.length ? [k.argue] : []));
}

/// Tells both accounts, and gives back what to tell the players.
export async function settle(env, k) {
  const { why, won } = k.over, racks = Math.max(...k.said.map(([a, b]) => a + b));
  const stands = [];
  const says = await Promise.all([0, 1].map(async (seat) => {
    const left = why === "left" && won !== seat || why === "absent" && !k.sat[seat];
    const { stand, ...got } = await ofAccount(env, k.who[seat], "settle", { id: k.id, rival: k.who[1 - seat], theirs: k.points[1 - seat], won: won < 0 ? null : won === seat,
      counts: won >= 0 && (racks > 0 || left), left, argued: why === "argued" });
    if (stand) stands.push({ who: k.who[seat], ...stand });
    return { t: "rank", why, won: won < 0 ? null : won === seat, ...got };
  }));
  // (should this fail, their next match puts it right)
  if (stands.length) await post(ladder(env), "stand", stands).catch(() => {});
  return says;
}

// ---- the best of the season -----------------------------------------------------------------------
/// `all` with these accounts as they stand now, the best first.
export function ranked(all, stands) {
  return [...all.filter((a) => !stands.some((s) => s.who === a.who)), ...stands].sort((a, b) => b.points - a.points || b.wins - a.wins || a.games - b.games).slice(0, LISTED);
}

/// For one player to see. Nobody learns the number of another's account.
export const best = (env, who) => post(ladder(env), "top", { who });
/// `of`: {who}, the number in their token, or {name}.
export const unlist = (env, of) => post(ladder(env), "forget", of);

// ---- who is looking -----------------------------------------------------------------------------
/// Answers /rank/<version>: asks the account first, then sends them to the Ladder.
export async function seek(request, env, who, version) {
  const got = who ? await ofAccount(env, who, "seek") : { why: "sign-in" };
  if (!got.name) return once(got.match ? { t: "match", ...got.match } : { t: "no", ...got });
  const now = await switches(env);
  if (!rankOpen(now)) return once({ t: "no", why: "closed" });
  if (Number(version) < now.oldest) return once({ t: "no", why: "old" });
  return ladder(env).fetch(new Request(`https://ladder/seek/${version}/${who}/${got.name}/${got.points}/${got.games}`, request));
}

/// A socket that says one thing. (A refused handshake would not tell the game why.)
export function once(what) {
  const [client, server] = Object.values(new WebSocketPair());
  server.accept();
  say(server, what);
  setTimeout(() => {
    try {
      server.close(4004, what.why ?? what.t);
    } catch {}
  }, 3000);
  return new Response(null, { status: 101, webSocket: client });
}

export class Ladder {
  constructor(ctx, env) {
    this.ctx = ctx;
    this.env = env;
    this.told = new Set();       // those who have been told, and are about to go
    this.not = new Map();        // two who have met too often today → since when
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  async fetch(request) {
    const [how, version, who, name, points, games] = new URL(request.url).pathname.split("/").filter(Boolean);
    if (how === "dispute") {
      const all = (await this.ctx.storage.get("disputes")) ?? [];
      await this.ctx.storage.put("disputes", [...all, (await request.json()).id].slice(-KEPT));
      return json({});
    }
    if (how === "disputes") return json((await this.ctx.storage.get("disputes")) ?? []);
    if (["stand", "top", "forget"].includes(how)) return json(await this.list(how, await request.json()));
    if (how === "seeking") return json({ n: this.ctx.getWebSockets().filter((ws) => ws.readyState === 1 && !this.told.has(ws)).length });
    if (how === "shut") {          // ranked has been closed: nobody waits for nothing
      for (const ws of this.ctx.getWebSockets()) this.out(ws, { t: "no", why: "closed" });
      return json({});
    }
    const before = this.ctx.getWebSockets(`who:${who}`);
    if (this.ctx.getWebSockets().length - before.length >= SEEKERS) return once({ t: "no", why: "busy" });
    for (const old of before) this.out(old, { t: "no", why: "busy" });
    const [client, server] = Object.values(new WebSocketPair());
    this.ctx.acceptWebSocket(server, [`who:${who}`, `v:${version}`, `name:${name}`, `points:${points}`, `games:${games}`, `since:${Date.now()}`]);
    say(server, { t: "wait", n: this.seekers(version).length });
    await this.look();
    return new Response(null, { status: 101, webSocket: client });
  }

  /// The list of the best: {season, all}. One that is over makes room for the new one.
  async list(how, said) {
    const now = season(Date.now()), kept = (await this.ctx.storage.get("best")) ?? { season: now, all: [] };
    const all = kept.season === now ? kept.all : [];
    if (how === "top") return { top: all.slice(0, SHOWN).map(({ name, points, games, wins }) => ({ name, points, games, wins })), me: all.findIndex((a) => a.who === said.who) + 1 };
    const next = how === "forget" ? all.filter((a) => (said.name ? a.name !== said.name : a.who !== said.who))
      : ranked(all, said.filter((s) => s.season === now).map(({ who, name, points, games, wins }) => ({ who, name, points, games, wins })));
    await this.ctx.storage.put("best", { season: now, all: next });
    return {};
  }

  seekers(version) {
    return this.ctx.getWebSockets(`v:${version}`).filter((s) => s.readyState === 1 && !this.told.has(s)).map((ws) => {
      const of = Object.fromEntries(this.ctx.getTags(ws).map((t) => [t.slice(0, t.indexOf(":")), t.slice(t.indexOf(":") + 1)]));
      return { ws, who: of.who, v: of.v, name: of.name, points: Number(of.points), games: Number(of.games), since: Number(of.since) };
    }).sort((a, b) => a.since - b.since);
  }

  async alarm() {
    await this.look();
  }

  /// Puts together who can be. (Accounts are asked on the way: one look at a time.)
  async look() {
    if (this.looking) return void (this.again = true);
    this.looking = true;
    try {
      do {
        this.again = false;
        const versions = new Set(this.ctx.getWebSockets().flatMap((ws) => this.ctx.getTags(ws).filter((t) => t.startsWith("v:"))));
        for (const v of versions) {
          const tried = new Set();
          for (let two; (two = this.two(this.seekers(v.slice(2)), tried)); ) {
            tried.add(pair(...two));
            await this.together(...two);
          }
        }
      } while (this.again);
    } finally {
      this.looking = false;
    }
    if (this.ctx.getWebSockets().filter((s) => s.readyState === 1 && !this.told.has(s)).length > 1) await this.ctx.storage.setAlarm(Date.now() + LOOK_MS);
  }

  /// Who has waited longest, with the nearest to them.
  two(all, tried, now = Date.now()) {
    for (const a of all) {
      const wide = now - a.since >= ANYBODY_MS ? Infinity : WIDTH + (WIDER * (now - a.since)) / 1000;
      const near = all.filter((b) => b !== a && b.who !== a.who && !tried.has(pair(a, b)) && now - (this.not.get(pair(a, b)) ?? -Infinity) > 600_000 && Math.abs(a.points - b.points) <= wide)
        .sort((b, c) => Math.abs(a.points - b.points) - Math.abs(a.points - c.points))[0];
      if (near) return [a, near];
    }
    return null;
  }

  async together(a, b) {
    const id = secret(), keys = [secret(), secret()], two = [a, b], sure = [];
    let code = "";
    try {
      for (let i = 0; i < 8 && !code; i++) {
        const c = String(10_000 + (crypto.getRandomValues(new Uint32Array(1))[0] % 90_000));
        const got = await this.env.ROOM.get(this.env.ROOM.idFromName(c)).fetch(new Request(`https://room/rank/${c}`, { method: "POST",
          body: JSON.stringify({ keys, match: { id, who: two.map((x) => x.who), names: two.map((x) => x.name), points: two.map((x) => x.points), games: two.map((x) => x.games) } }) }));
        if (got.status === 200) code = c;
      }
      if (!code) return;
      for (const seat of [0, 1]) {
        const got = await ofAccount(this.env, two[seat].who, "begin", { id, code, key: keys[seat], rival: two[1 - seat].who });
        if (got.ok) {
          sure.push(seat);
          continue;
        }
        if (got.why === "met") {
          if (this.not.size > 5000) this.not.clear();
          this.not.set(pair(a, b), Date.now());
        } else this.out(two[seat].ws, { t: "no", why: "busy" });
        break;
      }
    } catch (e) {
      console.log(JSON.stringify({ what: "no match", message: String(e?.message).slice(0, 200) }));
    }
    if (sure.length === 2) {
      two.forEach((x, seat) => this.out(x.ws, { t: "match", code, key: keys[seat] }));
      return;
    }
    for (const seat of sure) await ofAccount(this.env, two[seat].who, "release", { id }).catch(() => {});
    if (code) await this.env.ROOM.get(this.env.ROOM.idFromName(code)).fetch(new Request(`https://room/drop/${code}/${id}`)).catch(() => {});
  }

  /// Said, and out of the line at once. The game hangs up itself: closed here now, it might lose the message.
  out(ws, what) {
    if (this.told.has(ws)) return;
    say(ws, what);
    this.told.add(ws);
    setTimeout(() => {
      try {
        ws.close(4000, what.t);
      } catch {}
    }, 3000);
  }

  webSocketMessage() {}

  webSocketClose(ws) {
    this.told.delete(ws);
    try {
      ws.close(1000, "bye");
    } catch {}
  }

  webSocketError() {}
}

const pair = (a, b) => [a.who, b.who].sort().join("|");
