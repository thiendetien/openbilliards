# Copyright (c) 2026 Bida Sim fork authors.
#
# match_test.gd — plays a whole match of random shots through the real scene:
# every shot must be refereed, every turn must leave the table playable.
#   godot --path game --script res://tests/match_test.gd   (needs a window: the ball paint is rendered)
extends SceneTree


func _init() -> void:
	seed(7)
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	main.args["mode"] = "hotseat"
	root.add_child(main)
	while main.flow == null:
		await process_frame
	main.flow.race = 9
	var stats := {"shots": 0, "hands": 0, "pushes": 0, "racks": 0}
	var bad := 0
	while stats["shots"] < 600:
		await process_frame
		match main.state:
			main.State.PLACE:
				stats["hands"] += 1
				main._place_at(Vector2(randf_range(-0.6, 0.6), randf_range(-1.2, 1.2)))
				if main.hand == main.Hand.KITCHEN and main._cue_pos().y > -main.table_len * 0.25 + 1e-6:
					printerr("break from outside the kitchen")
					bad += 1
				main._toggle_place()
			main.State.AIM:
				if main.flow.can_push() and randf() < 0.5:
					main._toggle_push()
					stats["pushes"] += 1
				var before: String = main.flow.state
				main.phi += randf_range(-0.03, 0.03)
				main._aim_changed()
				main._fire(randf_range(1.0, 9.0))
				if main.state != main.State.PLAYBACK:
					printerr("shot refused: ", main.hud.text)
					bad += 1
					break
				stats["shots"] += 1
				main.t = main.sim.show_until() + 1.0
				await process_frame
				while main.state == main.State.PLAYBACK:
					await process_frame
				if main.flow.state == before:
					printerr("shot not refereed")
					bad += 1
				if main.sim.rest_samples()[7] == 4.0:
					printerr("no cue ball")
					bad += 1
				for id in main.flow.on_table():   # referee and table agree
					if main.sim.rest_samples()[main.ball_ids.find(int(id)) * 8 + 7] == 4.0:
						printerr("ball %d missing" % id)
						bad += 1
			main.State.WAIT:
				if main.flow.view.get("pendingDecision") != null:
					main.ui.close_dialog()
					main._answer_push(randf() < 0.5)
				else:
					stats["racks"] += 1
					main.ui.close_dialog()
					if main.flow.match_winner() >= 0:
						break
					main._start_rack()
	print("MATCH ", stats, " score ", main.flow.score, " bad ", bad)
	quit(0 if bad == 0 and main.flow.match_winner() >= 0 else 1)
