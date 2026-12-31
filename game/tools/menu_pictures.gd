# Copyright (c) 2026 Bida Sim fork authors.
#
# menu_pictures.gd — the pictures on the tiles of the menu (menu_tile.gd): the game's own
# balls, cues, table and halls, nothing from outside. The cup is tools/blender/trophy.py.
#   godot --path . --script res://tools/menu_pictures.gd [-- picture ...]      -> assets/menu/*.webp
extends "res://tools/app_icon.gd"

# hall, cloth, eye, what it looks at, fov, how it is laid out below
const PICTURES := {
	"versus": ["emerald", "tournament_blue", Vector3(0.30, 0.135, 0.98), Vector3(-0.045, 0.040, 0.30), 42.0],
	"online": ["hanoi", "tournament_blue", Vector3(0.02, 0.165, -0.70), Vector3(0.50, 0.015, -1.13), 38.0],
	"hotseat": ["emerald", "light_grey", Vector3(0.0, 0.42, 0.22), Vector3(0.0, 0.0, -0.42), 48.0],
	"free": ["studio", "light_grey", Vector3(-0.34, 0.20, 0.42), Vector3(0.10, 0.0, -0.10), 44.0],
	"solo": ["red", "green", Vector3(0.10, 0.090, 0.30), Vector3(-0.045, 0.022, -0.05), 36.0],
	"solo_ten": ["emerald", "light_grey", Vector3(-0.10, 0.090, 0.30), Vector3(0.045, 0.022, -0.05), 36.0],
	"nine": ["emerald", "tournament_blue", Vector3(0.24, 0.20, -0.30), Vector3(0.0, 0.015, -0.70), 27.0],
	"den": ["hanoi", "tournament_blue", Vector3(0.0, 0.245, 0.48), Vector3(0.0, 0.022, 0.0), 36.0],
	"ten": ["studio", "tournament_blue", Vector3(0.24, 0.20, -0.30), Vector3(0.0, 0.015, -0.71), 28.0],
	"eight": ["red", "green", Vector3(0.26, 0.23, -0.29), Vector3(0.0, 0.015, -0.73), 31.0],
}
# balls lying about, in kernel metres; else the rack of so many
const LIES := {
	"online": {9: Vector2(0.545, 1.165), 0: Vector2(0.27, 0.93)},
	"free": {0: Vector2(-0.12, -0.10), 2: Vector2(0.06, 0.03), 5: Vector2(0.22, 0.24), 3: Vector2(-0.02, 0.36), 7: Vector2(0.38, 0.02), 1: Vector2(0.20, -0.12)},
	"solo": {9: Vector2(0, 0), 0: Vector2(-0.16, 0.16)},
	"solo_ten": {10: Vector2(0, 0), 0: Vector2(0.16, 0.16)},
	"den": {3: Vector2(-0.068, 0.0), 6: Vector2(0.0, 0.0), 9: Vector2(0.068, 0.0)},
}
const RACKS := {"ten": 10, "solo_ten": 10, "eight": 15}
const WIDE := {"versus": true}

var _cues: Array[CueStick] = []


func _init() -> void:
	await process_frame
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1920, 1200)
	await build()
	for id in ["dragon", "jade"]:
		var c := CueStick.new()
		main.kroot.add_child(c)
		c.dress(CueParts.standard().merged(CueParts.whole(id), true))
		_cues.append(c)
	DirAccess.make_dir_recursive_absolute("res://assets/menu")
	for id: String in (Array(OS.get_cmdline_user_args()) if OS.get_cmdline_user_args() else PICTURES.keys()):
		await _lay(id)
		var p: Array = PICTURES[id]
		cam.look_at_from_position(p[2], p[3])
		cam.fov = p[4]
		var img := await shot()
		img.convert(Image.FORMAT_RGB8)
		if WIDE.has(id):
			img.resize(1280, 800, Image.INTERPOLATE_LANCZOS)
		else:
			img.resize(800, 500, Image.INTERPOLATE_LANCZOS)
		img.save_webp("res://assets/menu/%s.webp" % id, true, 0.90)
	main.free()
	quit()


func _lay(id: String) -> void:
	var p: Array = PICTURES[id]
	main.sim.rack_balls(RACKS.get(id, 9))
	main.sim.new_rack_on(main.TABLE_ID, 1)
	main._take_balls()
	main._reset_orientation()
	main._apply_samples(main.sim.rest_samples())
	film.under(main.ball_ids, main.ball_nodes)
	if LIES.has(id) or id == "hotseat":
		film.visible = false
	if LIES.has(id):
		var lie: Dictionary = LIES[id]
		var s := PackedFloat64Array()
		for b in main.ball_ids:
			var at: Vector2 = lie.get(b, Vector2(0.06 * b - 0.3, -1.2))
			s.append_array([at.x, at.y, main.ball_r, 1, 0, 0, 0, 0])
		main._apply_samples(s)
	for i in main.ball_ids.size():
		var there: bool = not LIES.has(id) or LIES[id].has(main.ball_ids[i])
		main.ball_nodes[i].visible = there
		main.ball_shadows[i].visible = there
	for b in main.ball_ids:                       # the numbers to the camera, not too neatly
		if b > 0 and (LIES.has(id) or b in [1, 2, 3, 8, 9, 10]):
			_face(b, p[2] + Vector3(0.03 * ((b * 7) % 5 - 2), 0.05, 0.0), (b * 37) % 50 - 25)
	enter(p[0])
	hall.seen_from(p[2].y + TableBuilder.BED_HEIGHT)
	dress(p[1])
	for c in _cues:
		c.visible = false
		c.set_cloth(ClothPicker.COLORS[ClothPicker.index_of(p[1])][2])
	if id == "versus":
		_cues[0].visible = true
		_cues[0].pose(Vector3(0, -0.635, main.ball_r), main.ball_r, PI * 0.5, 0.05, 0.0, 0.0, 0.05)
	if id == "hotseat":                           # the two cues of the match, laid down before the lag
		for i in 2:
			var e := i * 2 - 1
			_cues[i].visible = true
			_cues[i].pose(Vector3(e * 0.10, 0.50, 0.0135), 0.01, PI * 0.5 + e * 0.16, 0.0, 0.0, 0.0, 0.0)
	await process_frame
