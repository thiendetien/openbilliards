# Copyright (c) 2026 Bida Sim fork authors.
#
# practice.gd — the scored drills: four patterns of balls, from easy to hard, each run until
# a miss. Free practice is the same table with no drill running, and there every single shot
# can be laid out by hand.
class_name Practice
extends Node

const TRIES := 3
## order: lowest ball first, else any ball · cue: where the cue ball starts, else wherever the player puts it
const DRILLS := [
	{"id": "row", "name": "Dọn hàng bi", "order": false,
		"about": "Dễ. Ăn bi nào trước cũng được.",
		"balls": [Vector2(0.0, -0.1), Vector2(0.0, 0.045), Vector2(0.0, 0.19), Vector2(0.0, 0.335), Vector2(0.0, 0.48),
			Vector2(0.0, 0.625), Vector2(0.0, 0.77), Vector2(0.0, 0.915), Vector2(0.0, 1.06)]},
	{"id": "ell", "name": "Chữ L", "order": true,
		"about": "Vừa. Ăn lần lượt từ bi 1.",
		"balls": [Vector2(-0.3, -0.1), Vector2(-0.3, 0.15), Vector2(-0.3, 0.4), Vector2(-0.3, 0.65),
			Vector2(-0.05, 0.65), Vector2(0.2, 0.65), Vector2(0.42, 0.65)]},
	{"id": "zigzag", "name": "Zíc zắc", "order": true,
		"about": "Khó. Từ bi 1, mỗi cú một bên bàn.",
		"balls": [Vector2(-0.3, -0.45), Vector2(0.3, -0.25), Vector2(-0.3, -0.05), Vector2(0.3, 0.15),
			Vector2(-0.3, 0.35), Vector2(0.3, 0.55), Vector2(-0.3, 0.75)]},
	{"id": "ring", "name": "Vòng tròn", "order": true, "cue": Vector2(0.0, 0.0),      # (the 1 lies straight to a corner)
		"about": "Rất khó. Bi cái ở giữa, ăn lần lượt từ bi 1.",
		"balls": [Vector2(0.163, 0.321), Vector2(-0.112, 0.342), Vector2(-0.321, 0.163), Vector2(-0.342, -0.112),
			Vector2(-0.163, -0.321), Vector2(0.112, -0.342), Vector2(0.321, -0.163), Vector2(0.342, 0.112)]},
]
const NO_RECORD := "Có đánh lại, điểm chết hay laser thì không tính kỷ lục"

var main: Node3D
var drill: Dictionary = {}      # {}: free practice
var attempt := 0
var points := 0
var _turn := 0                  # tells a late timer that the drill has moved on
var _panel: PanelContainer
var _name: Label
var _facts: Array[Label] = []   # try, points, record


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _panel and _panel.visible:
		_show_score()


func _init(p_main: Node3D) -> void:
	main = p_main


func _ready() -> void:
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
	return TRIES * (d["balls"] as Array).size()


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
	return {"attempt": attempt, "points": points}


func put_back(was: Dictionary) -> void:
	if drill.is_empty():
		return
	_turn += 1
	attempt = was["attempt"]
	points = was["points"]
	_show_score()


func scoring() -> bool:
	return _panel != null and _panel.visible


func stop() -> void:
	drill = {}
	_turn += 1
	_panel.visible = false


# ---- set-ups ------------------------------------------------------------------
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
	var balls := {}
	for k in (drill["balls"] as Array).size():
		balls[k + 1] = drill["balls"][k]
	_lay(balls, drill.get("cue", Vector2(0.0, -main.table_len * 0.25)))
	_show_score()
	_go(main.Hand.NONE if drill.has("cue") else main.Hand.ANYWHERE)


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
	if scratch:
		_end_try(Lang.t("Bi cái rơi lỗ"), true)
	elif drill["order"] and first != before[0]:
		_end_try(Lang.t("Phải chạm bi %d trước") % before[0], true)
	elif potted == 0:
		_end_try(Lang.t("Trượt"), true)
	else:
		points += potted
		_show_score()
		if left.is_empty():
			UiSound.play("good")
			_end_try(Lang.t("Dọn sạch!"), false)
		else:
			_go(main.Hand.NONE)


func _end_try(text: String, missed: bool) -> void:
	attempt += 1
	main.state = main.State.WAIT
	main.ui.announce(text, "", missed, 1.4)
	_show_score()
	var turn := _turn
	await get_tree().create_timer(1.5).timeout
	if turn != _turn:   # left or restarted meanwhile
		return
	if attempt < TRIES:
		_next_try()
		return
	var id: String = drill["id"]
	var old := best(id)
	var record: bool = points > old and not main.helped
	if record:
		GameSettings.write("drill/" + id, points)
	main.ui.ask("%s: %d / %d" % [Lang.t(drill["name"]), points, top_score(drill)],
		Lang.t("Kỷ lục mới!") if record else Lang.t(NO_RECORD) if main.helped else Lang.t("Kỷ lục: %d") % old, [
		[Lang.t("Làm lại"), start.bind(id)],
		[Lang.t("Thế bi khác"), main.pick_drill],
		[Lang.t("Về menu"), main.go_home],
	])


func _show_score() -> void:
	_panel.visible = true
	_name.text = drill["name"]
	_facts[0].text = Lang.t("Lượt %d/%d") % [mini(attempt + 1, TRIES), TRIES]
	_facts[1].text = Lang.t("%d điểm") % points
	_facts[2].text = Lang.t("Kỷ lục %d") % best(drill["id"])
	_panel.reset_size()
