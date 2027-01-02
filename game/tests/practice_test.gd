# Copyright (c) 2026 Bida Sim fork authors.
#
# practice_test.gd — every drill can be begun (the kernel finds a shot that pots its first
# ball), a drill plays through to its result, and undo / free placement work.
#   godot --path game --script res://tests/practice_test.gd   (needs a window)
extends SceneTree

const POCKETS := [Vector2(0.66, 1.295), Vector2(-0.66, 1.295), Vector2(0.69, 0.0), Vector2(-0.69, 0.0), Vector2(0.66, -1.295), Vector2(-0.66, -1.295)]

var main: Node3D
var bad := 0


func check(what: String, ok: bool) -> void:
	print(what, ": ", "ok" if ok else "BAD")
	if not ok:
		bad += 1


## A shot that pots ball `id` (0: any) first and keeps the cue ball up, or {}.
func find_shot(id: int) -> Dictionary:
	var s: PackedFloat64Array = main.sim.rest_samples()
	var cue := Vector2(s[0], s[1])
	for b in main.practice._up():
		if id != 0 and b != id:
			continue
		var i: int = main.ball_ids.find(b) * 8
		var ball := Vector2(s[i], s[i + 1])
		for pocket in POCKETS:
			var ghost: Vector2 = ball - (pocket - ball).normalized() * main.ball_r * 2.0
			if (ghost - cue).normalized().dot((pocket - ball).normalized()) < 0.35:
				continue
			for v in [1.6, 2.4, 3.4]:
				for k in 13:
					var phi := (ghost - cue).angle() + deg_to_rad((k - 6) * 0.2)
					var at: PackedFloat64Array = main.sim.address(phi, 0.0, 0.0, 0.0)
					if main.sim.shoot(v, phi, deg_to_rad(at[1]), 0.0, at[0]) != "":
						continue
					var e: PackedFloat64Array = main.sim.sample(main.sim.show_until() + 0.1)
					if e[7] != 4.0 and e[i + 7] == 4.0 and main.sim.first_hit() == b:
						return {"v": v, "phi": phi}
	return {}


func _init() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	while main.state != main.State.MENU:
		await process_frame
	# every pattern lies clear of the rails and of itself, and its first ball can be potted
	for d in Practice.DRILLS:
		var clear := true
		var all: Array = d["balls"] + ([d["cue"]] if d.has("cue") else [])
		for i in all.size():
			clear = clear and absf(all[i].x) < 0.60 and absf(all[i].y) < 1.24
			for j in i:
				clear = clear and all[i].distance_to(all[j]) > main.ball_r * 2.2
		check("drill %s lies clear" % d["id"], clear)
		main.practice.start(d["id"])
		check("drill %s, a first shot" % d["id"], not find_shot(1 if d["order"] else 0).is_empty())

	# free practice: two shots, then back twice
	main._play({"mode": "practice"})
	var before: PackedFloat64Array = main.sim.rest_samples()
	Engine.time_scale = 12.0
	check("break cue for a fresh rack", main.cue_id == "break")
	for v in [7.0, 2.0]:
		main._fire(v)
		while main.state == main.State.PLAYBACK:
			await process_frame
	main.undo()
	main.undo()
	check("undo", main.sim.rest_samples() == before and main.state == main.State.AIM)

	check("undo hands the break cue back", main.cue_id == "break")
	main.choose_cue("play")
	check("break with the playing cue", main.cue_id == "play")
	main.choose_cue("break")
	main._fire(6.0)
	while main.state == main.State.PLAYBACK:
		await process_frame
	check("then the playing cue", main.cue_id == "play")

	# over a ball with the jump cue, then the usual cue comes back, level
	main.practice._lay({1: Vector2(0.0, -0.6)}, Vector2(0.0, -0.9))
	main.phi = PI * 0.5
	main._begin_aim()
	main.elev_slider.value = 3.0
	main.spin_widget.set_spin(0.0, 0.0)
	main.choose_cue("jump")
	check("jump cue is raised", main.cue_id == "jump" and main.elev_deg == main.JUMP_ELEV)
	main._fire(3.5)
	var ball: PackedFloat64Array = main.sim.sample(0.4)
	check("it jumps the ball", ball[1] > -0.5 and is_equal_approx(ball[main.ball_ids.find(1) * 8 + 1], -0.6))
	while main.state == main.State.PLAYBACK:
		await process_frame
	check("back to the playing cue, level again", main.cue_id == "play" and main.elev_deg == 0.0)

	for k in 3:
		var ev := InputEventKey.new()
		ev.keycode = [KEY_1, KEY_2, KEY_3][k]
		ev.pressed = true
		main._on_key(ev)
		check("key %d" % (k + 1), main.cue_id == ["play", "break", "jump"][k])
	main.choose_cue("play")

	# against the rail the tip goes up the ball, and only a raised cue brings it down
	main.practice._lay({1: Vector2(0.3, 0.5)}, Vector2(-0.6055, 0.5))
	main.phi = 0.0
	main._begin_aim()
	main.elev_slider.value = 0.0
	main.spin_widget.set_spin(0.0, 0.0)
	var up: float = main.tip_b
	main.elev_slider.value = 60.0
	check("against the rail the tip is at %.2f, cue raised: %.2f" % [up, main.tip_b], up > 0.5 and main.tip_b == 0.0)
	main.elev_slider.value = 0.0
	main.spin_widget.set_spin(0.0, -0.3)
	check("a tip put low there raises the cue by itself: %.0f" % main._theta_deg(), is_equal_approx(main.tip_b, -0.3) and main._theta_deg() > 15.0)
	main.spin_widget.set_spin(0.0, 0.0)
	check("and left alone again the cue is level", main.tip_b == up and main._theta_deg() < 6.0)
	main._fresh_rack()
	main._begin_aim()

	# 9 ball alone: run a shot on to its end, then take it back, score and all
	main._play({"mode": "solo"})
	main._toggle_place()
	var lay: PackedFloat64Array = main.sim.rest_samples()
	var score := str(main.flow.keep())
	main._fire(6.0)
	while main.t < 0.2:
		await process_frame
	var ends: float = main.sim.show_until()
	main.skip()
	var frames := 0
	while main.state == main.State.PLAYBACK and frames < 2000:
		frames += 1
		await process_frame
	check("skipped a shot of %.1f s in %d frames" % [ends, frames], main.state != main.State.PLAYBACK and main.shot_count > 0)
	main.undo()
	check("the shot alone is taken back", main.sim.rest_samples() == lay and str(main.flow.keep()) == score and main.helped)
	main._play({"mode": "practice"})

	# free placement
	main._toggle_edit()
	main.editor._pick(Vector2(main.ball_nodes[1].position.x, main.ball_nodes[1].position.y))
	main.editor._drag(Vector2(0.3, 0.1))
	var p: Vector3 = main.ball_nodes[1].position
	check("drag", main.state == main.State.EDIT and Vector2(p.x, p.y).distance_to(Vector2(0.3, 0.1)) < 1e-4)
	main._toggle_edit()

	# a whole drill: one ball in each try, then a miss
	var old := Practice.best("ring")
	main.practice.start("ring")
	while not main.ui.dialog_open():
		if main.state == main.State.AIM:
			var shot := find_shot(1) if main.practice._up().size() == 8 else {"v": 0.3, "phi": main.phi}
			main.phi = shot["phi"]
			main.spin_a = 0.0
			main.spin_b = 0.0
			main._fire(shot["v"])
		await process_frame
	check("one ball a try scores %d" % main.practice.points, main.practice.points == Practice.TRIES)
	GameSettings.write("drill/ring", old)
	quit(1 if bad else 0)
