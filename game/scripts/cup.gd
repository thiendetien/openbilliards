# Copyright (c) 2026 Bida Sim fork authors.
#
# cup.gd — offline knock-out tournaments: eight players, three rounds, each cup
# harder than the last. Winning one opens the next and gives its prizes. The cup
# being played survives closing the game; a match left half way starts over. Each cup has its
# own draw, so that two can be under way, and its own hall, which the player does not choose.
class_name Cup
extends RefCounted

# levels: how good the opponent is in each round (AiPlayer.NAMES, from 1).
# hall: ClothPicker.HALLS. cues / cloths: the prizes, by id (CueParts.CUES, ClothPicker.COLORS).
const CUPS := [
	{"name": "Giải quán", "hall": "studio", "race": 3, "levels": [1, 1, 2], "cues": ["mahogany"]},
	{"name": "Giải quận", "hall": "red", "race": 3, "levels": [1, 2, 3], "cues": ["night"]},
	{"name": "Giải thành phố", "hall": "club", "race": 5, "levels": [2, 3, 3], "cues": ["ash"], "cloths": ["purple"]},
	{"name": "Giải toàn quốc", "hall": "emerald", "race": 5, "levels": [3, 4, 4], "cues": ["jade", "royal"]},
	{"name": "Giải vô địch", "hall": "hanoi", "race": 7, "levels": [4, 5, 5], "cues": ["gold", "dragon"], "cloths": ["teal"]},
]
const ROUNDS := ["Tứ kết", "Bán kết", "Chung kết"]
const PEOPLE := [
	"Tư Râu", "Út Lì", "Hải Đêm", "Minh Kính", "Tám Thợ", "Khoa Lặng", "Bình Gió", "Dũng Chậm",
	"Long Xoáy", "Phúc Băng", "Quân Cắt", "Sáu Phấn", "Trí Tính", "Vinh Kéo", "Nam Đẩy",
]

static var path := "user://cups.cfg"   # the tests point this elsewhere
static var _cfg: ConfigFile


static func _file() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(path)
		var old: Dictionary = _cfg.get_value("now", "run", {})      # from when there was one draw for all
		if not old.is_empty():
			_cfg.set_value("now", "cup", old["cup"])
			_cfg.set_value("runs", str(old["cup"]), old)
			_cfg.set_value("now", "run", {})
	return _cfg


## None won, none under way.
static func wipe() -> void:
	_file().clear()
	_file().save(path)


static func wins(cup: int) -> int:
	return _file().get_value("won", str(cup), 0)


static func open(cup: int) -> bool:
	return cup == 0 or wins(cup - 1) > 0 or Wallet.full


## The cup that gives this prize, -1 when it is free from the start.
static func giving(kind: String, id: String) -> int:
	for i in CUPS.size():
		if id in CUPS[i].get(kind + "s", []):
			return i
	return -1


static func owned(kind: String, id: String) -> bool:
	var i := giving(kind, id)
	return i < 0 or wins(i) > 0


static func prizes(cup: int) -> String:
	var c: Dictionary = CUPS[cup]
	var out: Array = c["cues"].map(func(id): return Lang.t("cơ %s (%d\u00a0sao)") % [CueParts.name_of(id), CueParts.stars_of(id)])
	for id in c.get("cloths", []):
		out.append(Lang.t("nỉ %s") % Lang.t(ClothPicker.COLORS[ClothPicker.index_of(id)][1]))
	return ", ".join(out)


## The cup being looked at or played ({} for none): {cup, round, people: [[name, level] × 8],
## rounds: [[[a, b, score a, score b], ...], ...]}. Seat 0 is the player; scores
## are -1 until the match is played.
static func current() -> Dictionary:
	return run_of(_file().get_value("now", "cup", -1))


## How far this cup has got; {}: not entered.
static func run_of(cup: int) -> Dictionary:
	return _file().get_value("runs", str(cup), {})


## Entered, and neither won nor lost.
static func under_way(cup: int) -> bool:
	var run := run_of(cup)
	return not run.is_empty() and not run.has("out")


## Back to a cup that is under way.
static func take(cup: int) -> void:
	_file().set_value("now", "cup", cup)
	_file().save(path)


static func _save(run: Dictionary) -> void:
	_file().set_value("runs", str(run["cup"]), run)
	take(run["cup"])


static func leave() -> void:
	var run := current()
	if not run.is_empty():
		_file().set_value("runs", str(run["cup"]), {})
	take(-1)


## The trophy itself, on nothing (tools/blender/trophy.py).
static func picture(cup: int) -> Texture2D:
	return load("res://assets/cups/%d.webp" % cup)


static func enter(cup: int) -> void:
	var names := PEOPLE.duplicate()
	names.shuffle()
	var levels: Array = CUPS[cup]["levels"]
	var people := [["", 0]]
	for r in 3:   # seats 1 · 2-3 · 4-7: whoever comes out of each group meets the player in round r
		var group := []
		for i in 1 << r:
			group.append(levels[r] if i == 0 else maxi(1, levels[r] - randi_range(0, 2)))
		group.shuffle()
		for level in group:
			people.append([names.pop_back(), level])
	_save({"cup": cup, "round": 0, "people": people, "rounds": [_pairs([0, 1, 2, 3, 4, 5, 6, 7])]})


static func _pairs(seats: Array) -> Array:
	var out := []
	for i in range(0, seats.size(), 2):
		out.append([seats[i], seats[i + 1], -1, -1])
	return out


## Whom the player meets now: [name, level].
static func opponent() -> Array:
	var run := current()
	return run["people"][run["rounds"][run["round"]][0][1]]


## How it has gone with them so far: [matches won, matches lost, who won the last (0: the player)].
static func met(who: String) -> Array:
	return (_file().get_value("met", who, [0, 0, 0]) as Array).duplicate()


## The player's match is over. The others play theirs; returns true for the title.
static func report(mine: int, theirs: int) -> bool:
	var run := current()
	var race: int = CUPS[run["cup"]]["race"]
	var matches: Array = run["rounds"][run["round"]]
	matches[0][2] = mine
	matches[0][3] = theirs
	var foe: String = run["people"][matches[0][1]][0]
	var before := met(foe)
	before[0 if mine > theirs else 1] += 1
	before[2] = 0 if mine > theirs else 1
	_file().set_value("met", foe, before)
	var through := [0 if mine > theirs else matches[0][1]]
	for m in matches.slice(1):
		# the stronger goes through, so each round is as hard as the cup says
		var a: int = run["people"][m[0]][1]
		var b: int = run["people"][m[1]][1]
		var first := a > b or (a == b and randf() < 0.5)
		var lost := clampi(race - 1 - absi(a - b) - randi_range(0, 1), 0, race - 1)
		m[2] = race if first else lost
		m[3] = lost if first else race
		through.append(m[0] if first else m[1])
	if mine < theirs:
		run["out"] = true
	elif through.size() == 1:
		run["out"] = false
		_file().set_value("won", str(run["cup"]), wins(run["cup"]) + 1)
	else:
		run["round"] += 1
		run["rounds"].append(_pairs(through))
	_save(run)
	return run.get("out", true) == false


## Knocked out or champion: nothing left to play.
static func finished() -> bool:
	return current().has("out")
