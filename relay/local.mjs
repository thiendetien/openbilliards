// Copyright (c) 2026 Bida Sim fork authors.
//
// local.mjs: worker.mjs, unchanged, on your own computer. For trying things out and for
// playing within one Wi-Fi. Needs only Node:   node relay/local.mjs [port]
// This file is the little of Cloudflare that the worker uses: sockets, storage, an alarm.
import { createHash } from "node:crypto";
import { createServer } from "node:http";
import { networkInterfaces } from "node:os";

const MOST = 65_536;   // bytes a socket may make us keep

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
  constructor(body, { status = 200, webSocket = null } = {}) {
    Object.assign(this, { body, status, webSocket });
  }
};
globalThis.Request = class {   // (and drops the header Upgrade)
  constructor(url, { headers }) {
    Object.assign(this, { url, headers });
  }
};

const { default: worker, Room } = await import("./worker.mjs");

class Ctx {
  constructor(name) {
    this.sockets = new Map();   // socket → tags
    const kept = new Map();
    this.storage = {
      get: async (k) => structuredClone(kept.get(k)),
      put: async (k, v) => void kept.set(k, structuredClone(v)),
      deleteAll: async () => {
        kept.clear();
        rooms.delete(name);
      },
      setAlarm: async (at) => void setTimeout(() => rooms.get(name)?.alarm(), at - Date.now()).unref(),
    };
  }

  setWebSocketAutoResponse(pair) {
    this.auto = pair;
  }

  acceptWebSocket(ws, tags) {
    this.sockets.set(ws, tags);
    ws.home = this;
  }

  getWebSockets(tag) {
    return [...this.sockets].filter(([, tags]) => tags.includes(tag)).map(([ws]) => ws);
  }

  getTags(ws) {
    return this.sockets.get(ws) ?? [];
  }
}

const rooms = new Map();
const env = {
  ROOM: {
    idFromName: (name) => name,
    get(name) {
      if (!rooms.has(name)) {
        const ctx = new Ctx(name);
        ctx.room = new Room(ctx);
        rooms.set(name, ctx.room);
      }
      return rooms.get(name);
    },
  },
};

const server = createServer((_, res) => res.end("Bida relay\n"));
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
server.listen(port, () => {
  console.log(`Trên máy này:  ws://127.0.0.1:${port}`);
  for (const a of Object.values(networkInterfaces()).flat()) {
    if (a.family === "IPv4" && !a.internal) console.log(`Cùng Wi-Fi:    ws://${a.address}:${port}`);
  }
});
