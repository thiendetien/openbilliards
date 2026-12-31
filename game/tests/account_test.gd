# Copyright (c) 2026 Bida Sim fork authors.
#
# What two devices have done, put together (account.gd). The server: node relay/test.mjs
# godot --headless --path game --script res://tests/account_test.gd
extends SceneTree
var bad := 0


func ok(what: String, good: bool) -> void:
	print("ok   " if good else "FAIL ", what)
	bad += 0 if good else 1


func _init() -> void:
	var base := {"stats": {"racks": 10, "best_run": 4, "streak": 2}, "won": {"0": 1}, "runs": {"1": {"round": 1}}, "cues": {"ebony": {"racks": 5, "run": 3, "cups": [0]}},
		"goals": {"done": 2, "open": ["a"]}, "me": {"name": "Tí", "cue": "ebony", "target": ""}, "best": {"solo/best": 4, "drill/row": 5}}
	var mine := base.duplicate(true)
	var theirs := base.duplicate(true)
	ok("nothing new", Account.merge(base, mine, theirs) == base)
	mine["stats"] = {"racks": 13, "best_run": 6, "streak": 0}
	theirs["stats"] = {"racks": 12, "best_run": 5, "streak": 2, "won": 1}
	mine["cues"]["ebony"] = {"racks": 7, "run": 3, "cups": [0, 2]}
	theirs["cues"]["ebony"] = {"racks": 6, "run": 5, "cups": [0, 1]}
	theirs["cues"]["azure"] = {"racks": 1}
	mine["best"]["solo/best"] = 3
	theirs["me"]["name"] = "Tèo"
	mine["runs"]["1"] = {}
	mine["goals"]["done"] = 3
	var m := Account.merge(base, mine, theirs)
	ok("racks of both", m["stats"] == {"racks": 15, "best_run": 6, "streak": 0, "won": 1})
	ok("the story of a cue", m["cues"]["ebony"] == {"racks": 8, "run": 5, "cups": [0, 1, 2]} and m["cues"]["azure"]["racks"] == 1)
	ok("what only one has changed", m["me"]["name"] == "Tèo" and m["runs"]["1"] == {} and m["goals"]["done"] == 3 and m["best"]["solo/best"] == 3)
	ok("there and back changes nothing", Account.merge(theirs, m, theirs) == m)
	mine = base.duplicate(true)
	mine["stats"] = {}
	ok("cleared stays cleared", Account.merge(base, mine, base)["stats"]["racks"] == 0 and Account.merge(base, mine, base)["stats"]["best_run"] == 0)
	m = Account.merge({}, {"stats": {"racks": 3}, "me": {"name": "", "cue": "ebony"}}, base)
	ok("a guest's play is added to the account", m["stats"]["racks"] == 13 and m["me"]["name"] == "Tí" and m["won"] == {"0": 1})
	ok("the first device brings its own", Account.merge({}, base, {}) == base)
	ok("whole numbers", Account.whole(JSON.parse_string('{"a": [1, 2.5]}')) == {"a": [1, 2.5]} and Account.whole(1.0) is int)
	print("bad ", bad)
	quit(1 if bad else 0)
