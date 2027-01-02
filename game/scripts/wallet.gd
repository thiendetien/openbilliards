# Copyright (c) 2026 Bida Sim fork authors.
#
# wallet.gd — the player's coins and what they have bought with them, in user://wallet.cfg. Coins come from playing (earnings.gd) and buy
# cues and cloths; they are never staked. What has come and gone is noted by the day, for the
# server to count again when the player is signed in (account.gd): there its number holds, not
# the one in this file.
class_name Wallet
extends RefCounted

const GIFT := 100                  # to begin with
const A_DAY := 300                 # the most that racks and matches give in a day, online or not; a cup comes on top
const DAYS := 60                   # so long it is kept what each day gave
const PRICES := {
	"cue": {"azure": 300, "emerald": 500, "lagoon": 800, "lotus": 1200, "lava": 1200, "amethyst": 1800, "brocade": 1800},
	"cloth": {"charcoal": 120, "slate": 120, "powder_blue": 120, "electric_blue": 120, "burgundy": 120, "camel": 120},
}
const PACK := ["bronze_drum", "abalone", "carved"]      # cues that no coins buy: they come with the large pack (packs.gd)

static var path := "user://wallet.cfg"   # scripts that try things point this elsewhere
static var _cfg: ConfigFile
# For trying things out (tools/trial.mjs, --full): everything is theirs. Never in a build that is given away.
static var full := OS.has_feature("editor") and "--full" in OS.get_cmdline_user_args()


static func file() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(path)
		if _cfg.has_section("coins") and not _cfg.has_section("tell"):      # from before anything was noted
			var n: int = coins() - GIFT
			for id: String in (_cfg.get_section_keys("bought") if _cfg.has_section("bought") else PackedStringArray()):
				n += price(id.get_slice("_", 0), id.substr(id.find("_") + 1))
				_note("buys", id)
			_note_day(clampi(n, 0, A_DAY))
	return _cfg


## Everything gone, as on a new device.
static func wipe() -> void:
	file().clear()
	save()


# ---- for the server --------------------------------------------------------------------
static func _note_day(n: int) -> void:
	var days: Dictionary = file().get_value("tell", "days", {}).duplicate(true)
	var d: Dictionary = days.get_or_add(_today(), {})
	d["play"] = d.get("play", 0) + n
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


## The server's count, and on top of it what has come since it was asked. `days`: what the last ones have
## given on all devices together.
static func told(have: int, bought: Array, days := {}) -> void:
	var f := file()
	for s in ["telling", "bought"]:
		if f.has_section(s):
			f.erase_section(s)
	var given: Dictionary = f.get_value("paid", "days", {}).duplicate()
	var since: Dictionary = f.get_value("tell", "days", {})
	for d: String in days:
		given[d] = int(days[d])
	for d: String in since:
		for n: int in since[d].values():
			have += n
			if days.has(d):
				given[d] += n
	f.set_value("paid", "days", given)
	for c: int in f.get_value("tell", "cups", []):
		have += Earnings.CUP[c]
	for id: String in f.get_value("tell", "buys", []):
		have -= price(id.get_slice("_", 0), id.substr(id.find("_") + 1))
		bought = bought + [id]
	for id: String in bought:
		f.set_value("bought", id, true)
	_add(have - coins())


## Whole or not at all: a device that dies while it writes must not take the coins with it.
static func save() -> void:
	if file().save(path + ".new") != OK or DirAccess.rename_absolute(path + ".new", path) != OK:
		file().save(path)


static func coins() -> int:
	if full:
		return 99999
	return file().get_value("coins", "have", GIFT)


static func _add(n: int) -> void:
	file().set_value("coins", "have", coins() + n)
	save()
	var tree := Engine.get_main_loop() as SceneTree
	if tree:
		tree.call_group("coins", "queue_redraw")


## For a rack or a match, up to what a day gives; returns what it came to.
static func earn(n: int) -> int:
	n = clampi(n, 0, left_today())
	if n > 0:
		var given: Dictionary = file().get_value("paid", "days", {}).duplicate()
		given[_today()] = A_DAY - left_today() + n
		while given.size() > DAYS:
			given.erase(given.keys().min())
		file().set_value("paid", "days", given)
		_note_day(n)
		_add(n)
	return n


## By the day and not since the last one: turning the clock back and forth gives no day twice.
static func left_today() -> int:
	var f := file()
	var given: Dictionary = f.get_value("paid", "days", {})
	if given.is_empty() and f.get_value("today", "date", "") == _today():        # as it was kept before
		return maxi(A_DAY - f.get_value("today", "played", 0) - f.get_value("today", "net", 0), 0)
	return maxi(A_DAY - given.get(_today(), 0), 0)


static func _today() -> String:
	return Time.get_date_string_from_system()


## For the first title.
static func earn_cup(cup: int, n: int) -> int:
	_note("cups", cup)
	_add(n)
	return n


# ---- what they buy ---------------------------------------------------------------
## 0: not for coins.
static func price(kind: String, id: String) -> int:
	return PRICES[kind].get(id, 0)


static func owned(kind: String, id: String) -> bool:
	if full or Packs.bought("all"):
		return true
	if price(kind, id) > 0:
		return file().get_value("bought", kind + "_" + id, false)
	return Cup.owned(kind, id) and not (kind == "cue" and id in PACK)


static func buy(kind: String, id: String) -> bool:
	var cost := price(kind, id)
	if cost == 0 or owned(kind, id) or coins() < cost:
		return false
	file().set_value("bought", kind + "_" + id, true)
	_note("buys", kind + "_" + id)
	_add(-cost)
	return true


## 1200 as one writes it.
static func number(n: int) -> String:
	return str(n) if n < 1000 else "%d%s%03d" % [n / 1000, "," if Lang.english else ".", n % 1000]
