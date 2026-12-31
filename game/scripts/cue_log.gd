# Copyright (c) 2026 Bida Sim fork authors.
#
# cue_log.gd — what the player has done with each of their cues: racks won, the longest run,
# the cups. The more racks, the more gold bands on its card in the shop. Kept with the coins.
class_name CueLog
extends RefCounted

const BANDS := [10, 50, 150]       # racks won for the first, the second, the third
const NAMES := ["Quen tay", "Thuần cơ", "Tri kỷ"]


static func of(id: String) -> Dictionary:
	return Wallet.file().get_value("cues", id, {})


static func _write(id: String, key: String, value: Variant) -> void:
	var log := of(id).duplicate(true)
	log[key] = value
	Wallet.file().set_value("cues", id, log)
	Wallet.save()


## Returns the name of the band this rack has earned, "" when it is none.
static func rack_won(id: String) -> String:
	var n: int = of(id).get("racks", 0) + 1
	_write(id, "racks", n)
	return NAMES[BANDS.find(n)] if n in BANDS else ""


static func run(id: String, balls: int) -> void:
	if balls > of(id).get("run", 0):
		_write(id, "run", balls)


static func title(id: String, cup: int) -> void:
	var cups: Array = of(id).get("cups", []).duplicate()
	if not cup in cups:
		cups.append(cup)
		cups.sort()
		_write(id, "cups", cups)


static func bands(id: String) -> int:
	var n: int = of(id).get("racks", 0)
	return BANDS.filter(func(b): return n >= b).size()


## In a line.
static func words(id: String) -> String:
	var log := of(id)
	var n: int = log.get("racks", 0)
	if n == 0:
		return Lang.t("Chưa thắng ván nào bằng cây này.")
	var out := Lang.t("Thắng %d ván") % n
	if log.get("run", 0) > 1:
		out += Lang.t(", dài nhất %d bi một lượt") % log["run"]
	var cups: Array = log.get("cups", [])
	if cups.size() == 1:
		out += Lang.t(". Vô địch %s") % Lang.t(Cup.CUPS[cups[0]]["name"])
	elif cups.size() > 1:
		out += Lang.t(". Vô địch %d giải") % cups.size()
	return out + "."
