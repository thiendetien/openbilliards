// Copyright (c) 2026 Bida Sim fork authors.
//
// worker.mjs: the relay two friends play through. A Cloudflare Worker with one Durable
// Object for each room. It hands out the room code, seats two players and passes what one
// says on to the other. It knows nothing of the game and keeps nothing of it: the two games
// referee themselves (game/scripts/online.gd).
//
//   /new          open a room            → {"t":"room","code","seat":0,"key","peer":false}
//   /join/12345   take the other seat    → the same with seat 1, or {"t":"no","why"}
//   header X-Bida-Key: a player who was cut off comes back to their own seat
//   /list/7       the open rooms of that version of the game → [{"code","id","name","game","race","secs"}]
//   /report       a player reports another (POST); /reports shows them to whoever has REPORT_KEY
//
// A room is private until its host says {"t":"open", ...what to put on the list}. It leaves the list
// when somebody sits down, or the host goes. The list is one more Durable Object, the Lobby.
//
// The relay itself says: room, no, peer. Everything else is the players'.

// /login and /me are the accounts: account.mjs.
import { accounts } from "./account.mjs";
export { Account, Login } from "./account.mjs";

const EMPTY_MS = 120_000;     // a room both have left is kept this long
const LONGEST = 16_384;       // characters in one message
const NO_ROOM = "no-room", FULL = "full";
const LISTED_MS = 15 * 60_000;       // the host says it again every five minutes
const REPORT_MS = 90 * 86_400_000;   // as the privacy policy has it
const REPORTS = 1000;                // no more than this are kept

const digits = () => String(10_000 + (crypto.getRandomValues(new Uint32Array(1))[0] % 90_000));
const lobby = (env, how, body) => env.LOBBY.get(env.LOBBY.idFromName("lobby")).fetch(new Request(`https://lobby/${how}`, body === undefined ? {} : { method: "POST", body: JSON.stringify(body) }));
const text = (v, most) => (typeof v === "string" ? v.slice(0, most) : "");
const whole = (v) => (Number.isInteger(v) && v >= 0 && v < 1000 ? v : 0);
const secret = () => [...crypto.getRandomValues(new Uint8Array(16))].map((b) => b.toString(16).padStart(2, "0")).join("");

export default {
  async fetch(request, env) {
    const [what, code] = new URL(request.url).pathname.split("/").filter(Boolean);
    if ((request.headers.get("Upgrade") ?? "").toLowerCase() !== "websocket") {
      if (what === "login" || what === "me") return accounts(request, env);
      if (what === "list" && /^\d{1,4}$/.test(code ?? "")) return lobby(env, `list/${code}`);
      if (what === "report" && request.method === "POST") return (await often(env.KNOCKS, request)) ? new Response("later\n", { status: 429 }) : report(request, env);
      if (what === "reports" && env.REPORT_KEY && request.headers.get("X-Bida-Key") === env.REPORT_KEY) return lobby(env, "reports");
      return new Response("Bida relay\n");
    }
    const ask = (room, how) => env.ROOM.get(env.ROOM.idFromName(room)).fetch(new Request(`https://room/${how}/${room}`, request));
    if (what === "join" && /^\d{5}$/.test(code ?? "")) {
      // (so that nobody goes through all the codes; who comes back to their seat has a key)
      if (!request.headers.get("X-Bida-Key") && (await often(env.DOORS, request))) return new Response("later\n", { status: 429 });
      return ask(code, "join");
    }
    if (what === "new") {
      for (let i = 0; i < 8; i++) {
        const answer = await ask(digits(), "new");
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

async function report(request, env) {
  const said = await request.text();
  let r;
  try {
    r = said.length <= 1000 ? JSON.parse(said) : null;
  } catch {}
  if (!r || typeof r !== "object") return new Response("no\n", { status: 400 });
  return lobby(env, "report", { who: text(r.who, 32), name: text(r.name, 16), why: text(r.why, 16), by: text(r.by, 32) });
}

export class Room {
  constructor(ctx, env) {
    this.ctx = ctx;
    this.env = env;
    // answered without waking the room, which is what the free plan counts
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  async fetch(request) {
    const [how, code] = new URL(request.url).pathname.split("/").filter(Boolean);
    const room = (await this.ctx.storage.get("room")) ?? null;
    if (how === "new") {
      if (room) return new Response("taken\n", { status: 409 });
      return this.seat({ code, keys: [secret(), null] }, 0);
    }
    if (!room) return this.refuse(NO_ROOM);
    const key = request.headers.get("X-Bida-Key");
    if (key) {
      const seat = room.keys.indexOf(key);
      return seat < 0 ? this.refuse(FULL) : this.seat(room, seat);
    }
    if (room.keys[1]) return this.refuse(FULL);
    room.keys[1] = secret();
    return this.seat(room, 1);
  }

  async seat(room, seat) {
    await this.ctx.storage.put("room", room);
    if (seat === 1 && room.open) await lobby(this.env, `drop/${room.code}`);
    const [client, server] = Object.values(new WebSocketPair());
    const before = this.at(seat);
    this.ctx.acceptWebSocket(server, [String(seat)]);
    for (const old of before) shut(old, 4001, "came back");
    const others = this.at(1 - seat);
    say(server, { t: "room", code: room.code, seat, key: room.keys[seat], peer: others.length > 0, open: room.open === true });
    for (const o of others) say(o, { t: "peer", on: true });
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
    const others = this.at(1 - seat);
    for (const o of others) o.send(message);
    if (seat === 0 && others.length === 0 && message.includes('"open"')) await this.open(message);
  }

  /// The host wants anybody to find this room.
  async open(message) {
    let m;
    try {
      m = JSON.parse(message);
    } catch {}
    const room = await this.ctx.storage.get("room");
    if (m?.t !== "open" || !room || room.keys[1]) return;
    if (!room.open) await this.ctx.storage.put("room", { ...room, open: true });
    await lobby(this.env, `put/${room.code}`, { v: whole(m.v), id: text(m.id, 32), name: text(m.name, 16), game: text(m.game, 8), race: whole(m.race), secs: whole(m.secs) });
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
    const room = seat === 0 ? await this.ctx.storage.get("room") : null;
    if (room?.open && !room.keys[1]) await lobby(this.env, `drop/${room.code}`);
    if (others.length === 0) await this.ctx.storage.setAlarm(Date.now() + EMPTY_MS);
  }

  async alarm() {
    if (this.at(0).length + this.at(1).length === 0) await this.ctx.storage.deleteAll();
  }
}

/// The list of open rooms, and what players report about each other.
export class Lobby {
  constructor(ctx) {
    this.kept = ctx.storage;
  }

  async fetch(request) {
    const [how, which] = new URL(request.url).pathname.split("/").filter(Boolean);
    const now = Date.now();
    if (how === "put") await this.kept.put(`room:${which}`, { ...(await request.json()), at: now });
    if (how === "drop") await this.kept.delete(`room:${which}`);
    if (how === "list") {
      const out = [];
      for (const [key, { v, at, ...card }] of await this.kept.list({ prefix: "room:" })) {
        if (now - at > LISTED_MS) await this.kept.delete(key);
        else if (v === Number(which)) out.push({ code: key.slice(5), at, ...card });
      }
      return json(out.sort((a, b) => b.at - a.at).slice(0, 50).map(({ at, ...card }) => card));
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
