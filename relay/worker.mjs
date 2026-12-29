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
//
// The relay itself says: room, no, peer. Everything else is the players'.

const EMPTY_MS = 120_000;     // a room both have left is kept this long
const LONGEST = 16_384;       // characters in one message
const NO_ROOM = "no-room", FULL = "full";

const digits = () => String(10_000 + (crypto.getRandomValues(new Uint32Array(1))[0] % 90_000));
const secret = () => [...crypto.getRandomValues(new Uint8Array(16))].map((b) => b.toString(16).padStart(2, "0")).join("");

export default {
  async fetch(request, env) {
    if ((request.headers.get("Upgrade") ?? "").toLowerCase() !== "websocket") return new Response("Bida relay\n");
    const [what, code] = new URL(request.url).pathname.split("/").filter(Boolean);
    const ask = (room, how) => env.ROOM.get(env.ROOM.idFromName(room)).fetch(new Request(`https://room/${how}/${room}`, request));
    if (what === "join" && /^\d{5}$/.test(code ?? "")) return ask(code, "join");
    if (what === "new") {
      for (let i = 0; i < 8; i++) {
        const answer = await ask(digits(), "new");
        if (answer.status !== 409) return answer;   // 409: somebody plays there
      }
    }
    return new Response("not here\n", { status: 404 });
  },
};

export class Room {
  constructor(ctx) {
    this.ctx = ctx;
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
    const [client, server] = Object.values(new WebSocketPair());
    const before = this.at(seat);
    this.ctx.acceptWebSocket(server, [String(seat)]);
    for (const old of before) shut(old, 4001, "came back");
    const others = this.at(1 - seat);
    say(server, { t: "room", code: room.code, seat, key: room.keys[seat], peer: others.length > 0 });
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

  webSocketMessage(ws, message) {
    if (typeof message !== "string" || message.length > LONGEST) return shut(ws, 1009, "too long");
    const seat = Number(this.ctx.getTags(ws)[0]);
    for (const o of this.at(1 - seat)) o.send(message);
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
    if (others.length === 0) await this.ctx.storage.setAlarm(Date.now() + EMPTY_MS);
  }

  async alarm() {
    if (this.at(0).length + this.at(1).length === 0) await this.ctx.storage.deleteAll();
  }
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
