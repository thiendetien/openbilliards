// Copyright (c) 2027 Bida Sim fork authors.
//
// trial.mjs — starts the game for trying things out: a player who is signed in and has everything
// (ChoiThuFull.bat). What they have lies in a folder of its own, the real player's is not touched, and
// they sign in at a relay on this computer (relay/local.mjs, its stand-in for Google), which ends with the
// game. Started a second time meanwhile, it is a second player: the two can meet online.
//   GODOT=<godot.exe> node game/tools/trial.mjs [more for Godot]
import { spawn } from "node:child_process";
import { existsSync, mkdirSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const PORT = 8797, AT = `http://127.0.0.1:${PORT}`;
const more = process.argv.slice(2);
const up = () => fetch(AT).then(() => true, () => false);

const second = await up();
if (!second) {
  for (const k of ["GOOGLE_ID", "GOOGLE_SECRET", "FIREBASE_KEY"]) delete process.env[k];
  process.env.BIDA_HOST = "127.0.0.1";
  process.env.RANK ??= "on";        // (closed for the real players until it is opened: relay/switches.mjs)
  process.argv[2] = String(PORT);
  await import("../../relay/local.mjs");
  for (let i = 0; i < 50 && !(await up()); i++) await new Promise((r) => setTimeout(r, 100));
}
const nick = second ? "nickthu2" : "nickthu1";

// what the browser does when one signs in
const post = (path, headers = {}) => fetch(AT + path, { method: "POST", body: "{}", headers, redirect: "manual" });
const login = await (await post("/login/new")).json();
const sent = await post(`/login/${login.id}/trial`, { Origin: AT });
await fetch(sent.headers.get("Location").replace("code=x", `code=${nick}`), { headers: { Cookie: sent.headers.get("Set-Cookie").split(";")[0] } });
const got = await (await post(`/login/${login.id}/take`, { "X-Bida-Key": login.key })).json();
if (got.t !== "in") throw new Error("could not sign in at the relay on this computer");

const home = join(homedir(), "BidaSimThu", nick);
const user = join(home, "Godot", "app_userdata", "Bida Sim");
mkdirSync(user, { recursive: true });
writeFileSync(join(user, "account.cfg"), `[me]\n\nwho="${got.token.split(".")[0]}"\nhow="trial"\nname="${nick}"\nphoto=""\ntoken="${got.token}"\n`);
const settings = join(user, "settings.cfg");
if (!existsSync(settings)) writeFileSync(settings, `[match]\n\nname1="${nick}"\n\n[game]\n\nfilm_seen=true\n`);

console.log(`\n${nick}: ${user}`);
const game = spawn(process.env.GODOT, ["--path", fileURLToPath(new URL("..", import.meta.url)), "--resolution", "1600x900", ...more, "--", "--full", `--relay=ws://127.0.0.1:${PORT}`],
  { env: { ...process.env, APPDATA: home }, stdio: "inherit" });
game.on("error", (e) => { console.error(e.message); process.exit(1); });
game.on("exit", (code) => process.exit(code ?? 0));
