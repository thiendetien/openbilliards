# Copyright (c) 2026 Bida Sim fork authors.
#
# look_test.gd — the first-person view with the ball in hand and while the balls run,
# and what the next shot starts from.
#   godot --path game --script res://tests/look_test.gd   (needs a window; SHOTS=dir saves pictures)
extends SceneTree

var main: Node3D
var bad := 0


func _ok(what: String, good: bool) -> void:
	print("ok   " if good else "FAIL ", what)
	bad += 0 if good else 1


func _move(rel: Vector2, buttons := 0) -> void:
	var ev := InputEventMouseMotion.new()
	ev.relative = rel
	ev.button_mask = buttons
	main._unhandled_input(ev)


func _view() -> Vector3:   # where the settled camera looks, kernel frame
	return main.kroot.global_basis.inverse() * -main._cam_goal().basis.z


func _shot(name: String) -> void:
	for i in 60:
		await process_frame
	if OS.has_environment("SHOTS"):
		root.get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("SHOTS"), name])


func _init() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.args["mode"] = "hotseat"
	root.add_child(main)
	while main.flow == null or main.state != main.State.PLACE:
		await process_frame
	main.set_process_unhandled_input(false)   # not the real mouse, only what _move sends
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	main._place_at(Vector2(0, -0.9))
	main.phi = PI * 0.5
	_ok("placing is seen from behind the ball", _view().y > 0.7 and main._cam_goal().origin.y - main.kroot.global_position.y < 0.8)
	var at: Vector2 = main._cue_pos()
	_move(Vector2(50, 0))
	_ok("mouse right, ball right", main._cue_pos().x > at.x + 0.03 and absf(main._cue_pos().y - at.y) < 0.002)
	at = main._cue_pos()
	_move(Vector2(0, -50))
	_ok("mouse up, ball away", main._cue_pos().y > at.y + 0.03)
	at = main._cue_pos()
	var phi: float = main.phi
	_move(Vector2(60, 0), MOUSE_BUTTON_MASK_RIGHT)
	_ok("right button turns the view, not the ball", main._cue_pos() == at and main.phi < phi - 0.1)
	await _shot("place_first")
	main._set_aim_view(false)
	_ok("Tab still shows the whole table", _view().z < -0.8)
	main._set_aim_view(true)
	main._toggle_place()
	main.spin_widget.set_spin(0.2, -0.4)
	main._fire(6.0)
	main._follow_until = 0.0
	var eye: Vector3 = main._cam_goal().origin
	var before := _view()
	phi = main.phi
	_move(Vector2(-250, 0))
	_ok("the mouse turns the head while the balls run", _view().angle_to(before) > 0.5)
	_ok("the eye and the shot stay", main._cam_goal().origin.is_equal_approx(eye) and main.phi == phi)
	_move(Vector2(0, 150))
	_ok("mouse down raises the view", main._cam_goal().origin.y > eye.y + 0.2 and _view().z < before.z - 0.2)
	_move(Vector2(0, -2000))
	_ok("mouse up lowers it, never into the cloth", main._cam_goal().origin.y < eye.y and main._cam_goal().origin.y > main.ball_r)
	_move(Vector2(0, 150))
	await _shot("look_round")
	main.t = main.sim.show_until() + 1.0
	while main.state == main.State.PLAYBACK or main.state == main.State.WAIT:
		await process_frame
		if main.ui.dialog_open():
			main.ui.close_dialog()
			main._answer_push(false)
	_ok("the next turn looks ahead again", main.look_yaw == 0.0 and main.look_pitch == 0.0)
	_ok("and the tip is back in the middle", main.spin_a == 0.0 and main.spin_b == 0.0)
	print("look_test: ", "all ok" if bad == 0 else "%d bad" % bad)
	quit(bad)
