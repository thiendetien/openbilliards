# Copyright (c) 2026 Bida Sim fork authors.
#
# practice.gd — the scored drills. A drill is a row of tries: a set-up to pot once
# (perhaps with a circle the cue ball must stop in), or balls to run until a miss.
# Free practice is the same table with no drill running.
class_name Practice
extends Node

const CORNER := Vector2(0.66, 1.295)
const DIAGONAL := Vector2(0.454, 0.891)   # corner to corner, toward CORNER
const SPOT_BALL := 1                      # the ball to pot in one-shot drills

## run: "" one shot a try · "any" pot in any order · "order" lowest ball first · "ghost" break, then in order
const DRILLS := [
	{"id": "straight", "name": "Bi thẳng", "tries": 10, "run": "",
		"about": "Bi nằm trên đường chéo bàn, càng về sau càng xa. Vào lỗ là được điểm."},
	{"id": "stop", "name": "Đứng bi", "tries": 10, "run": "",
		"about": "Vào lỗ và bi cái đứng lại trong vòng tròn. Đánh thấp hơn tâm một chút."},
	{"id": "follow", "name": "Cu-lê", "tries": 10, "run": "",
		"about": "Vào lỗ và bi cái lăn theo tới vòng tròn. Đánh trên tâm."},
	{"id": "draw", "name": "Rê-trô", "tries": 10, "run": "",
		"about": "Vào lỗ và kéo bi cái lùi về vòng tròn. Đánh thấp, cơ dứt khoát."},
	{"id": "cut", "name": "Cắt góc", "tries": 10, "run": "",
		"about": "Cắt bi từ 15 đến 60 độ, đổi bên liên tục."},
	{"id": "row", "name": "Dọn hàng bi", "tries": 3, "run": "any",
		"about": "Đặt bi cái chỗ nào cũng được, ăn theo thứ tự tùy ý. Trượt là hết lượt."},
	{"id": "ell", "name": "Chữ L", "tries": 3, "run": "order",
		"about": "Ăn lần lượt từ bi 1. Mỗi cú phải lo chỗ đứng cho cú sau."},
	{"id": "ghost", "name": "Đấu bóng ma", "tries": 5, "run": "ghost",
		"about": "Phá bi, đặt bi cái tự do rồi dọn sạch bàn. Trượt một cú là bóng ma thắng ván."},
]
const ELL := [Vector2(-0.3, -0.1), Vector2(-0.3, 0.15), Vector2(-0.3, 0.4), Vector2(-0.3, 0.65),
	Vector2(-0.05, 0.65), Vector2(0.2, 0.65), Vector2(0.42, 0.65)]
const NO_RECORD := "Có đánh lại, điểm chết hay laser thì không tính kỷ lục"

var main: Node3D
var drill: Dictionary = {}      # {}: free practice
var attempt := 0
var points := 0
var _breaking := false
var _zone := {}                 # {at: Vector2, r: float}
var _turn := 0                  # tells a late timer that the drill has moved on
var _ring: MeshInstance3D
var _panel: PanelContainer
var _name: Label
var _facts: Array[Label] = []   # try, points, record


func _init(p_main: Node3D) -> void:
	main = p_main


func _ready() -> void:
	_ring = MeshInstance3D.new()
	_ring.mesh = ImmediateMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	_ring.material_override = m
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	main.kroot.add_child(_ring)
	_panel = PanelContainer.new()
	_panel.theme = UiKit.theme()
	_panel.add_theme_stylebox_override("panel", UiKit.plate(20))
	_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.offset_top = 12
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := UiKit.hbox(28)
	_panel.add_child(row)
	_name = UiKit.label("", 28, UiKit.IVORY, UiKit.TITLE)
	row.add_child(_name)
	for i in 3:
		_facts.append(UiKit.label("", 19, UiKit.GOLD if i == 1 else UiKit.DIM))
		row.add_child(_facts[i])
	main.hud_layer.add_child(_panel)
	stop()


static func find(id: String) -> Dictionary:
	for d in DRILLS:
		if d["id"] == id:
			return d
	return {}


static func best(id: String) -> int:
	return GameSettings.read("drill/" + id, 0)


## Points for a perfect round.
static func top_score(d: Dictionary) -> int:
	return d["tries"] * ({"row": 9, "ell": ELL.size()}.get(d["id"], 1) as int)


func start(id: String) -> void:
	drill = find(id)
	attempt = 0
	points = 0
	main.helped = false
	main._past.clear()
	_next_try()
	main.ui.announce(drill["name"], drill["about"], false, 6.0)


## The score before a shot, and back to it ("Đánh lại"). A round may be waiting to go on.
func keep() -> Dictionary:
	return {"attempt": attempt, "points": points, "breaking": _breaking, "zone": _zone}


func put_back(was: Dictionary) -> void:
	if drill.is_empty():
		return
	_turn += 1
	attempt = was["attempt"]
	points = was["points"]
	_breaking = was["breaking"]
	_zone = was["zone"]
	_draw_zone()
	_show_score()


## The game waits while the player reads what is said about the shot.
func reviewing() -> bool:
	return false


## The player puts the cue ball where the lesson wants it.
func placing() -> bool:
	return false


## The cue ball has been put down; true: the lesson sees to what comes next.
func placed() -> bool:
	return false


## How the rack stands, "low" or "high"; "": as in the settings.
func rack() -> String:
	return ""


## Where to see that from, [eye, target] in kernel metres and perhaps the lens [deg]; empty: as always.
func camera() -> Array:
	return []


func scoring() -> bool:
	return _panel != null and _panel.visible


func stop() -> void:
	drill = {}
	_turn += 1
	_zone = {}
	_draw_zone()
	_panel.visible = false


# ---- set-ups ------------------------------------------------------------------
## {balls: {id: position}, cue: position, zone: {at, r}} of one-shot try `i`.
static func shot_setup(id: String, i: int, r: float) -> Dictionary:
	if id == "cut":
		var side := 1.0 if i % 2 == 0 else -1.0
		var ball := Vector2(0.0, 0.6)
		var line := (CORNER - ball).normalized()
		var ghost := ball - line * r * 2.0
		var cue := ghost - line.rotated(deg_to_rad(15.0 + i * 5.0)) * 0.6
		return {"balls": {SPOT_BALL: Vector2(ball.x * side, ball.y)}, "cue": Vector2(cue.x * side, cue.y), "zone": {}}
	var far: float = {"straight": 0.45 + i * 0.07, "follow": 0.8}.get(id, 0.65)
	var gap: float = {"straight": 0.35 + i * 0.1, "stop": 0.4 + i * 0.06, "draw": 0.4 + i * 0.025}.get(id, 0.45 + i * 0.03)
	var ball := CORNER - DIAGONAL * far
	var ghost := ball - DIAGONAL * r * 2.0
	var zone := {}
	match id:
		"stop": zone = {"at": ghost, "r": 0.10}
		"follow": zone = {"at": ghost + DIAGONAL * 0.32, "r": 0.15}
		"draw": zone = {"at": ghost - DIAGONAL * 0.32, "r": 0.15}
	return {"balls": {SPOT_BALL: ball}, "cue": ghost - DIAGONAL * gap, "zone": zone}


func _lay(balls: Dictionary, cue: Vector2) -> void:
	for id in main.ball_ids:
		main.sim.remove_ball(id)
	main.sim.place_ball(0, cue.x, cue.y)
	for id in balls:
		main.sim.place_ball(id, balls[id].x, balls[id].y)
	main._racked = false
	main.film.visible = false
	main._new_shot = true
	main._reset_orientation()
	main._apply_samples(main.sim.rest_samples())


func _next_try() -> void:
	_turn += 1
	_breaking = false
	_zone = {}
	var home := Vector2(0.0, -main.table_len * 0.25)
	match drill["run"]:
		"":
			var s := shot_setup(drill["id"], attempt, main.ball_r)
			_lay(s["balls"], s["cue"])
			_zone = s["zone"]
		"any":
			var balls := {}
			for k in 9:
				balls[k + 1] = Vector2(0.0, -0.1 + k * 0.145)
			_lay(balls, home)
		"order":
			var balls := {}
			for k in ELL.size():
				balls[k + 1] = ELL[k]
			_lay(balls, home)
		"ghost":
			main._fresh_rack()
			_breaking = true
	_draw_zone()
	_show_score()
	if _breaking:
		_go(main.Hand.KITCHEN)
	else:
		_go(main.Hand.NONE if drill["run"] == "" else main.Hand.ANYWHERE)


func _go(hand: int) -> void:
	main.hand = hand
	main._aim_at_ball(_up()[0])
	if hand == main.Hand.NONE:
		main._begin_aim()
	else:
		main._begin_place()


## Object balls still on the table, lowest first.
func _up() -> Array:
	var s: PackedFloat64Array = main.sim.rest_samples()
	var out := []
	for i in main.ball_ids.size():
		if main.ball_ids[i] > 0 and s[i * 8 + 7] != 4.0:
			out.append(main.ball_ids[i])
	out.sort()
	return out


# ---- judging ------------------------------------------------------------------
## The shot has run out; `first` is the ball the cue ball met first.
func judge(first: int) -> void:
	var before := _up()
	main.sim.commit_shot()
	var left := _up()
	var potted := before.size() - left.size()
	var s: PackedFloat64Array = main.sim.rest_samples()
	var scratch: bool = s[7] == 4.0
	main._apply_samples(s)
	if drill["run"] == "":
		if scratch:
			_end_try(0, "Bi cái rơi lỗ")
		elif potted == 0:
			_end_try(0, "Trượt")
		elif not _zone.is_empty() and Vector2(s[0], s[1]).distance_to(_zone["at"]) > _zone["r"]:
			_end_try(0, "Vào lỗ, nhưng bi cái ngoài vòng")
		else:
			_end_try(1, "Được!")
		return
	if _breaking:
		_breaking = false
		if not left.has(9) and not scratch:
			_end_try(1, "Bi 9 vào ngay cú phá!")
			return
		main._return_cue_ball()
		main._apply_samples(main.sim.rest_samples())
		main.ui.announce("Đặt bi cái chỗ nào cũng được", "Ăn lần lượt từ bi %d" % _up()[0])
		_go(main.Hand.ANYWHERE)
		return
	var ghost: bool = drill["run"] == "ghost"
	var why := ""
	if scratch:
		why = "Bi cái rơi lỗ"
	elif drill["run"] != "any" and first != before[0]:
		why = "Phải chạm bi %d trước" % before[0]
	elif potted == 0:
		why = "Trượt"
	if why != "":
		_end_try(0, why + (", bóng ma thắng ván" if ghost else ""))
		return
	if ghost:
		if left.is_empty() or not left.has(9):
			_end_try(1, "Thắng ván!")
			return
	else:
		points += potted
		_show_score()
		if left.is_empty():
			_end_try(0, "Dọn sạch!")
			return
	_go(main.Hand.NONE)


func _end_try(gain: int, text: String) -> void:
	points += gain
	attempt += 1
	main.state = main.State.WAIT
	main.ui.announce(text, "", gain == 0 and not text.ends_with("!"), 1.4)
	_show_score()
	var turn := _turn
	await get_tree().create_timer(1.5).timeout
	if turn != _turn:   # left or restarted meanwhile
		return
	if attempt < drill["tries"]:
		_next_try()
		return
	var id: String = drill["id"]
	var old := best(id)
	var record: bool = points > old and not main.helped
	if record:
		GameSettings.write("drill/" + id, points)
	main.ui.ask("%s: %d / %d" % [drill["name"], points, top_score(drill)],
		"Kỷ lục mới!" if record else NO_RECORD if main.helped else "Kỷ lục: %d" % old, [
		["Làm lại", start.bind(id)],
		["Bài khác", main.pick_drill],
		["Về menu", main.go_home],
	])


func _show_score() -> void:
	_panel.visible = true
	_name.text = drill["name"]
	_facts[0].text = "Lượt %d/%d" % [mini(attempt + 1, drill["tries"]), drill["tries"]]
	_facts[1].text = "%d điểm" % points
	_facts[2].text = "Kỷ lục %d" % best(drill["id"])
	_panel.reset_size()


func _draw_zone() -> void:
	var im := _ring.mesh as ImmediateMesh
	im.clear_surfaces()
	if _zone.is_empty():
		return
	var c: Vector2 = _zone["at"]
	var r: float = _zone["r"]
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for band in [[0.0, r - 0.005, 0.10], [r - 0.005, r, 0.85]]:
		im.surface_set_color(Color(UiKit.GOLD, band[2]))
		for k in 64:
			var a := Vector2.from_angle(k * TAU / 64.0)
			var b := Vector2.from_angle((k + 1) * TAU / 64.0)
			for p in [a * band[0], a * band[1], b * band[1], a * band[0], b * band[1], b * band[0]]:
				im.surface_add_vertex(Vector3(c.x + p.x, c.y + p.y, 0.0009))
	im.surface_end()
