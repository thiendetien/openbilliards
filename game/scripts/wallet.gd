# Copyright (c) 2026 Bida Sim fork authors.
#
# wallet.gd — the player's coins, what they have bought with them and which cue they are
# saving for, in user://wallet.cfg. Coins come from playing (earnings.gd, goals.gd) and buy
# cues and cloths; they are never staked. Only on this device so far: nothing here stops
# somebody who edits the file.
class_name Wallet
extends RefCounted

const GIFT := 100                  # to begin with
const A_DAY := 200                 # the most that racks and matches against the computer give in a day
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
	return _cfg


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


## Gives `n` coins; returns them.
static func earn(n: int) -> int:
	_add(n)
	return n


## The same for a rack or a match, up to what a day gives; returns what it came to.
static func earn_playing(n: int) -> int:
	return earn(_of_today("played", n, A_DAY))


static func earn_online() -> int:
	return earn(NET_WIN * _of_today("net", 1, NET_WINS))


## Counts `n` more under `what` today; returns how much of it is still within `most`.
static func _of_today(what: String, n: int, most: int) -> int:
	var f := file()
	var today := Time.get_date_string_from_system()
	if f.get_value("today", "date", "") != today:
		f.set_value("today", "date", today)
		f.set_value("today", "played", 0)
		f.set_value("today", "net", 0)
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
