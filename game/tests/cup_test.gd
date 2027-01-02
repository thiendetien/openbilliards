# Copyright (c) 2026 Bida Sim fork authors.
#
# godot --headless --path game --script res://tests/cup_test.gd
extends SceneTree

var bad := 0


func check(what: String, ok: bool) -> void:
	print("ok   " if ok else "FAIL ", what)
	bad += 0 if ok else 1


func _init() -> void:
	Cup.path = "user://cups_test.cfg"
	Cup._file().clear()
	check("only the first cup is open", Cup.open(0) and not Cup.open(1))
	check("prizes are locked, the rest is not", not Cup.owned("cue", "mahogany") and not Cup.owned("cue", "royal") and not Cup.owned("cue", "dragon") and Cup.owned("cue", "ebony") and Cup.owned("cloth", "green"))
	var fair := true
	var sound := true
	for i in Cup.CUPS.size():
		for again in 50:
			Cup.enter(i)
			var race: int = Cup.CUPS[i]["race"]
			for r in 3:
				fair = fair and Cup.opponent()[1] == Cup.CUPS[i]["levels"][r]
				var title := Cup.report(race, 1)
				sound = sound and title == (r == 2)
				for m in Cup.current()["rounds"][r]:
					sound = sound and maxi(m[2], m[3]) == race and mini(m[2], m[3]) in range(race)
	check("each round is as hard as the cup says", fair)
	check("every match has one winner, the title comes in the final", sound)
	check("winning opens the next cup and the prizes", Cup.open(4) and Cup.owned("cue", "gold") and Cup.owned("cue", "royal") and Cup.owned("cue", "dragon") and Cup.owned("cloth", "teal"))
	var before := Cup.wins(0)
	Cup.enter(0)
	Cup.report(1, 3)
	check("a loss ends it", Cup.finished() and Cup.current()["out"] and Cup.wins(0) == before)
	Cup.enter(1)
	Cup.report(3, 0)
	var was := Cup.current().duplicate(true)
	Cup._cfg = null
	check("the draw survives a restart", Cup.current() == was and Cup.current()["round"] == 1)
	Cup.enter(2)
	Cup.take(1)
	check("two cups at once, each with its own draw", Cup.under_way(1) and Cup.under_way(2) and Cup.current() == was)
	Cup.leave()
	check("leaving one keeps the other", not Cup.under_way(1) and Cup.under_way(2) and Cup.current().is_empty())
	for c in Cup.CUPS:
		check("hall exists: " + c["hall"], ClothPicker.HALLS.has(c["hall"]))
		for id in c["cues"]:
			check("prize exists: " + id, CueParts.CUES.any(func(d): return d[0] == id))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Cup.path))
	print("cup_test: ", "all ok" if bad == 0 else "%d FAILED" % bad)
	quit(bad)
