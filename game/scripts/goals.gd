# Copyright (c) 2026 Bida Sim fork authors.
#
# goals.gd — three things to go for, always. One that is reached pays its coins and another
# takes its place at once. They never run out of time: nothing is lost by staying away. One
# that does not suit can be changed for another. Only matches against the computer count.
class_name Goals
extends RefCounted

const OPEN := 3
# what to say, then [how many, coins] from the easy one up
const KINDS := {
	"racks": ["Thắng %d ván", [3, 20], [6, 35]],
	"clean": ["Thắng %d ván mà không phạm lỗi", [1, 20], [3, 45]],
	"run": ["Ăn %d bi trong một lượt", [3, 20], [5, 45]],
	"break": ["Phá có bi vào lỗ %d lần", [3, 20], [6, 35]],
	"pots": ["Đánh vào %d bi", [25, 20], [50, 35]],
	"match": ["Thắng %d trận", [1, 25], [3, 60]],
	"out": ["Dọn bàn một lượt %d lần", [1, 60]],
	"back": ["Bị dẫn 2 ván rồi thắng ngược %d trận", [1, 60]],
	"cup": ["Thắng %d trận trong giải", [1, 30], [3, 60]],
	"level": ["Thắng máy mức %s", [1, 0]],
	"cue": ["Thắng 3 ván bằng cơ %s", [3, 30]],
}
const LEVEL_COINS := [25, 30, 40, 55, 70]


## [{kind, goal, coins, have, arg}, ...]
static func open() -> Array:
	var f := Wallet.file()
	var list: Array = f.get_value("goals", "open", [])
	list = list.filter(func(g): return g.get("kind", "") in KINDS)
	if list.size() < OPEN:
		while list.size() < OPEN:
			list.append(_new(list))
		_keep(list)
	return list


static func _keep(list: Array) -> void:
	Wallet.file().set_value("goals", "open", list)
	Wallet.save()


static func text(g: Dictionary) -> String:
	var what: String = Lang.t(KINDS[g["kind"]][0])
	match g["kind"]:
		"level": return what % str(Lang.t(AiPlayer.NAMES[g["arg"] - 1])).to_lower()
		"cue": return what % CueParts.name_of(g["arg"])
	return what % g["goal"]


## Another one, of a kind that is not among `list` and is not `but`. The first few are easy.
static func _new(list: Array, but := "") -> Dictionary:
	var spare: Array = CueParts.CUES.map(func(c): return c[0]).filter(func(id): return CueParts.owned(id) and id != CueParts.chosen())
	var done: int = Wallet.file().get_value("goals", "done", 0)
	var out: Array = list.map(func(g): return g["kind"]) + [but]
	if spare.is_empty():
		out.append("cue")
	if done < 4:
		out += ["out", "back"]
	var kinds: Array = KINDS.keys().filter(func(k): return not k in out)
	var kind: String = kinds.pick_random()
	var sizes: Array = KINDS[kind].slice(1)
	var size: Array = sizes[0] if done < 4 else sizes.pick_random()
	var g := {"kind": kind, "goal": size[0], "coins": size[1], "have": 0, "arg": null}
	if kind == "level":
		g["arg"] = clampi(GameSettings.read("match/ai_level") + (randi() % 2 if done >= 4 else 0), 1, AiPlayer.NAMES.size())
		g["coins"] = LEVEL_COINS[g["arg"] - 1]
	elif kind == "cue":
		g["arg"] = spare.pick_random()
	return g


## The player would rather have another than number `i`.
static func swap(i: int) -> void:
	var list := open()
	list[i] = _new(list, list[i]["kind"])
	_keep(list)


## `by` more towards the goals of this kind; with `most`, `by` is the best there has been and
## is not added up. Returns the ones reached: [[text, coins], ...], already paid.
static func step(kind: String, by := 1, most := false, arg: Variant = null) -> Array:
	var list := open()
	var out := []
	var moved := false
	for i in list.size():
		var g: Dictionary = list[i]
		if g["kind"] != kind or (kind == "level" and arg < g["arg"]) or (kind == "cue" and arg != g["arg"]):
			continue
		var have: int = maxi(g["have"], by) if most else g["have"] + by
		moved = moved or have != g["have"]
		g["have"] = have
		if have >= g["goal"]:
			out.append([text(g), Wallet.earn_goal(g["coins"])])
			Wallet.file().set_value("goals", "done", Wallet.file().get_value("goals", "done", 0) + 1)
			list[i] = _new(list, kind)
	if moved:
		_keep(list)
	return out
