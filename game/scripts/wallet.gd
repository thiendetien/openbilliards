# Copyright (c) 2026 Bida Sim fork authors.
#
# wallet.gd — the player's coins, what they have bought with them and which cue they are
# saving for, in user://wallet.cfg. Coins come from playing (earnings.gd, goals.gd) and buy
# cues and cloths; they are never staked. What has come and gone is noted by the day, for the
# server to count again when the player is signed in (account.gd): there its number holds, not
# the one in this file.
class_name Wallet
extends RefCounted

const GIFT := 100                  # to begin with
const A_DAY := 200                 # the most that racks and matches against the computer give in a day
const GOALS_A_DAY := 600          # and the goals
const NET_WIN := 40                # a match won online, so often in a day:
const NET_WINS := 5
const PRICES := {
	"cue": {"azure": 300, "emerald": 500, "lagoon": 800, "lotus": 1200, "lava": 1200, "amethyst": 1800, "brocade": 1800},
	"cloth": {"charcoal": 120, "slate": 120, "powder_blue": 120, "electric_blue": 120, "burgundy": 120, "camel": 120},
}
const PACK := ["bronze_drum", "abalone", "carved"]      # cues that no coins buy: they come with the pack, not on sale yet

static var path := "user://wallet.cfg"   # scripts that try things point this elsewhere
static var _cfg: ConfigFile


static func file() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(path)
		if _cfg.has_section("coins") and not _cfg.has_section("tell"):      # from before anything was noted
			var n: int = coins() - GIFT
			for id: String in (_cfg.get_section_keys("bought") if _cfg.has_section("bought") else PackedStringArray()):
				n += price(id.get_slice("_", 0), id.substr(id.find("_") + 1))
				_note("buys", id)
			for most: Array in [["goal", GOALS_A_DAY], ["play", A_DAY], ["net", NET_WIN * NET_WINS]]:
				_note_day(most[0], clampi(n, 0, most[1]))
				n -= most[1]
	return _cfg


## Everything gone, as on a new device.
static func wipe() -> void:
	file().clear()
	save()


# ---- for the server --------------------------------------------------------------------
static func _note_day(kind: String, n: int) -> void:
	var days: Dictionary = file().get_value("tell", "days", {}).duplicate(true)
	var today := Time.get_date_string_from_system()
	var d: Dictionary = days.get_or_add(today, {})
	d[kind] = d.get(kind, 0) + n
	file().set_value("tell", "days", days)


## `list`: "cups" or "buys".
static func _note(list: String, what: Variant) -> void:
	file().set_value("tell", list, file().get_value("tell", list, []) + [what])


static func untold() -> bool:
	return file().has_section("telling") or ["days", "cups", "buys"].any(func(k): return not file().get_value("tell", k, []).is_empty())


## What the server has not confirmed. The same again, under the same number, until it has: it
## counts each number once.
static func telling() -> Dictionary:
	var f := file()
	if not f.has_section("telling") and untold():
		f.set_value("telling", "batch", Crypto.new().generate_random_bytes(16).hex_encode())
		for k in ["days", "cups", "buys"]:
			f.set_value("telling", k, f.get_value("tell", k, {} if k == "days" else []))
			f.set_value("tell", k, {} if k == "days" else [])
		save()
	var out := {}
	if f.has_section("telling"):
		for k in f.get_section_keys("telling"):
			out[k] = f.get_value("telling", k)
	return out


## The server's count, and on top of it what has come since it was asked.
static func told(have: int, bought: Array) -> void:
	var f := file()
	for s in ["telling", "bought"]:
		if f.has_section(s):
			f.erase_section(s)
	for d: Dictionary in f.get_value("tell", "days", {}).values():
		for k in d:
			have += d[k]
	for c: int in f.get_value("tell", "cups", []):
		have += Earnings.CUP[c]
	for id: String in f.get_value("tell", "buys", []):
		have -= price(id.get_slice("_", 0), id.substr(id.find("_") + 1))
		bought = bought + [id]
	for id: String in bought:
		f.set_value("bought", id, true)
	_add(have - coins())


static func save() -> void:
	file().save(path)


static func coins() -> int:
	return file().get_value("coins", "have", GIFT)


static func _add(n: int) -> void:
	file().set_value("coins", "have", coins() + n)
	save()
	var tree := Engine.get_main_loop() as SceneTree
	if tree:
		tree.call_group("coins", "queue_redraw")


static func _earn(kind: String, n: int) -> int:
	if n > 0:
		_note_day(kind, n)
		_add(n)
	return n


## For a rack or a match, up to what a day gives; returns what it came to.
static func earn_playing(n: int) -> int:
	return _earn("play", _of_today("played", n, A_DAY))


static func earn_online() -> int:
	return _earn("net", NET_WIN * _of_today("net", 1, NET_WINS))


static func earn_goal(n: int) -> int:
	return _earn("goal", _of_today("goal", n, GOALS_A_DAY))


## For the first title.
static func earn_cup(cup: int, n: int) -> int:
	_note("cups", cup)
	_add(n)
	return n


## Counts `n` more under `what` today; returns how much of it is still within `most`.
static func _of_today(what: String, n: int, most: int) -> int:
	var f := file()
	var today := Time.get_date_string_from_system()
	if f.get_value("today", "date", "") != today:
		f.set_value("today", "date", today)
		f.set_value("today", "played", 0)
		f.set_value("today", "net", 0)
		f.set_value("today", "goal", 0)
	var had: int = f.get_value("today", what, 0)
	var more := clampi(most - had, 0, n)
	f.set_value("today", what, had + more)
	return more


# ---- what they buy ---------------------------------------------------------------
## 0: not for coins.
static func price(kind: String, id: String) -> int:
	return PRICES[kind].get(id, 0)


static func owned(kind: String, id: String) -> bool:
	if price(kind, id) > 0:
		return file().get_value("bought", kind + "_" + id, false)
	return Cup.owned(kind, id) and not (kind == "cue" and id in PACK)


static func buy(kind: String, id: String) -> bool:
	var cost := price(kind, id)
	if cost == 0 or owned(kind, id) or coins() < cost:
		return false
	file().set_value("bought", kind + "_" + id, true)
	_note("buys", kind + "_" + id)
	if kind == "cue" and target() == id:
		file().set_value("coins", "target", "")
	_add(-cost)
	return true


## The cue being saved for, "" for none.
static func target() -> String:
	var id: String = file().get_value("coins", "target", "")
	return id if price("cue", id) > 0 and not owned("cue", id) else ""


static func aim_for(id: String) -> void:
	file().set_value("coins", "target", id)
	save()


## 1200 as one writes it.
static func number(n: int) -> String:
	return str(n) if n < 1000 else "%d%s%03d" % [n / 1000, "," if Lang.english else ".", n % 1000]
