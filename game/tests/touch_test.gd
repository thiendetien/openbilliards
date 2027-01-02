# Copyright (c) 2026 Bida Sim fork authors.
#
# touch_test.gd — fingers on the table, on the stroke pad and on the tools, sent as the
# system sends them, so buttons, sheets and the table all get their say.
#   godot --path game --script res://tests/touch_test.gd -- --device=ipad --mode=practice
#   (needs a window; --device=iphone too; SHOTS=dir saves pictures)
extends SceneTree

var main
var pad: StrokePad
var bad := 0
var at := {}


func ok(what: String, good: bool, more := "") -> void:
	print("ok    " if good else "FAIL  ", what, "" if good else "  " + more)
	bad += 0 if good else 1


func frames(n := 2) -> void:
	for i in n:
		await process_frame


func _touch(i: int, p: Vector2, down: bool, dropped := false, twice := false) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = i
	ev.position = root.get_final_transform() * p
	ev.pressed = down
	ev.canceled = dropped
	ev.double_tap = twice
	Input.parse_input_event(ev)
	at[i] = p
	await frames()


func press(i: int, p: Vector2) -> void:
	await _touch(i, p, true)


func lift(i: int, dropped := false) -> void:
	await _touch(i, at[i], false, dropped)


func drag(i: int, by: Vector2, steps := 10) -> void:
	for k in steps:
		var ev := InputEventScreenDrag.new()
		ev.index = i
		at[i] += by / steps
		ev.position = root.get_final_transform() * at[i]
		ev.relative = root.get_final_transform().basis_xform(by / steps)
		Input.parse_input_event(ev)
		await process_frame
	await process_frame


func spread(a: Vector2, b: Vector2, by: float, steps := 8) -> void:   # two fingers, each `by` outwards
	await press(0, a)
	await press(1, b)
	var d := a.direction_to(b) * by / steps
	for k in steps:
		await drag(0, -d, 1)
		await drag(1, d, 1)


func up() -> void:
	await lift(1)
	await lift(0)


func fresh() -> void:   # the cue ball in the open, nothing in motion
	if main.state == main.State.PLAYBACK:
		main.t = main.sim.show_until() + 1.0
		await frames(4)
	main._set_aim_view(true)
	main._rerack()
	main.aim_back = 0.98
	main.view_pitch = 0.2
	await frames(3)


func shot(name: String) -> void:
	await frames(50)
	if OS.has_environment("SHOTS"):
		root.get_texture().get_image().save_png("%s/%s_%s.png" % [OS.get_environment("SHOTS"), main.args.get("device", "pc"), name])


func _init() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	while main.menu == null or main.menu.is_open() or main.state != main.State.AIM:
		await process_frame
	pad = main.stroke_pad
	root.focus_exited.connect(func(): print("      (another window took the focus: strokes in progress are dropped)"))
	await frames(5)
	var size := root.get_visible_rect().size
	var mid := Vector2(size.x * 0.42, size.y * 0.5)
	var on_pad := pad.get_global_rect()
	var grip := Vector2(on_pad.end.x - pad.GROOVE * 0.5, on_pad.position.y + 70.0)
	ok("the pad is on the screen, most of its height", root.get_visible_rect().encloses(on_pad) and on_pad.size.y > size.y * 0.65, str(on_pad))
	ok("and clear of the tools", not on_pad.intersects(main.face_btn.get_global_rect()))
	await fresh()
	await shot("aim")

	# --- one finger
	var phi: float = main.phi
	await press(0, mid)
	await drag(0, Vector2(120, 0))
	ok("a finger to the right turns the aim right", main.phi < phi - 0.02)
	phi = main.phi
	await lift(0)
	await press(0, mid)
	var tilt: float = main.view_pitch
	for k in 10:
		await drag(0, Vector2(1.5 if k % 2 else -0.6, 14), 1)
	ok("up and down tilts the view", main.view_pitch > tilt + 0.1)
	ok("and leaves the aim alone", absf(main.phi - phi) < 0.0004, "%.4f rad" % (main.phi - phi))
	await lift(0)
	await press(0, mid)
	await drag(0, Vector2(500, 0), 5)
	await lift(0)
	phi = main.phi
	await press(0, mid)
	await drag(0, Vector2(3, 0), 1)
	ok("after a swipe the next finger starts fine again", absf(main.phi - phi) < 0.0030, "%.4f rad for 3 px" % (main.phi - phi))
	await lift(0)
	phi = main.phi
	await press(0, Vector2(on_pad.position.x - 60, grip.y + 60))
	await drag(0, Vector2(60 + on_pad.size.x * 0.5, 0), 6)
	var there: float = main.phi
	await drag(0, Vector2(-40, 0), 4)
	ok("a finger that slides over the pad goes on aiming", main.phi > there + 0.001 and there < phi)
	await lift(0)

	# --- two fingers
	await fresh()
	phi = main.phi
	var back: float = main.aim_back
	await press(0, mid)
	await drag(0, Vector2(9, 2), 2)
	await press(1, mid + Vector2(200, 0))
	await drag(1, Vector2(90, 0))
	ok("spreading zooms in", main.aim_back < back * 0.8)
	ok("a pinch leaves the aim where it was", absf(main.phi - phi) < 1e-6, "%.4f rad" % (main.phi - phi))
	await lift(1)
	await drag(0, Vector2(60, 0))
	ok("the finger left over does not aim", absf(main.phi - phi) < 1e-6, "%.4f rad" % (main.phi - phi))
	await lift(0)
	await press(0, mid)
	await press(1, mid + Vector2(200, 0))
	await drag(1, main.cue_btn.get_global_rect().get_center() - at[1])
	await lift(1)
	await lift(0)
	ok("fingers lifted over a button are gone", main._fingers.is_empty(), str(main._fingers))
	main._fingers.clear()
	await fresh()
	phi = main.phi
	await spread(mid - Vector2(170, 0), mid + Vector2(170, 0), -140, 14)
	ok("pinching on past the farthest stays behind the cue", main.aim_view and main.aim_back <= main.EYE_FARTHEST)
	await up()
	ok("and keeps the aim", absf(main.phi - phi) < 1e-6)

	# --- the whole table
	await fresh()
	main._set_aim_view(false)
	await shot("table")
	var ball: Vector3 = main.ball_nodes[main.ball_ids.find(5)].global_position
	phi = main.phi + 0.3
	main.phi = phi
	await press(0, main.cam.unproject_position(ball))
	await lift(0)
	var want: Vector2 = Vector2(main.ball_nodes[main.ball_ids.find(5)].position.x, main.ball_nodes[main.ball_ids.find(5)].position.y) - main._cue_pos()
	ok("a tap on a ball aims at it", absf(angle_difference(main.phi, want.angle())) < 0.01, "%.3f" % (main.phi - want.angle()))
	phi = main.phi
	var yaw: float = main.cam_yaw
	await press(0, mid)
	await drag(0, Vector2(90, 30))
	await lift(0)
	ok("one finger turns the whole table, and does not aim", absf(main.cam_yaw - yaw) > 0.2 and absf(main.phi - phi) < 1e-6)
	main.cam_yaw = yaw
	await frames(40)
	var spot: Vector2 = main.cam.unproject_position(ball)
	await spread(spot - Vector2(80, 0), spot + Vector2(80, 0), 60)
	await frames(60)
	ok("spreading there comes closer", main.cam_dist < main.OVERVIEW * 0.7)
	ok("to what is between the fingers", main.cam.unproject_position(ball).distance_to(spot) < 40.0, str(main.cam.unproject_position(ball) - spot))
	ok("and keeps the aim", absf(main.phi - phi) < 1e-6)
	await up()

	# --- the stroke pad
	ok("only the groove takes the cue", pad._has_point(Vector2(pad.size.x - 30.0, 200.0)) and not pad._has_point(Vector2(pad.size.x - 80.0, 200.0)))
	await fresh()
	await press(0, grip)
	await drag(0, Vector2(0, on_pad.size.y * 0.31))
	await shot("pull")
	ok("half the track is half the pull", absf(pad._pull / pad.PULL_MAX - 0.5) < 0.08, "%.2f" % (pad._pull / pad.PULL_MAX))
	await drag(0, Vector2(0, -on_pad.size.y * 0.33))
	await lift(0)
	ok("pushed back up, letting go does not strike", main.state == main.State.AIM)
	await press(0, grip)
	await drag(0, Vector2(0, 150))
	await lift(0, true)
	ok("nor does a touch the system takes away", main.state == main.State.AIM and main.pull == 0.0)
	await fresh()
	await press(0, mid)
	await press(1, grip)
	await drag(1, Vector2(0, 120))
	ok("the pad works with another finger on the table", pad._pull > 0.05)
	phi = main.phi
	await drag(0, Vector2(80, 0))
	ok("which cannot turn the aim during the stroke", absf(main.phi - phi) < 1e-6, "%.4f rad" % (main.phi - phi))
	await lift(1)
	ok("letting go strikes", main.state == main.State.PLAYBACK)
	await lift(0)
	await press(0, mid)
	await drag(0, Vector2(120, 0))
	ok("while the balls run a finger looks around", absf(main.look_yaw) > 0.2)
	await lift(0)
	await press(0, grip)
	await drag(0, Vector2(0, 150))
	ok("the pad rests until the next shot", pad._pull == 0.0 and main.pull == 0.0)
	await lift(0)

	# --- ball in hand
	await fresh()
	main._toggle_place()
	await shot("place")
	var cue: Vector2 = main._cue_pos()
	for by in [Vector2(120, 0), Vector2(-150, -60), Vector2(40, 90), Vector2(0, -150)]:
		await press(0, main.cam.unproject_position(main.ball_nodes[0].global_position) + Vector2(15, 10))
		var off: Vector2 = main.cam.unproject_position(main.ball_nodes[0].global_position) - at[0]
		await drag(0, by, 15)
		await frames(20)
		var miss: Vector2 = main.cam.unproject_position(main.ball_nodes[0].global_position) - at[0] - off
		ok("the ball in hand stays under the finger, dragged %s" % by, miss.length() < 6.0, "%.0f px off" % miss.length())
		await lift(0)
		await frames(50)
	ok("and it went somewhere", main._cue_pos().distance_to(cue) > 0.03)
	var x: float = main._cue_pos().x
	await press(0, main.cam.unproject_position(main.ball_nodes[0].global_position))
	await drag(0, Vector2(20.0 - at[0].x, 0), 15)
	await frames(90)
	ok("held at the edge of the screen it goes on to the rail", absf(main._cue_pos().x) > 0.6, "x %.2f from %.2f" % [main._cue_pos().x, x])
	await lift(0)
	await frames(50)
	ok("then the view goes back behind it", absf(main.cam.unproject_position(main.ball_nodes[0].global_position).x - size.x * 0.5) < 40.0)
	phi = main.phi
	cue = main._cue_pos()
	var steep: float = main.place_pitch
	await press(0, size * Vector2(0.25, 0.4))
	await drag(0, Vector2(80, 60))
	await lift(0)
	ok("beside it the finger looks round it", absf(main.phi - phi) > 0.1 and main.place_pitch > steep + 0.1 and main._cue_pos() == cue)
	phi = main.phi
	cue = main._cue_pos()
	await press(0, mid)
	await press(1, mid + Vector2(150, 0))
	for k in 8:
		await drag(0, Vector2(12, 0), 1)
		await drag(1, Vector2(12, 0), 1)
	ok("two fingers only zoom", absf(main.phi - phi) < 1e-6 and main._cue_pos() == cue)
	await up()
	await press(0, grip)
	await drag(0, Vector2(0, 100))
	ok("drawing the cue puts the ball down", main.state == main.State.AIM and pad._pull > 0.03)
	await drag(0, Vector2(0, -130))
	await lift(0)

	# --- sheets and tools
	await fresh()
	phi = main.phi
	await press(0, main.face_btn.get_global_rect().get_center())
	await lift(0)
	ok("the tool opens the face", main.spin_widget.visible)
	var face: Rect2 = main.spin_widget.get_global_rect()
	await press(0, face.get_center())
	await drag(0, Vector2(60, -40))
	await shot("face")
	await lift(0)
	ok("the mark follows the finger", main.spin_a > 0.1 and main.spin_b > 0.05)
	ok("the face stays clear of the pad", not face.grow(4).intersects(on_pad))
	await _touch(0, face.get_center() + Vector2(50, 0), true)
	await lift(0)
	await _touch(0, face.get_center() + Vector2(50, 0), true, false, true)
	await lift(0)
	ok("a double tap centres it", main.spin_a == 0.0 and main.spin_b == 0.0, str(Vector2(main.spin_a, main.spin_b)))
	await press(0, main.elev_btn.get_global_rect().get_center())
	await lift(0)
	await shot("elev")
	ok("the elevation sheet comes instead", main.elev_sheet.visible and not main.spin_widget.visible)
	await press(0, mid)
	await drag(0, Vector2(40, 0))
	await lift(0)
	ok("a touch on the table puts it away, no more", not main.elev_sheet.visible and absf(main.phi - phi) < 1e-6, "%.4f" % (main.phi - phi))
	await press(0, mid)
	main._pause()
	await frames()
	await lift(0)
	main._resume()
	await frames()
	ok("a finger lifted over the menu is gone", main._fingers.is_empty())
	main._fingers.clear()
	await press(0, grip)
	await drag(0, Vector2(0, 150))
	main.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	await lift(0)
	ok("leaving the app in the middle of a stroke does not strike", main.state == main.State.AIM and main.pull == 0.0)

	# --- the computer's turn
	main._play({"mode": "ai", "race": 3, "names": ["A", "B"], "ai": [3, 3]})
	await frames(5)
	back = main.aim_back
	var dist: float = main.cam_dist
	await spread(mid - Vector2(100, 0), mid + Vector2(100, 0), 60)
	ok("a pinch while the computer plays zooms what is on screen", main.aim_back == back and main.cam_dist < dist)
	await up()
	yaw = main.cam_yaw
	await press(0, mid)
	await drag(0, Vector2(90, 0))
	await lift(0)
	ok("and one finger looks round", absf(main.cam_yaw - yaw) > 0.2)
	await press(0, grip)
	await drag(0, Vector2(0, 150))
	ok("and its cue cannot be pulled", pad._pull == 0.0)
	await lift(0)
	await shot("ai")
	print("touch_test: ", "all ok" if bad == 0 else "%d bad" % bad)
	quit(1 if bad else 0)
