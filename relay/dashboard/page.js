// Copyright (c) 2027 Bida Sim fork authors.
// page.js: the page of dashboard.mjs. What players have written is only ever put in as text.
"use strict";
const $ = (id) => document.getElementById(id);
const EVERY = 30_000;
const GAMES = { nine: "9 bi", ten: "10 bi", eight: "8 bi", den: "Đánh đền 3-6-9" };
const WHY = { net: "Không nối được máy chủ", key: "Mật khẩu không đúng, hoặc máy chủ chưa đặt REPORT_KEY", nobody: "Không ai có tên này", odd: "Máy chủ không nhận", later: "Thử nhiều quá, chờ một phút rồi thử lại", newer: "Cao hơn bản trên máy này: sẽ không ai chơi online được",
  old: "Máy chủ đang chạy bản cũ, chưa có bảng quản lý. Cần đưa bản mới lên trước." };
const REASON = { name: "Tên bậy bạ", cheat: "Nghi gian lận", spoil: "Cố tình phá trận" };
let halls = {}, last = null, timer = 0;

async function call(how, what = {}) {
  try {
    const got = await fetch(`/${how}`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(what) });
    return got.ok ? await got.json() : { why: "odd" };
  } catch {
    return { why: "gone" };
  }
}

function make(tag, words, more = {}) {
  const e = document.createElement(tag);
  if (words !== undefined) e.textContent = words;
  for (const [k, v] of Object.entries(more)) e.setAttribute(k, v);
  return e;
}

function table(where, heads, rows, none) {
  if (!rows.length) return where.replaceChildren(make("p", none, { class: "say" }));
  const t = make("table"), h = make("tr"), b = make("tbody");
  for (const w of heads) h.append(make("th", w));
  for (const r of rows) {
    const line = make("tr");
    for (const c of r) {
      const d = make("td");
      d.append(c);
      line.append(d);
    }
    b.append(line);
  }
  const top = make("thead");
  top.append(h);
  t.append(top, b);
  where.replaceChildren(t);
}

const when = (at) => new Date(at).toLocaleString("vi-VN", { day: "2-digit", month: "2-digit", hour: "2-digit", minute: "2-digit" });
function state(words, bad = false) {
  $("state").textContent = words;
  $("state").className = bad ? "bad" : "";
}

// ---- what is set
const changed = new Set();        // cards being changed: what comes in does not write over them
const card = (what) => $(what);
const gone = "Bảng quản lý đã tắt, mở lại nhé";
const picked = (name) => document.querySelector(`input[name="${name}"]:checked`)?.value;
const pick = (name, v) => (document.querySelector(`input[name="${name}"][value="${v}"]`).checked = true);

const SHOW = {
  rank(v) {
    const h = /^(\d+)-(\d+)$/.exec(v);
    pick("rank", h ? "hours" : v);
    if (h) [$("from").value, $("to").value] = [String(Number(h[1])), String(Number(h[2]))];
    $("hours").hidden = !h;
    $("rank-now").textContent = h ? `đang để ${h[1]} giờ tới ${h[2]} giờ` : v === "on" ? "đang mở" : "đang đóng";
  },
  free: (v) => ($("count").value = v),
  online(v = true) {
    pick("online", v ? "on" : "off");
    $("online-now").textContent = v ? "đang mở" : "đang đóng";
  },
  shop(v = false) {
    pick("shop", v ? "on" : "off");
    $("shop-now").textContent = v ? "đang bán" : "đang tắt";
  },
  oldest: (v) => ($("least").value = v),
  news: (v) => ([$("vi").value, $("en").value] = [v?.vi ?? "", v?.en ?? ""]),
  places: (v) => document.querySelectorAll("#pictures input").forEach((i) => (i.checked = v.includes(i.value))),
};
const number = (id) => (/^\d+$/.test($(id).value) ? Number($(id).value) : null);
const READ = {
  rank: () => (picked("rank") !== "hours" ? picked("rank") : Number($("from").value) === Number($("to").value) % 24 ? null : `${$("from").value}-${$("to").value}`),
  free: () => number("count"),
  online: () => picked("online") === "on",
  shop: () => picked("shop") === "on",
  oldest: () => number("least"),
  news: () => ($("vi").value.trim() && $("en").value.trim() ? { vi: $("vi").value.trim(), en: $("en").value.trim() } : null),
  places: () => {
    const all = [...document.querySelectorAll("#pictures input:checked")].map((i) => i.value);
    return all.length ? all : null;
  },
};
const MISSING = { rank: "Chọn hai giờ khác nhau", free: "Điền một số từ 0", oldest: "Điền một số từ 0", news: "Điền cả hai thứ tiếng", places: "Chọn ít nhất một phòng" };

function told(what, words, bad = false) {
  const t = card(what).querySelector(".told");
  t.textContent = words;
  t.className = bad ? "told bad" : "told";
}

async function save(what, to) {
  const buttons = card(what).querySelectorAll("button");
  buttons.forEach((b) => (b.disabled = true));
  told(what, "Đang lưu…");
  const got = await call("set", { what, to });
  buttons.forEach((b) => (b.disabled = false));
  if (!got.ok) return told(what, WHY[got.why] ?? "Bảng quản lý đã tắt, mở lại nhé", true);
  changed.delete(what);
  SHOW[what](got.ok[what]);
  told(what, "Đã lưu, máy chủ nhận trong khoảng 20 giây");
}

// ---- when people are here
function bars() {
  const span = Number(picked("span")), today = new Date(last.at + 7 * 3_600_000);
  const days = Array.from({ length: span }, (_, i) => new Date(today - i * 86_400_000).toISOString().slice(0, 10));
  const most = Array.from({ length: 24 }, (_, h) => Math.max(0, ...days.map((d) => last.peaks[d]?.[h] ?? 0)));
  const high = Math.max(...most), step = [1, 2, 5, 10, 20, 50, 100, 200, 500, 1000].find((s) => high / s <= 4) ?? 2000, top = Math.max(step * Math.ceil(high / step), step);
  const W = 720, H = 220, L = 34, B = 26, T = 18, wide = (W - L) / 24, y = (v) => T + (H - T - B) * (1 - v / top);
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  const add = (tag, more, words) => {
    const e = document.createElementNS(svg.namespaceURI, tag);
    for (const [k, v] of Object.entries(more)) e.setAttribute(k, v);
    if (words !== undefined) e.textContent = words;
    svg.append(e);
    return e;
  };
  svg.setAttribute("viewBox", `0 0 ${W} ${H}`);
  svg.setAttribute("role", "img");
  svg.setAttribute("aria-label", high ? `Đông nhất ${high} người, lúc ${most.indexOf(high)} giờ` : "Chưa có ai");
  for (let v = 0; v <= top; v += step) add("line", { class: "grid", x1: L, x2: W, y1: y(v), y2: y(v) }), add("text", { x: L - 8, y: y(v) + 4, "text-anchor": "end" }, v);
  most.forEach((v, h) => {
    const x = L + h * wide, w = Math.min(24, wide - 4), x0 = x + (wide - w) / 2, r = Math.min(4, y(0) - y(v));
    const hit = add("rect", { class: "hit", x, y: T, width: wide, height: H - T - B });
    if (v) add("path", { class: "bar", d: `M${x0} ${y(0)}V${y(v) + r}q0 ${-r} ${r} ${-r}h${w - 2 * r}q${r} 0 ${r} ${r}V${y(0)}z`, "pointer-events": "none" });
    if (v && v === high && most.indexOf(high) === h) add("text", { class: "top", x: x + wide / 2, y: y(v) - 5, "text-anchor": "middle" }, v);
    if (h % 3 === 0) add("text", { x: x + wide / 2, y: H - 6, "text-anchor": "middle" }, `${h}h`);
    hit.addEventListener("pointermove", (e) => {
      $("tip").textContent = `${h} giờ tới ${h + 1} giờ: ${v} người`;
      $("tip").hidden = false;
      $("tip").style.left = `${Math.min(e.clientX + 14, innerWidth - 200)}px`;
      $("tip").style.top = `${e.clientY - 38}px`;
    });
    hit.addEventListener("pointerleave", () => ($("tip").hidden = true));
  });
  $("bars").replaceChildren(svg);
  $("numbers").tBodies[0].replaceChildren(...most.map((v, h) => {
    const r = make("tr");
    r.append(make("td", `${h} giờ`), make("td", v));
    return r;
  }));
}

// ---- all of it
function show(now) {
  last = now;
  const today = new Date(now.at + 7 * 3_600_000);
  const week = Array.from({ length: 7 }, (_, i) => now.days?.[new Date(today - i * 86_400_000).toISOString().slice(0, 10)] ?? { joined: 0, played: 0 });
  for (const k of ["joined", "played"]) {
    $(k).textContent = week[0][k];
    $(`${k}7`).textContent = `${week.reduce((sum, d) => sum + d[k], 0)} trong 7 ngày`;
  }
  const playing = now.tables.filter((t) => t.name2 !== undefined), waiting = now.tables.filter((t) => t.name2 === undefined);
  $("people").textContent = now.watching + playing.length * 2 + waiting.length;
  $("playing").textContent = playing.length;
  $("waiting").textContent = waiting.length;
  $("seeking").textContent = now.seeking;
  for (const what of Object.keys(SHOW)) if (!changed.has(what)) SHOW[what](now.switches[what]);
  bars();
  table($("tables"), ["Bàn", "Người chơi", "Tỉ số", "Luật"], [...playing, ...waiting].map((t) => [`${t.hall === "club" ? "Câu lạc bộ" : "Thường"} ${t.n}`, t.name2 === undefined ? `${t.name}, đang chờ` : `${t.name} và ${t.name2}`, t.s ? `${t.s[0]} : ${t.s[1]}` : "",
    `${GAMES[t.game] ?? t.game}, đua ${t.race}, ${t.secs} giây${halls[t.place] ? `, ${halls[t.place]}` : ""}`]), "Chưa có ai ngồi bàn nào.");

  const by = new Map();
  for (const r of now.reports) {
    const a = by.get(r.name) ?? { n: 0, from: new Set(), why: new Set(), at: 0 };
    a.n += 1;
    a.from.add(r.by);
    a.why.add(REASON[r.why] ?? r.why);
    a.at = Math.max(a.at, Date.parse(r.at));
    by.set(r.name, a);
  }
  table($("reports"), ["Tên", "Báo cáo", "Lý do", "Gần nhất", ""], [...by].sort(([, a], [, b]) => b.from.size - a.from.size || b.at - a.at).map(([name, a]) => {
    const both = make("span"), done = make("button", "Xong", { type: "button", title: "Bỏ khỏi danh sách" });
    done.onclick = async () => {
      done.disabled = true;
      const got = await call("done", { name });
      got.ok ? look() : (state(WHY[got.why] ?? gone, true), (done.disabled = false));
    };
    both.append(opens(name), done);
    return [name || "(không tên)", `${a.n} lần, ${a.from.size} người báo`, [...a.why].join(", "), when(a.at), both];
  }), "Chưa ai bị báo cáo.");
  table($("barred"), ["Tên", "Tới lúc", ""], (now.barred ?? []).sort((a, b) => a.until - b.until).map((b) => [b.name, new Date(b.until).toLocaleDateString("vi-VN"), opens(b.name)]), "Không có ai.");
  table($("disputes"), ["Lúc", "Hai người", "Máy mỗi bên báo"], [...now.disputes].reverse().slice(0, 30).map((d) => [when(d.at), (d.names ?? []).join(" và "), (d.said ?? []).map((s) => (Array.isArray(s) ? s.join(" : ") : "chưa báo")).join(" / ")]), "Không có trận nào.");
  state(`Đang chạy, xem lúc ${new Date().toLocaleTimeString("vi-VN")}`);
}

async function look() {
  clearTimeout(timer);
  if ($("all").hidden) return;
  if (!document.hidden) {
    const got = await call("look");
    if (got.ok) show(got.ok);
    else if (got.why === "key") return door();
    else state(WHY[got.why] ?? "Bảng quản lý đã tắt, mở lại QuanLyMayChu.bat", true);
  }
  timer = setTimeout(look, EVERY);
}

function door() {
  clearTimeout(timer);
  for (const id of ["all", "again", "leave"]) $(id).hidden = true;
  $("door").hidden = false;
  $("typed").focus();
}

function inside(now) {
  for (const id of ["all", "again", "leave"]) $(id).hidden = false;
  $("door").hidden = true;
  show(now);
  timer = setTimeout(look, EVERY);
}

$("enter").addEventListener("submit", async (e) => {
  e.preventDefault();
  $("wrong").textContent = "";
  const got = await call("key", { key: $("typed").value });
  if (!got.ok) return void ($("wrong").textContent = WHY[got.why] ?? "Bảng quản lý đã tắt, mở lại nhé");
  $("typed").value = "";
  inside(got.ok);
});
$("again").onclick = look;
$("leave").onclick = async () => {
  await call("leave");
  location.reload();
};
document.addEventListener("visibilitychange", () => document.hidden || look());
document.querySelectorAll("[data-save]").forEach((b) => (b.onclick = () => {
  const what = b.dataset.save, to = READ[what]();
  if (to === null || to === undefined) return told(what, MISSING[what], true);
  if (what === "online" && !to) return sure("Đóng chơi online? Người chơi sẽ không vào được sảnh, phòng hay rank cho tới khi bạn mở lại.", "Đóng", () => save(what, to));
  if (what === "shop" && to) return sure("Bật bán gói? Ai chưa có gói sẽ bị khóa 10 bi, 8 bi, 3-6-9, các phòng khác The Studio, máy giỏi và ba giải sau. Game chưa nối thanh toán nên lúc này họ chưa tự mua được.", "Bật", () => save(what, to));
  save(what, to);
}));
for (const what of Object.keys(SHOW)) card(what).addEventListener("input", () => {
  changed.add(what);
  told(what, "Chưa lưu", true);
  if (what === "rank") $("hours").hidden = picked("rank") !== "hours";
});
$("no-news").onclick = () => save("news", null);
document.querySelectorAll('input[name="span"]').forEach((i) => i.addEventListener("change", bars));

// ---- one player: always the one who is shown, whatever is in the field meanwhile
const NAME = /^[a-z0-9]{3,16}$/, PACK = { "": "Không có", table: "Chủ bàn", all: "Mở khóa tất cả" };
let them = null;

/// A button that shows this player.
function opens(name) {
  const b = make("button", "Xem", { type: "button" });
  b.disabled = !NAME.test(name);
  b.onclick = () => {
    $("who").value = name;
    $("player").scrollIntoView({ block: "start", behavior: "smooth" });
    about(name);
  };
  return b;
}

function facts(p) {
  them = p.name || null;
  $("them").hidden = !them;
  if (!them) return;
  const r = p.rank, rows = [["Tên", p.name], ["Xu", `${p.coins.toLocaleString("vi-VN")}, đã mua ${p.things} món, ${p.cups} cúp`], ["Gói", PACK[p.pack] ?? p.pack],
    ["Rank", r.games ? `${r.points} điểm, ${r.games} trận, thắng ${r.wins}${r.placed < r.placing ? ", chưa xếp hạng xong" : ""}` : "Mùa này chưa đánh"],
    ["Trận online hôm nay", r.left < 0 ? "Không giới hạn" : `Còn ${r.left} / ${r.limit}`], ["Cấm", p.barred ? `Tới ${when(p.barred)}` : "Không"], ["Dùng gần nhất", p.seen ? when(p.seen) : "Đã đăng xuất"]];
  $("facts").replaceChildren(...rows.flatMap(([k, v]) => [make("dt", k), make("dd", v)]));
  $("pack").value = p.pack;
  $("un-ban").disabled = !p.barred;
}

async function about(name, act = {}, says = "") {
  told("player", "Đang hỏi…");
  const got = await call("player", { name, ...act });
  if (!got.ok) return told("player", WHY[got.why] ?? gone, true);
  facts(got.ok);
  told("player", says);
}

async function ban(name, days) {
  told("player", "Đang gửi…");
  const got = await call("ban", { name, days });
  if (!got.ok) return told("player", WHY[got.why] ?? gone, true);
  await about(name, {}, days ? `Đã cấm ${name} tới ${when(got.ok.until)}` : `${name} chơi online lại được rồi`);
  look();
}

/// Asked once more before it is done.
function sure(words, yes, act) {
  $("ask").textContent = words;
  $("yes").textContent = yes;
  $("yes").onclick = () => {
    $("sure").close();
    act();
  };
  $("sure").showModal();
}

$("find").addEventListener("submit", (e) => {
  e.preventDefault();
  const name = $("who").value.trim().toLowerCase();
  $("them").hidden = true;
  them = null;
  NAME.test(name) ? about(name) : told("player", "Tên có 3 tới 16 chữ hoặc số, không dấu", true);
});
$("do-coins").onclick = () => {
  const name = them, n = number("coins");
  if (!n || n > 5000) return told("player", "Mỗi lần tặng từ 1 tới 5000 xu", true);
  sure(`Tặng ${name} ${n} xu? Tặng rồi không lấy lại được.`, "Tặng", () => about(name, { coins: n }, `Đã tặng ${n} xu, lần sau mở game là thấy`));
};
$("do-pack").onclick = () => about(them, { pack: $("pack").value }, "Đã lưu gói");
$("do-ban").onclick = () => {
  const name = them, days = number("days");
  if (!days || days > 3650) return told("player", "Số ngày từ 1 tới 3650", true);
  sure(`Cấm ${name} chơi online ${days} ngày? Tên này cũng rời bảng xếp hạng.`, "Cấm", () => ban(name, days));
};
$("un-ban").onclick = () => ban(them, 0);
$("do-rename").onclick = () => {
  const name = them;
  sure(`Bỏ tên ${name}? Game sẽ bắt người này chọn tên khác, xu và đồ vẫn còn. Sau này không ai lấy được tên ${name} nữa.`, "Bắt đổi tên", () => about(name, { rename: true }, `Đã bỏ tên ${name}`).then(look));
};
$("do-anew").onclick = () => {
  const name = them;
  sure(`Xóa điểm rank của ${name}? Người này xếp hạng lại từ đầu, không lấy lại được điểm cũ.`, "Xóa điểm", () => about(name, { anew: true }, "Đã xóa điểm rank"));
};
$("no").onclick = () => $("sure").close();

(async () => {
  for (let h = 0; h < 24; h++) $("from").append(make("option", `${h} giờ`, { value: h }));
  for (let h = 1; h <= 24; h++) $("to").append(make("option", `${h} giờ`, { value: h }));
  [$("from").value, $("to").value] = ["20", "22"];
  const got = await call("start");
  halls = got.halls ?? {};
  $("version").textContent = got.version;
  for (const [id, name] of Object.entries(halls)) {
    const l = make("label");
    l.append(make("img", undefined, { src: `/hall/${id}.webp`, alt: "" }), make("input", undefined, { type: "checkbox", value: id }), make("span", name));
    $("pictures").append(l);
  }
  state(got.why ? WHY[got.why] ?? "Bảng quản lý đã tắt" : got.relay, Boolean(got.why));
  if (!got.known) return door();
  const now = await call("look");
  now.ok ? inside(now.ok) : door();
})();
