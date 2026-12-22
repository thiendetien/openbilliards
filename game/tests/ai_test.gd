# Copyright (c) 2026 Bida Sim fork authors.
#
# ai_test.gd — the computer plays a match against itself through the real scene,
# speeded up; every turn must come to an end and somebody must win.
#   godot --path game --script res://tests/ai_test.gd   (needs a window: the ball paint is rendered)
extends SceneTree


func _init() -> void:
	Engine.time_scale = 12.0
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	main.args["mode"] = "ai"
	main.args["both"] = ""
	main.args["ai"] = "4"
	root.add_child(main)
	while main.flow == null:
		await process_frame
	main.set_process_unhandled_input(false)   # a key meant for another window must not pause it
	main.flow.race = 3
	Stats.path = "user://stats_test.cfg"   # seat 0 stands in for the player
	Stats.reset()
	main.stats = Stats.new()
	main.stats.start_rack()
	var racks := 0
	var idle := 0.0
	var shots := 0
	while main.flow.match_winner() < 0:
		await process_frame
		idle += root.get_process_delta_time()
		if main.shot_count > shots:
			shots = main.shot_count
			idle = 0.0
		if main.state == main.State.WAIT and main.ui.dialog_open():
			racks += 1
			if main.flow.match_winner() >= 0:
				break
			main.ui.close_dialog()
			main._start_rack()
		if idle > 90.0:
			printerr("stuck in state ", main.state, " step ", main.ai.step, " menu open ", main.menu.is_open(), " t ", main.t, " of ", main.sim.show_until())
			quit(1)
			return
	print("AI MATCH shots ", shots, " racks ", racks, " score ", main.flow.score)
	print("SEAT 0 pots ", Stats.rate("pots", "shots"), " run-outs ", Stats.n("run_outs"), " best visit ", Stats.n("best_run"))
	var counted: bool = Stats.n("racks") == racks and Stats.n("racks_won") == main.flow.score[0] and Stats.n("matches") == 1
	print("statistics: ", "ok" if counted else "BAD")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Stats.path))
	# leaving in the middle of a thought must stop it
	main.flow.score = [0, 0]
	main.ui.close_dialog()
	main._start_rack()
	main.go_home()
	for i in 60:
		await process_frame
	var ok: bool = counted and main.state == main.State.MENU and main.ai.step == 0
	print("home while thinking: ", "ok" if ok else "BAD")
	quit(0 if ok else 1)
