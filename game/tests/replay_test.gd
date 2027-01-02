# Copyright (c) 2026 Bida Sim fork authors.
#
# godot --path game --script res://tests/replay_test.gd
# Watching a shot again must leave the table, the turn and the dialog as they were.
extends SceneTree

const CORNER := Vector2(0.66, 1.295)
const INTO_CORNER := Vector2(0.7071, 0.7071)
var bad := 0


func check(what: String, ok: bool) -> void:
	print("ok   " if ok else "FAIL ", what)
	bad += 0 if ok else 1


func _init() -> void:
	var m = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	while m.state != m.State.MENU:
		await process_frame
	m._play({"mode": "practice"})
	await process_frame
	m.replay.open()
	check("nothing to watch before the first shot", not m.replay.visible)
	m.practice._lay({1: CORNER - INTO_CORNER * 0.5}, CORNER - INTO_CORNER)
	m._aim_at_ball(1)
	m._begin_aim()
	m.spin_b = -0.3   # draw: the cue ball stays on the table
	m._fire(1.6)
	var start: Vector3 = m._shot_center
	while m.state == m.State.PLAYBACK:
		await process_frame
	var rest: PackedFloat64Array = m.sim.rest_samples()
	var turned: Quaternion = m.ball_nodes[0].quaternion
	m.replay.open()
	check("opens on the cue ball's old spot", m.ball_nodes[0].position.is_equal_approx(start))
	check("the potted ball is back", m.ball_nodes[m.ball_ids.find(1)].visible)
	check("the pocket camera is offered", not m.replay._view_btns["pocket"].disabled)
	m.replay._speed = 4.0
	while not m.replay._paused:
		await process_frame
	check("ends where the shot ended", m.ball_nodes[0].quaternion.angle_to(turned) < 0.01)
	m.replay.close()
	check("the table is as it was", m.sim.rest_samples() == rest and m.ball_nodes[0].quaternion.angle_to(turned) < 0.01)
	check("and it is time to aim", m.state == m.State.AIM and m.hud_layer.visible)

	m.go_home()
	m._play({"mode": "hotseat", "race": 3, "names": ["A", "B"]})
	await process_frame
	m.state = m.State.WAIT
	m._rack_over({"winner": 0, "by": "nine-ball-pocketed"})
	check("no shot of an earlier game", not m.can_replay())
	m.ui.close_dialog()
	m._start_rack()
	if m.state == m.State.PLACE:
		m._begin_aim()
	m._fire(8.0)
	Engine.time_scale = 10.0
	while m.state == m.State.PLAYBACK:
		await process_frame
	m.state = m.State.WAIT
	m.replay.open(m._rack_over.bind({"winner": 0, "by": "nine-ball-pocketed"}))
	check("watchable once the rack is over", m.replay.visible)
	m.replay.close()
	check("the dialog comes back", m.ui._dialog != null and m.ui.visible)
	print("replay_test: ", "all ok" if bad == 0 else "%d FAILED" % bad)
	quit(bad)
