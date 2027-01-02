// Copyright (c) 2026 Bida Sim fork authors.
//
// local.mjs: worker.mjs, unchanged, on your own computer. For trying things out and for
// playing within one Wi-Fi. Needs only Node:   node relay/local.mjs [port]
// Signing in goes to a stand-in for Google here, unless GOOGLE_ID, GOOGLE_SECRET and FIREBASE_KEY are set. Accounts
// are forgotten when it stops.
// This file is the little of Cloudflare that the worker uses: sockets, storage, an alarm.
import { createHash } from "node:crypto";
import { createServer } from "node:http";
import { networkInterfaces } from "node:os";

const MOST = 65_536;   // bytes a socket may make us keep
const BODY = 500_000;  // and a request

class Socket {
  constructor() {
    this.readyState = 1;
    this.waiting = [];
    this.wire = null;
  }

  accept() {}

  send(text) {
    if (this.readyState !== 1) throw new Error("closed");
    this.write(frame(1, Buffer.from(text)));
  }

  close(code = 1000, why = "") {
    if (this.readyState !== 1) return;
    const body = Buffer.alloc(2 + Buffer.byteLength(why));
    body.writeUInt16BE(code);
    body.write(why, 2);
    this.write(frame(8, body));
    this.readyState = 3;
    this.wire?.end();
  }

  write(bytes) {
    if (this.wire) this.wire.write(bytes);
    else this.waiting.push(bytes);
  }

  plug(wire) {
    this.wire = wire;
    for (const b of this.waiting) wire.write(b);
    if (this.readyState !== 1) wire.end();
  }
}

function frame(op, body) {
  const head = body.length < 126 ? Buffer.from([0x80 | op, body.length]) : Buffer.from([0x80 | op, 126, body.length >> 8, body.length & 255]);
  return Buffer.concat([head, body]);
}

/// Takes whole messages out of what has come in: [[op, body], ...] and the rest; null: not a client we know.
function unframe(bytes) {
  const out = [];
  for (;;) {
    if (bytes.length < 6) return [out, bytes];
    let size = bytes[1] & 127, at = 2;
    if (size === 126) [size, at] = [bytes.readUInt16BE(2), 4];
    if (size === 127 || !(bytes[1] & 128) || !(bytes[0] & 128)) return null;
    if (bytes.length < at + 4 + size) return [out, bytes];
    const mask = bytes.subarray(at, at + 4);
    out.push([bytes[0] & 15, Buffer.from(bytes.subarray(at + 4, at + 4 + size)).map((b, i) => b ^ mask[i & 3])]);
    bytes = bytes.subarray(at + 4 + size);
  }
}

globalThis.WebSocketPair = class {
  constructor() {
    this[0] = this[1] = new Socket();   // both ends are the one player outside
  }
};
globalThis.WebSocketRequestResponsePair = class {
  constructor(ask, answer) {
    Object.assign(this, { ask, answer });
  }
};
globalThis.Response = class {   // (Node's own knows no status 101)
  constructor(body, { status = 200, webSocket = null, headers = {} } = {}) {
    Object.assign(this, { body, status, webSocket, headers });
  }

  async text() {
    return this.body;
  }

  async json() {
    return JSON.parse(this.body);
  }
};
globalThis.Request = class {   // (and drops the header Upgrade)
  constructor(url, { headers = { get: () => null }, method = "GET", body = "" } = {}) {
    Object.assign(this, { url, headers, method, body });
  }

  async text() {
    return this.body;
  }

  async json() {
    return JSON.parse(this.body);
  }
};

const { default: worker, Room, Lobby, Account, Login, Nick, Ladder } = await import("./worker.mjs");
const { PROVIDERS } = await import("./account.mjs");
if (!process.env.GOOGLE_ID) {   // whoever presses the button is the one player there is (BIDA_WHO: another)
  PROVIDERS.trial = { name: "người chơi thử", ready: () => true, go: (_env, back, state) => `${back}?state=${state}&code=x`, who: async (_env, _back, code) => ({ who: `trial:${process.env.BIDA_WHO ?? 1}${code === "x" ? "" : code}`, name: "Người chơi thử" }) };
}

const { APPLE } = await import("./store.mjs");
if (!process.env.APPLE_KEY) {   // the purchases there are: 1… the small pack, 2… the large one, 3… the step up; 9 behind it: paid back
  APPLE.ready = () => true;
  APPLE.look = async (_env, number) => {
    const what = { 1: "table", 2: "all", 3: "upgrade" }[number[0]];
    return what ? { id: number.replace(/9$/, "0"), what, good: !number.endsWith("9") } : null;
  };
}

class Ctx {
  constructor(over, wake = () => {}) {   // `over`: nothing is kept here any more
    this.sockets = new Map();   // socket → tags
    const kept = new Map();
    this.storage = {
      get: async (k) => structuredClone(kept.get(k)),
      put: async (k, v) => void kept.set(k, structuredClone(v)),
      delete: async (k) => kept.delete(k),
      list: async ({ prefix }) => new Map([...kept].filter(([k]) => k.startsWith(prefix)).sort().map(([k, v]) => [k, structuredClone(v)])),
      deleteAll: async () => {
        kept.clear();
        over();
      },
      setAlarm: async (at) => void setTimeout(wake, Math.min(at - Date.now(), 2 ** 31 - 1)).unref(),
    };
  }

  blockConcurrencyWhile(what) {
    const mine = (this.before ?? Promise.resolve()).then(what);
    this.before = mine.catch(() => {});
    return mine;
  }

  setWebSocketAutoResponse(pair) {
    this.auto = pair;
  }

  acceptWebSocket(ws, tags) {
    this.sockets.set(ws, tags);
    ws.home = this;
  }

  getWebSockets(tag) {
    return [...this.sockets].filter(([, tags]) => tag === undefined || tags.includes(tag)).map(([ws]) => ws);
  }

  getTags(ws) {
    return this.sockets.get(ws) ?? [];
  }
}

const rooms = new Map();
const below = new Ctx(() => {});
const hall = (below.room = new Lobby(below));

/// Objects of one kind, each made when somebody asks for it. As at Cloudflare an object's number is not the
/// name it was asked for by: who has only the number needs idFromString.
function kind(Kind) {
  const all = new Map();
  return {
    idFromName: (name) => createHash("sha256").update(`${Kind.name}/${name}`).digest("hex"),
    idFromString: (id) => {
      if (!/^[0-9a-f]{64}$/.test(id)) throw new TypeError("no such id");
      return id;
    },
    get(name) {
      if (!all.has(name)) {
        const ctx = new Ctx(() => {}, () => all.get(name)?.alarm?.());
        ctx.id = name;
        ctx.room = new Kind(ctx, env);
        all.set(name, ctx.room);
      }
      return all.get(name);
    },
  };
}
const env = {
  REPORT_KEY: process.env.REPORT_KEY,
  GOOGLE_ID: process.env.GOOGLE_ID,
  GOOGLE_SECRET: process.env.GOOGLE_SECRET,
  FIREBASE_KEY: process.env.FIREBASE_KEY,
  APPLE_KEY: process.env.APPLE_KEY,
  APPLE_KEY_ID: process.env.APPLE_KEY_ID,
  APPLE_ISSUER: process.env.APPLE_ISSUER,
  ACCOUNT: kind(Account),
  LOGIN: kind(Login),
  NICK: kind(Nick),
  LADDER: kind(Ladder),
  FREE_A_DAY: process.env.FREE_A_DAY,
  RANK: process.env.RANK,
  GUESTS: process.env.GUESTS,
  LOBBY: { idFromName: (name) => name, get: () => hall },
  ROOM: {
    idFromName: (name) => name,
    get(name) {
      if (!rooms.has(name)) {
        const ctx = new Ctx(() => rooms.delete(name), () => rooms.get(name)?.alarm());
        ctx.room = new Room(ctx, env);
        rooms.set(name, ctx.room);
      }
      return rooms.get(name);
    },
  },
};

const server = createServer(async (req, res) => {
  let body = "";
  for await (const part of req) {
    body += part;
    if (body.length > BODY) return req.destroy();
  }
  const headers = { get: (name) => req.headers[name.toLowerCase()] ?? null };
  const answer = await worker.fetch(new Request(new URL(req.url, `http://${req.headers.host}`).href, { headers, method: req.method, body }), env);
  res.writeHead(answer.status, answer.headers);
  res.end(answer.body);
});
server.on("upgrade", async (req, wire) => {
  wire.on("error", () => wire.destroy());
  wire.setNoDelay(true);
  const headers = { get: (name) => req.headers[name.toLowerCase()] ?? null };
  const answer = await worker.fetch(new Request(new URL(req.url, "http://relay").href, { headers }), env);
  if (!answer.webSocket) return wire.end(`HTTP/1.1 ${answer.status} No\r\n\r\n`);
  const accept = createHash("sha1").update(req.headers["sec-websocket-key"] + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").digest("base64");
  wire.write(`HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ${accept}\r\n\r\n`);
  const ws = answer.webSocket, room = ws.home?.room;
  ws.plug(wire);
  let rest = Buffer.alloc(0);
  wire.on("data", (more) => {
    const got = unframe(Buffer.concat([rest, more]));
    if (!got || got[1].length > MOST) return wire.destroy();
    rest = got[1];
    for (const [op, body] of got[0]) {
      if (op === 8) wire.end();
      else if (op === 9) ws.write(frame(10, body));
      else if (op === 1 && ws.readyState === 1) {
        const text = body.toString();
        if (text === ws.home?.auto?.ask) ws.send(ws.home.auto.answer);
        else room?.webSocketMessage(ws, text);
      }
    }
  });
  wire.on("close", async () => {
    ws.readyState = 3;
    if (room) await room.webSocketClose(ws);
    ws.home?.sockets.delete(ws);
  });
});

const port = Number(process.argv[2] ?? 8787);
server.listen(port, process.env.BIDA_HOST, () => {   // (BIDA_HOST=127.0.0.1: for this computer only)
  console.log(`Trên máy này:  ws://127.0.0.1:${port}`);
  for (const a of Object.values(networkInterfaces()).flat()) {
    if (a.family === "IPv4" && !a.internal) console.log(`Cùng Wi-Fi:    ws://${a.address}:${port}`);
  }
});
