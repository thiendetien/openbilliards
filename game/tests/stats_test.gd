# Copyright (c) 2026 Bida Sim fork authors.
#
# godot --headless --path game --script res://tests/stats_test.gd
extends SceneTree

var bad := 0


func check(what: String, got: Variant, want: Variant) -> void:
	print("ok   " if got == want else "FAIL ", what, ": ", got)
	bad += 0 if got == want else 1


func r(potted: Array, winner := -1, fouls := []) -> Dictionary:
	return {"potted": potted, "winner": winner, "fouls": fouls}


func _init() -> void:
	Stats.path = "user://stats_test.cfg"
	Stats.reset()
	var s := Stats.new()
	check("no tries yet", Stats.rate("pots", "shots"), "–")
	s.start_rack()                      # break and run
	s.shot(true, true, false, r([3]))
	s.shot(true, false, false, r([1, 2]))
	s.shot(true, false, false, r([9], 0))
	s.start_rack()                      # they break dry, I run out
	s.shot(false, true, false, r([]))
	s.shot(true, false, false, r([1, 9], 0))
	s.start_rack()                      # two visits: a win, not a run-out
	s.shot(true, true, false, r([]))
	s.shot(false, false, false, r([1]))
	s.shot(false, false, false, r([]))
	s.shot(true, false, true, r([]))    # a push is not a try
	s.shot(true, false, false, r([2], -1, ["scratch"]))
	s.shot(false, false, false, r([]))
	s.shot(true, false, false, r([9], 0))
	s.start_rack()                      # they win
	s.shot(false, true, false, r([9], 1))
	check("racks", [Stats.n("racks_won"), Stats.n("racks")], [3, 4])
	check("run-outs, of them from my break", [Stats.n("run_outs"), Stats.n("break_runs")], [2, 1])
	check("pots / tries", [Stats.n("pots"), Stats.n("shots")], [4, 5])
	check("breaks", [Stats.n("break_pots"), Stats.n("breaks")], [1, 2])
	check("best visit", Stats.n("best_run"), 4)
	check("fouls", Stats.n("fouls"), 1)
	for won in [true, true, false, true]:
		s.match_over(won, 2)
	check("streak now, best", [Stats.n("streak"), Stats.n("best_streak")], [1, 2])
	check("by level", [Stats.n("won_2"), Stats.n("matches_2")], [3, 4])
	check("kept on disk", ConfigFile.new().load(Stats.path), OK)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Stats.path))
	print("stats_test: ", "all ok" if bad == 0 else "%d FAILED" % bad)
	quit(bad)
