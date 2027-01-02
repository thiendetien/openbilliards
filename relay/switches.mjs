// Copyright (c) 2027 Bida Sim fork authors.
//
// switches.mjs: what whoever runs the relay may change while it runs, for everybody, without a new game
// or a new relay (moderate.mjs). Kept in the Lobby; the games read it when they start.
//
//   GET  /switches   {"rank","places","news","online","shop","oldest"}
//   POST /set        {"what","to"} with REPORT_KEY → all of it as it is now
//
//   rank     "off", "on", or the hours of the day it is open, in Vietnam: "20-22"
//   free     matches online a day for who has no pack, 0: no limit
//   places   where one may play in the plain hall: ids of ClothPicker.HALLS
//   news     a line on the first page, {"vi","en"}; null: none
//   online   false: nobody gets into a room, the halls or ranked, while the relay is looked after. Who plays plays on
//   shop     true: the packs are on sale, and what is in them is closed to who has none (game/scripts/packs.gd)
//   oldest   games older than this (Online.VERSION) are told to update before they play online

const FOR_MS = 20_000;       // each part of the relay asks again after so long
const hours = (v) => /^([01]?\d|2[0-3])-([01]?\d|2[0-4])$/.exec(v);
const line = (v) => typeof v === "string" && v.trim() !== "" && v.length <= 120 && !/[\u0000-\u001f\u007f\u2028-\u202e\u2066-\u2069]/.test(v);
const GOOD = {
  rank: (v) => v === "off" || v === "on" || (typeof v === "string" && hours(v) !== null && Number(hours(v)[1]) !== Number(hours(v)[2]) % 24),
  free: (v) => Number.isInteger(v) && v >= 0 && v <= 1000,
  places: (v) => Array.isArray(v) && v.length > 0 && v.length <= 12 && v.every((p) => typeof p === "string" && /^[a-z]{2,16}$/.test(p)),
  news: (v) => v === null || (typeof v === "object" && Object.keys(v).sort().join() === "en,vi" && line(v.vi) && line(v.en)),
  online: (v) => typeof v === "boolean",
  shop: (v) => typeof v === "boolean",
  oldest: (v) => Number.isInteger(v) && v >= 0 && v <= 9999,
};
const first = (env) => ({
  rank: GOOD.rank(env.RANK) ? env.RANK : "off",
  free: Math.max(0, Math.floor(Number(env.FREE_A_DAY ?? 0)) || 0),
  places: ["club", "street"], news: null, online: true, shop: false, oldest: 0,
});
const json = (what, status = 200) => new Response(JSON.stringify(what), { status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" } });
const lobby = (env, how, body) => env.LOBBY.get(env.LOBBY.idFromName("lobby")).fetch(new Request(`https://lobby/${how}`, body === undefined ? {} : { method: "POST", body: JSON.stringify(body) }));

let known = null, at = 0;

/// As they are set. Should the Lobby not answer: as they were, or as they are at first (ranked closed).
export async function switches(env, now = Date.now()) {
  if (!known || now - at > FOR_MS) {
    try {
      known = await (await lobby(env, "switches")).json();
      at = now;
    } catch {}
  }
  return { ...first(env), ...known };
}

export function rankOpen({ rank, online }, now = Date.now()) {
  if (online === false) return false;
  const h = hours(rank);
  if (!h) return rank === "on";
  const from = Number(h[1]), to = Number(h[2]), is = new Date(now + 7 * 3_600_000).getUTCHours();
  return from < to ? is >= from && is < to : is >= from || is < to;
}

/// For the games. (How many matches are free they hear with their own rank.)
export async function shown(env) {
  const { free, ...rest } = await switches(env);
  return json(rest);
}

/// For whoever has the key: worker.mjs has looked.
export async function set(request, env) {
  const said = await request.text();
  let s = null;
  try {
    s = said.length <= 1000 ? JSON.parse(said) : null;
  } catch {}
  if (!s || typeof s !== "object" || !Object.hasOwn(GOOD, s.what ?? "") || !GOOD[s.what](s.to)) return json({ why: "odd" }, 400);
  known = await (await lobby(env, "switch", { [s.what]: s.to })).json();
  at = Date.now();
  return json(await switches(env));
}
