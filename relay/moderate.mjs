// Copyright (c) 2027 Bida Sim fork authors.
//
// moderate.mjs: for whoever runs the relay. It asks for the REPORT_KEY (or takes it from BIDA_KEY) and keeps it nowhere.
//   node relay/moderate.mjs reports | disputes | ban <name> <days> | unban <name>
//   node relay/moderate.mjs switches | set rank off|on|20-22 | set free 5 | set places club,street
//                           | set news "<vi>" "<en>" | set news off | set oldest 14 | set online off        (switches.mjs)
//   (one player's coins, pack, name and points: the dashboard)
const at = process.env.BIDA_AT ?? "https://bida-relay.bidasim9.workers.dev";
const [what, name, days, more] = process.argv.slice(2);
const number = (v) => (/^\d{1,4}$/.test(v ?? "") ? Number(v) : undefined);
const to = { rank: days, online: { on: true, off: false }[days], shop: { on: true, off: false }[days], free: number(days), oldest: number(days), places: days?.split(","), news: days === "off" ? null : days && more ? { vi: days, en: more } : undefined }[name ?? ""];
const good = { reports: true, disputes: true, ban: /^[a-z0-9]{3,16}$/.test(name ?? "") && /^[1-9]\d{0,3}$/.test(days ?? ""), unban: /^[a-z0-9]{3,16}$/.test(name ?? ""), switches: true, set: to !== undefined };
if (!Object.hasOwn(good, what ?? "") || !good[what]) {
  console.log("node relay/moderate.mjs reports | disputes | ban <ten> <so ngay> | unban <ten>");
  console.log('                        switches | set rank off|on|20-22 | set free 5 | set places club,street | set news "<tieng Viet>" "<English>" | set news off | set oldest 14 | set online on|off | set shop on|off');
  process.exit(1);
}

/// Typed without being shown.
function ask() {
  return new Promise((done) => {
    process.stdout.write("REPORT_KEY: ");
    let typed = "";
    process.stdin.setRawMode?.(true);
    process.stdin.setEncoding("utf8").on("data", (some) => {
      for (const c of some) {
        if (c === "\u0003") process.exit(1);
        if (c === "\r" || c === "\n") {
          process.stdin.setRawMode?.(false);
          process.stdin.pause();
          process.stdout.write("\n");
          return done(typed);
        }
        typed = c === "\b" || c === "\u007f" ? typed.slice(0, -1) : typed + c;
      }
    });
  });
}

const headers = what === "switches" ? {} : { "X-Bida-Key": (process.env.BIDA_KEY ?? (await ask())).trim() };
const got = ["reports", "disputes", "switches"].includes(what) ? await fetch(`${at}/${what}`, { headers })
  : what === "set" ? await fetch(`${at}/set`, { method: "POST", headers, body: JSON.stringify({ what: name, to }) })
  : await fetch(`${at}/ban`, { method: "POST", headers, body: JSON.stringify({ name, days: what === "ban" ? Number(days) : 0 }) });
const says = await got.text();
if (says.startsWith("Bida")) console.log(what === "switches" ? "May chu nay chua co cong tac." : "Sai mat khau, hoac may chu chua dat REPORT_KEY.");
else if (got.status === 404) console.log("Khong ai co ten nay.");
else if (!got.ok) console.log("Khong duoc:", got.status, says);
else if (what === "set" || what === "switches") console.log(JSON.parse(says));
else if (what === "ban") console.log(`Da cam ${name} toi ${new Date(JSON.parse(says).until).toLocaleString()}`);
else if (what === "unban") console.log(`Da mo lai cho ${name}`);
else console.table(JSON.parse(says));
process.exitCode = got.ok && !says.startsWith("Bida") ? 0 : 1;
