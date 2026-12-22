# Copyright (c) 2026 Bida Sim fork authors.
#
# tutorial_test.gd — plays the tutorial through (with a mistake on the way), then
# checks two-finger zoom, fine aiming and the tools.
#   godot --path game --script res://tests/tutorial_test.gd   (needs a window)
extends SceneTree

var bad := 0
var main


func check(what: String, ok: bool) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		bad += 1


func wait_for(cond: Callable, secs := 40.0) -> bool:
	var until := Time.get_ticks_msec() + secs * 1000.0
	while Time.get_ticks_msec() < until:
		if cond.call():
			return true
		await process_frame
	return false


func _init() -> void:
	Engine.time_scale = 4.0
	var taught = GameSettings.read("game/taught")
	main = load("res://scenes/main.tscn").instantiate()
	main.args["touch"] = "1"
	root.add_child(main)
	if not await wait_for(func(): return main.menu != null and main.menu.is_open(), 15.0):
		print("FAIL  the game did not start")
		quit(1)
		return
	main.set_process_unhandled_input(false)   # the real mouse stays out of it
	main._play({"mode": "practice", "drill": "lesson"})
	var t: Tutorial = main.tutorial
	check("the tutorial runs", main.practice == t and t.attempt == 0)
	check("the aim starts off the ball", absf(main.phi - atan2(0.891, 0.454)) > 0.05)

	# the finger's speed sets how fine it aims
	main._finger_speed = 0.0
	main._finger_at = 0.0
	var slow: float = main._finger_gain(1.0)
	main._finger_speed = 2000.0
	main._finger_at = Time.get_ticks_usec() / 1e6
	check("a slow finger aims finer", slow < 0.2 and main._finger_gain(20.0) > 0.9)
	main.face_btn.pressed.emit()
	check("a tool opens its sheet", main.spin_widget.visible and not main.elev_sheet.visible)
	main.elev_btn.pressed.emit()
	check("and only one at a time", main.elev_sheet.visible and not main.spin_widget.visible)
	var back: float = main.aim_back
	for f in [[0, Vector2(500, 300)], [1, Vector2(700, 300)]]:
		var down := InputEventScreenTouch.new()
		down.index = f[0]
		down.position = f[1]
		down.pressed = true
		main._on_fingers(down)
	var move := InputEventScreenDrag.new()
	move.index = 1
	move.position = Vector2(800, 300)
	move.relative = Vector2(100, 0)
	main._on_fingers(move)
	check("touching the table puts the sheet away", not main.elev_sheet.visible)
	check("spreading two fingers zooms in", main.aim_back < back)
	for i in 2:
		var up := InputEventScreenTouch.new()
		up.index = i
		main._on_fingers(up)
	check("the view goes back when they lift", main._fingers.is_empty() and main.look_yaw == 0.0)

	main._aim_at_ball(1)
	check("aiming at the ball ends lesson 1", await wait_for(func(): return t.attempt == 1))
	main.phi += 1.0
	main._fire(1.0)
	await wait_for(func(): return main.state == main.State.WAIT)
	check("a miss repeats the lesson", t.attempt == 1)
	await wait_for(func(): return main.state == main.State.AIM)
	main._aim_at_ball(1)
	main._fire(2.5)
	check("a hit goes on", await wait_for(func(): return t.attempt == 2 and main.state == main.State.AIM))
	main._fire(2.5)
	await wait_for(func(): return main.state == main.State.WAIT)
	check("a centre hit is no draw shot", t.attempt == 2)
	await wait_for(func(): return main.state == main.State.AIM)
	main.spin_widget.set_spin(0.0, -0.5)
	main._fire(3.0)
	check("a draw shot goes on to ball in hand", await wait_for(func(): return t.attempt == 3 and main.state == main.State.PLACE))
	main._toggle_place()
	main._aim_at_ball(1)
	main._fire(3.0)
	check("the rules come at the end", await wait_for(func(): return main.ui.dialog_open()))
	check("remembered as done", GameSettings.read("game/taught") == true)
	main.go_home()
	check("the drills are back", main.practice == main.drills)
	GameSettings.write("game/taught", taught)
	print("%d failed" % bad)
	quit(1 if bad else 0)
