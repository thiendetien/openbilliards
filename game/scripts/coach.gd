# Copyright (c) 2026 Bida Sim fork authors.
#
# coach.gd — "Thầy AI". A lesson is one picture: how much of the ball the cue ball covers
# when they meet, seen from behind the cue. Four steps, one thing to do in each:
#   XEM   the teacher shows it (a ghost ball runs up and stops at the contact)
#   ĐOÁN  the player picks the picture that this position needs
#   ĐÁNH  the player shoots. Nothing is drawn: the game has no aiming aids
#   SO    the picture that was made beside the right one, and one line about it
# A break begins with one more, ĐẶT: the player puts the cue ball where it is broken from.
# The same position until it has gone in three times, then a new one every time. Two lessons
# are the break: the 1 off the rack into the side pocket. All numbers come from coach.rs.
class_name Coach
extends Practice

enum Step { PLACE, WATCH, GUESS, SHOOT, COMPARE, DETAIL }

const LESSON := {"id": "coach", "name": "Thầy AI", "tries": 1, "run": ""}
const LESSONS := [
	{"id": "full", "cover": 1.0, "name": "Bi thẳng", "about": "Che hết bi. Đầu cơ, bi cái, bi 1 và lỗ nằm trên một đường."},
	{"id": "half", "cover": 0.5, "name": "Che nửa bi", "about": "Dễ nhớ nhất: tâm bi cái ngắm đúng mép bi 1."},
	{"id": "three", "cover": 0.75, "name": "Che 3/4 bi", "about": "Cắt nhẹ, bi 1 chỉ đổi hướng một chút."},
	{"id": "quarter", "cover": 0.25, "name": "Che 1/4 bi", "about": "Cắt mỏng, bi 1 đi ngang nhiều."},
	{"id": "mix", "cover": 0.0, "name": "Trộn các kiểu", "about": "Mỗi cú một thế. Nhìn góc tới lỗ rồi tự chọn hình."},
	# breaks. line: what the cue ball is measured from, so far off the middle of the table as a
	# share of its half width; gap: balls between the two. aim: at the ball beside the 1
	{"id": "low", "line": 1.0, "gap": 1.5, "place": "Đặt bi cái cách băng 1 bi rưỡi", "cover": 0.8, "name": "Phá bi xếp thấp", "about": "Bi 1 trên chấm. Đặt bi cái gần băng, phá mạnh ép vào lỗ 10."},
	{"id": "high", "line": 1.0 / 3.0, "gap": 1.0, "place": "Đặt bi cái trong khung phá, cách vạch 1 bi", "aim": true, "cover": 0.43,
		"name": "Phá bi xếp cao", "about": "Bi 9 trên chấm. Ngắm thẳng bi kề bi 1, phá hết lực."},
]
const COVERS := {1.0: "Hết bi", 0.8: "4/5", 0.75: "3/4", 0.5: "Nửa bi", 0.33: "1/3", 0.25: "1/4"}
const STEPS := ["Đặt", "Xem", "Đoán", "Đánh", "So"]
const REPS := 3
const BREAK_LINE := -0.64                   # the cue ball for the break: just behind the head string
const AIM_OFF := 0.004                      # so far beside the middle of the ball aimed at is still at it [m]
const PLACED := 0.022                       # so far off is near enough [m]
const SIDE := Vector2(0.70, 0.0)
const RIGHT := Color(0.95, 0.52, 0.02)      # deep: the exposure of the hall washes colours out
const WAS := Color(0.80, 0.05, 0.04)
const RIGHT_RIM := Color("f5b81c")          # the same two on the panels
const WAS_RIM := Color("e8483d")

var step := Step.SHOOT
var _lesson: Dictionary = LESSONS[0]
var _set := {}                  # balls, cue, pocket, cover; a break: seed, cue, pocket, cover
var _plan := {}                 # the right shot for it (coach.rs)
var _said := {}                 # what coach.rs made of the player's
var _with := "play"
var _demo := false              # the teacher is playing
var _back := Callable()         # where to go after that
var _mixed := false             # a new position every time by now
var _reps := 0
var _misses := 0
var _ease := 1.0                # smaller: the balls lie nearer to each other and to the hole
var _eye: Array = []            # [eye, target, lens], kernel metres
var _lines: MeshInstance3D
var _ghost: MeshInstance3D
var _run: Tween
var _bar: PanelContainer
var _marks: Array[Label] = []
var _dots: Dots
var _page: Control              # what this step has on the screen
var _told: Label                # ĐẶT: the line under the heading


## Two balls as they meet, seen along the shot: `aside` how far the cue ball lies to the
## right of the other [ball widths].
class Picture extends Control:
	var aside := 0.0
	var rim := Color.TRANSPARENT

	func _init(p_aside: float, p_rim: Color, at_least: Vector2) -> void:
		aside = p_aside
		rim = p_rim
		custom_minimum_size = at_least
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := minf(size.y / 2.15, size.x / 4.3)
		var mid := size * 0.5
		var one := mid - Vector2(aside * r, 0)
		_ball(one, r, Color("e08a08"), Color("ffb32e"), 1.0)
		var cue := mid + Vector2(aside * r, 0)
		_ball(cue, r, Color("d8ccab"), Color("f6efdc"), 0.88)
		if rim.a > 0.0:
			draw_arc(cue, r, 0.0, TAU, 72, rim, maxf(r * 0.06, 2.0), true)

	func _ball(at: Vector2, r: float, dark: Color, light: Color, a: float) -> void:
		draw_circle(at, r, Color(dark, a), true, -1.0, true)
		draw_circle(at - Vector2(r, r) * 0.10, r * 0.80, Color(light, a * 0.55), true, -1.0, true)
		draw_circle(at - Vector2(r, r) * 0.32, r * 0.16, Color(1, 1, 1, a * 0.7), true, -1.0, true)


## How many of the three are in.
class Dots extends Control:
	var done := 0

	func _init() -> void:
		custom_minimum_size = Vector2(REPS * 26, 24)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for i in REPS:
			var at := Vector2(13 + i * 26, size.y * 0.5)
			if i < done:
				draw_circle(at, 9, UiKit.GOLD, true, -1.0, true)
			else:
				draw_arc(at, 8, 0, TAU, 32, UiKit.GOLD, 2.0, true)


func _ready() -> void:
	super()
	_lines = MeshInstance3D.new()
	_lines.mesh = ImmediateMesh.new()
	_lines.material_override = _ring.material_override
	_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	main.kroot.add_child(_lines)
	_ghost = MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = main.ball_r
	ball.height = main.ball_r * 2.0
	_ghost.mesh = ball
	var look := ShaderMaterial.new()
	look.shader = preload("res://shaders/ghost.gdshader")
	_ghost.material_override = look
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.visible = false
	main.kroot.add_child(_ghost)
	_bar = PanelContainer.new()
	_bar.theme = UiKit.theme()
	_bar.add_theme_stylebox_override("panel", UiKit.plate(8))
	_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bar.offset_top = 12
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.visible = false
	var row := UiKit.hbox(4)
	_bar.add_child(row)
	for s in STEPS:
		var l := UiKit.label(s, 22, UiKit.DIM, UiKit.HEAD)
		l.custom_minimum_size = Vector2(84, 36)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(l)
		_marks.append(l)
	_dots = Dots.new()
	row.add_child(_dots)
	main.hud_layer.add_child(_bar)


func reviewing() -> bool:
	return _page != null and step != Step.PLACE


func placing() -> bool:
	return _page != null and step == Step.PLACE


func scoring() -> bool:
	return _bar != null and _bar.visible


func camera() -> Array:
	return _eye


## Which way the rack stands in this lesson; "": as the player likes it.
func rack() -> String:
	return _lesson["id"] if not drill.is_empty() and _is_break() else ""


func _is_break() -> bool:
	return _lesson["id"] in ["low", "high"]


static func done(id: String) -> bool:
	return id in GameSettings.read("coach/done", [])


func start(id: String) -> void:
	stop()
	id = id.trim_prefix("coach:")
	for l in LESSONS:
		if l["id"] == id:
			_lesson = l
	drill = {"id": "coach:" + _lesson["id"], "name": _lesson["name"], "tries": 1, "run": ""}
	_mixed = _lesson["id"] == "mix"
	_reps = 0
	_misses = 0
	_ease = 1.0
	_bar.visible = true
	_new_position()
	if _mixed:
		_guess()
	elif _is_break():
		_place()
	else:
		_watch()


func stop() -> void:
	super()
	if main.ai:
		main.ai.cancel()
	main.watching = false
	_demo = false
	if _bar:
		_clear()
		_bar.visible = false


# ---- the position ---------------------------------------------------------------
## A pot at one of the corners that needs this much of the ball covered.
static func position(cover: float, ease: float, r: float, rng: RandomNumberGenerator) -> Dictionary:
	for i in 300:
		var pocket := Vector2(CORNER.x * (1 if rng.randf() < 0.5 else -1), CORNER.y * (1 if rng.randf() < 0.5 else -1))
		# out of the corner, not too close along either rail
		var way := (-pocket).normalized().rotated(rng.randf_range(-0.26, 0.26))
		var ball: Vector2 = pocket + way * (0.45 + rng.randf_range(-0.05, 0.12)) * ease
		# a cut ball is dragged along by the cue ball: such a cut takes a thinner hit
		var cut := asin(1.0 - minf(cover * 1.07 + 0.01, 1.0)) * (1 if rng.randf() < 0.5 else -1)
		var ghost := ball + way * r * 2.0
		var cue: Vector2 = ghost + way.rotated(cut) * maxf((0.45 + rng.randf_range(-0.05, 0.12)) * ease, 0.22)
		# room for the bridge hand, or the rail lifts the cue
		if absf(cue.x) < 0.50 and absf(cue.y) < 1.13 and absf(ball.x) < 0.58 and absf(ball.y) < 1.2:
			return {"balls": {SPOT_BALL: ball}, "cue": cue, "pocket": pocket, "cover": cover}
	return {"balls": {SPOT_BALL: CORNER - DIAGONAL * 0.5}, "cue": CORNER - DIAGONAL * 0.95, "pocket": CORNER, "cover": 1.0}


func _new_position() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	# until the right shot looks like the picture the lesson is about (balls drag each other
	# along a little, and a rack can stand so that the 1 will not go this way at all)
	var kept := {}
	for i in 40:
		if _is_break():
			var side: float = signf(_set["cue"].x) if _set.has("seed") and not _mixed else (1.0 if rng.randf() < 0.5 else -1.0)
			_set = {"seed": rng.randi() & 0xffffff, "cue": Vector2(_break_x() * side, BREAK_LINE), "pocket": SIDE * Vector2(-side, 1), "cover": _lesson["cover"]}
		else:
			_set = position(_lesson["cover"] if _lesson["id"] != "mix" else [1.0, 0.75, 0.5, 0.25].pick_random(), _ease, main.ball_r, rng)
		_lay_out()
		_plan = _ask(false)
		if not _plan.has("shot"):
			continue
		if _lesson.has("aim"):
			if _beside_aim() < AIM_OFF:
				return
			kept = {"set": _set, "plan": _plan}
			continue
		var covers := 1.0 - sin(absf(_plan["right"]["cut"]))
		if absf(covers - _set["cover"]) < (0.07 if _set["cover"] == 1.0 else 0.04):
			return
		kept = {"set": _set, "plan": _plan}
	if not kept.is_empty():
		_set = kept["set"]
		_plan = kept["plan"]
		_lay_out()


## Put the balls where this position has them.
func _lay_out() -> void:
	var c: Vector2 = _set["cue"]
	if _set.has("seed"):
		main._fresh_rack(_set["seed"])
		main.sim.place_ball(0, c.x, c.y)
		main._apply_samples(main.sim.rest_samples())
	else:
		_lay(_set["balls"], c)
	main._take_cue("break" if _set.has("seed") else "play")
	main._aim_at_ball(SPOT_BALL)
	main.hand = main.Hand.NONE
	main.watching = false
	main.state = main.State.WAIT


func _ask(played: bool) -> Dictionary:
	var p: Vector2 = _set["pocket"]
	var got: Variant
	if _set.has("seed"):
		got = JSON.parse_string(main.sim.coach_break(SPOT_BALL, p.x, p.y, _break_cut(), played))
	elif played:
		got = JSON.parse_string(main.sim.coach(SPOT_BALL, p.x, p.y))
	else:
		got = JSON.parse_string(main.sim.coach_plan(SPOT_BALL, p.x, p.y))
	return got if got is Dictionary else {}


func _ball(id := SPOT_BALL) -> Vector2:
	var at: Vector3 = main.ball_nodes[main.ball_ids.find(id)].position
	return Vector2(at.x, at.y)


## How far off the middle of the table the cue ball lies for the break.
func _break_x() -> float:
	return main.table_len * 0.25 * _lesson["line"] - main.ball_r * (2.0 * _lesson["gap"] + 1.0)


## The ball beside the 1 in the second row: on the side the cue ball comes from, or the other.
func _second(near := true) -> int:
	var one := _ball()
	var best := SPOT_BALL
	var least := INF
	for id: int in main.ball_ids:
		var at := _ball(id)
		if id in [0, SPOT_BALL] or (signf(at.x - one.x) == signf(_set["cue"].x)) != near:
			continue
		if at.distance_to(one) < least:
			least = at.distance_to(one)
			best = id
	return best


## How far off full the 1 is hit [rad]: by the picture, or by aiming at the ball beside it.
func _break_cut() -> float:
	if not _lesson.has("aim"):
		return asin(1.0 - _set["cover"])
	var cue: Vector2 = _set["cue"]
	var off := absf(angle_difference(cue.angle_to_point(_ball()), cue.angle_to_point(_ball(_second()))))
	return asin(minf(sin(off) * cue.distance_to(_ball()) / (2.0 * main.ball_r), 1.0))


## How far beside the middle of the ball it should be aimed at the right shot goes [m].
func _beside_aim() -> float:
	var cue: Vector2 = _set["cue"]
	var to := _ball(_second()) - cue
	return absf(Vector2.from_angle(_plan["shot"][4]).cross(to))


# ---- the steps --------------------------------------------------------------------
func _clear() -> void:
	_turn += 1
	_eye = []
	if _run:
		_run.kill()
	_ghost.visible = false
	(_lines.mesh as ImmediateMesh).clear_surfaces()
	if _page:
		_page.queue_free()
		_page = null


func _enter(s: Step) -> void:
	_clear()
	step = s
	var on := mini(s, Step.COMPARE)
	_marks[Step.PLACE].visible = _is_break()
	for i in _marks.size():
		_marks[i].add_theme_color_override("font_color", UiKit.INK if i == on else UiKit.DIM)
		_marks[i].add_theme_stylebox_override("normal", UiKit.box(UiKit.GOLD, 6, Color.TRANSPARENT, 4) if i == on else UiKit.box(Color.TRANSPARENT, 6, Color.TRANSPARENT, 4))
	_dots.done = _reps
	_dots.queue_redraw()
	if s == Step.SHOOT:
		return
	_page = Control.new()
	_page.theme = UiKit.theme()
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.ui.add_child(_page)
	if s != Step.PLACE:   # there the mouse moves the ball
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## A plate at the bottom of the page, in the middle; returns the column in it.
func _plate(gap := 10) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.plate(20))
	p.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.offset_bottom = -16 - UiKit.safe_inset().y
	_page.add_child(p)
	var v := UiKit.vbox(gap)
	p.add_child(v)
	return v


func _words(text: String, size := 30, color := UiKit.IVORY) -> Label:
	var l := UiKit.label(text, size, color, UiKit.HEAD)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## The player puts the cue ball where the break is played from.
func _place() -> void:
	_enter(Step.PLACE)
	main.sim.place_ball(0, -0.2 * signf(_set["cue"].x), BREAK_LINE - 0.1)
	main._apply_samples(main.sim.rest_samples())
	main.phi = PI * 0.5
	main.hand = main.Hand.KITCHEN
	main._begin_place()
	var x: float = 0.16 * signf(_set["cue"].x)
	_eye = [Vector3(x, -2.0, 1.5), Vector3(x, -0.85, 0.0), 34.0]
	_draw_spot()
	var v := _plate(8)
	v.add_child(_words(_lesson["place"]))
	_told = _words("Kéo bi cái vào vòng vàng" if main.touch_ui else "Rê chuột đưa bi cái vào vòng vàng, bấm chuột trái là xong", 22, UiKit.DIM)
	v.add_child(_told)
	if main.touch_ui:
		var row := UiKit.hbox(0)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(UiKit.primary("Đặt xong", placed, 240))
		v.add_child(row)
	main._capture_mouse()


func _process(_delta: float) -> void:
	if placing():   # the view stands still here, so right stays right
		main.phi = PI * 0.5
		main.cam_yaw = 0.0


## The player lets go of the cue ball; true: this was the lesson's to answer.
func placed() -> bool:
	if not placing():
		return false
	var at: Vector3 = main.ball_nodes[0].position
	var want: Vector2 = _set["cue"]
	if Vector2(at.x, at.y).distance_to(want) <= PLACED:
		_lay_out()
		_watch()
		return true
	var gap: float = (main.table_len * 0.25 * _lesson["line"] - absf(at.x)) / (2.0 * main.ball_r) - 0.5
	if signf(at.x) != signf(want.x) or gap < 0.0 or absf(gap - _lesson["gap"]) < 0.3:
		_told.text = "Chưa đúng, đưa bi cái vào vòng vàng"
	else:
		_told.text = ("Đang cách %s %.1f bi, cần %.1f" % ["băng" if _lesson["line"] == 1.0 else "vạch", gap, _lesson["gap"]]).replace(".0", "").replace(".", ",")
	_told.add_theme_color_override("font_color", WAS_RIM)
	return true


func _watch() -> void:
	_enter(Step.WATCH)
	var at := _contact(_plan)
	var cue: Vector2 = _set["cue"]
	var way := cue.direction_to(at)
	_look(at, way, 1.0, 0.16, null if _set.has("seed") else _set["pocket"])
	_draw_way()
	var z: float = main.ball_r
	_ghost.position = Vector3(cue.x, cue.y, z)
	_ghost.visible = true
	_run = create_tween()
	_run.tween_interval(0.5)
	_run.tween_property(_ghost, "position", Vector3(at.x, at.y, z), 1.5).set_trans(Tween.TRANS_SINE)
	var v := _plate()
	v.add_child(_words(_lesson_line()))
	var row := UiKit.hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	row.add_child(UiKit.button("Xem thầy đánh", _play_it.bind(_watch), 220, 62))
	row.add_child(UiKit.primary("Tiếp", _guess, 200))


func _lesson_line() -> String:
	if _lesson.has("aim"):
		return "Ngắm thẳng bi %d, phá hết lực" % _second()
	if _set.has("seed"):
		return "Phá mạnh, che %s bi 1 về phía bạn đứng" % COVERS[_set["cover"]]
	return "Che hết bi 1" if _set["cover"] == 1.0 else ("Che đúng nửa bi" if _set["cover"] == 0.5 else "Che %s bi" % COVERS[_set["cover"]])


## The same question where the lesson is what to aim at: one of the first three balls.
func _guess_ball() -> void:
	_enter(Step.GUESS)
	var cue: Vector2 = _set["cue"]
	var way := cue.direction_to(_ball(_second()))
	var eye := cue - way * 0.5
	var at := cue + way * 0.75
	_eye = [Vector3(eye.x, eye.y, 0.5), Vector3(at.x, at.y, 0.0), 24.0]
	var v := _plate(8)
	var ask := _words("Phá xếp cao thì ngắm thẳng vào bi nào?", 26)
	v.add_child(ask)
	var row := UiKit.hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	var right := _second()
	var options := [right, SPOT_BALL, _second(false)]
	if cue.x > 0.0:   # as they lie on the screen, from left to right
		options.reverse()
	for id: int in options:
		var b := UiKit.button("", Callable(), 120, 96)
		b.draw.connect(func(): Scoreboard.draw_ball(b, UiKit.TITLE, b.size * 0.5, 34.0, id))
		b.pressed.connect(func():
			if id != right:
				b.disabled = true
				b.modulate.a = 0.4
				ask.text = "Chưa đúng, ngắm bi kề bi 1, phía bạn đứng"
				return
			for other: Button in row.get_children():
				other.disabled = true
			b.add_theme_stylebox_override("disabled", UiKit.box(UiKit.GOLD.darkened(0.25), 6))
			ask.text = "Đúng rồi! Phá hết lực nhé"
			_later(0.9, _shoot))
		row.add_child(b)


func _guess() -> void:
	if _lesson.has("aim"):
		_guess_ball()
		return
	_enter(Step.GUESS)
	var cue: Vector2 = _set["cue"]
	if _set.has("seed"):
		_eye = _over_the_table()
	else:
		_stand_behind(cue, _set["pocket"])
	_draw_way()
	var v := _plate(8)
	var ask := _words("Muốn bi 1 vào lỗ này thì che bao nhiêu?", 26)
	v.add_child(ask)
	var row := UiKit.hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	var options: Array = [1.0, 0.75, 0.5, 0.25]
	if _set.has("seed"):
		options = [1.0, _set["cover"], 0.33]
	var turn := signf(_plan["right"]["cut"])
	for c: float in options:
		var b := UiKit.button("", Callable(), 176, 132)
		var col := UiKit.vbox(2)
		col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(col)
		var pic := Picture.new((1.0 - c) * turn, Color.TRANSPARENT, Vector2(150, 78))
		pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.add_child(pic)
		col.add_child(_words(COVERS[c], 24))
		b.pressed.connect(func():
			if c == _set["cover"]:
				for other: Button in row.get_children():
					other.disabled = true
				b.add_theme_stylebox_override("disabled", UiKit.box(UiKit.GOLD.darkened(0.25), 6))
				ask.text = "Đúng rồi! Giờ tự ngắm nhé"
				_later(0.9, _shoot)
			else:
				b.disabled = true
				b.modulate.a = 0.4
				ask.text = "Chưa đúng, %s hơn nữa" % ("mỏng" if c > _set["cover"] else "dày"))
		row.add_child(b)


func _later(secs: float, what: Callable) -> void:
	var turn := _turn
	await get_tree().create_timer(secs).timeout
	if turn == _turn:
		what.call()


func _shoot() -> void:
	_enter(Step.SHOOT)
	_lay_out()
	main._begin_aim()
	main._capture_mouse()


## The teacher plays the right shot: a pot from the player's place, a break seen from above.
func _play_it(then: Callable) -> void:
	_enter(Step.SHOOT)
	_back = then
	_demo = true
	_lay_out()
	main._look_ahead()
	if _set.has("seed"):
		_eye = _over_the_table()
	main.watching = true
	main.state = main.State.AI
	main.ai.show_shot(PackedFloat64Array(_plan["shot"]))


# ---- after the shot ---------------------------------------------------------------
func judge(_first: int) -> void:
	if _demo:
		_demo = false
		main.sim.commit_shot()
		_lay_out()
		_back.call()
		return
	_said = _ask(true)
	main.sim.commit_shot()
	_lay_out()   # as it was: the pictures and the lines are about that
	var good: bool = _said.get("fault", "lost") == ""
	if good:
		_reps += 1
		_misses = 0
	else:
		_misses += 1
	_compare()


func _compare() -> void:
	_enter(Step.COMPARE)
	var good: bool = _said.get("fault", "lost") == ""
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.05, 0.08, 0.62)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.add_child(shade)
	var v := UiKit.vbox(12)
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_top = 70
	v.offset_bottom = -12
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_page.add_child(v)
	if _said.has("shot"):
		var pair := UiKit.hbox(24)
		pair.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(pair)
		var need := sin(_said["right"]["cut"])
		pair.add_child(_card("Bạn vừa đánh", _aside(), RIGHT_RIM if good else WAS_RIM))
		pair.add_child(_card("Đúng phải thế này", need, RIGHT_RIM))
	var line := sentence(_said, _set.has("seed"))
	if _lesson.has("aim") and _said.get("fault", "") in ["thick", "thin"]:
		line = "Ngắm lệch rồi, phải thẳng vào giữa bi %d" % _second()
	v.add_child(_words(line, 34, UiKit.GOLD if good else UiKit.IVORY))
	var row := UiKit.hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var note := ""
	if good and _reps >= REPS and _mixed:
		note = "Xong bài: %s" % _lesson["name"]
		_finish(row)
	elif good:
		if _reps >= REPS:
			note = "Vào %d lần rồi, giờ đổi thế bi" % REPS
			row.add_child(UiKit.primary("Đổi thế", _mix_up, 280))
		elif _mixed:
			row.add_child(UiKit.primary("Thế khác", _next, 280))
		else:
			note = "Đánh lại y như vậy cho quen tay"
			row.add_child(UiKit.primary("Đánh tiếp", _shoot, 280))
	elif _misses >= 2 and not _set.has("seed") and _ease > 0.6:
		note = "Để thầy dời bi lại gần cho dễ"
		row.add_child(UiKit.primary("Thế dễ hơn", _easier, 280))
	else:
		row.add_child(UiKit.primary("Đánh lại", _shoot, 280))
	if note != "":
		v.add_child(_words(note, 22, UiKit.DIM))
	row.add_child(UiKit.button("Xem thầy đánh", _play_it.bind(_compare), 190, 62))
	if _said.has("shot"):
		row.add_child(UiKit.button("Xem kỹ", _detail, 130, 62))
	v.add_child(row)


## How far beside the 1 the player's cue ball came [ball widths, + to the right].
func _aside() -> float:
	var was: Variant = _said["was"]["cut"]
	if was != null:
		return sin(was)
	# past it: on the right if the cue should have turned to the left
	return 1.12 * (signf(_said["off"]) if _said.has("off") else signf(_said["right"]["cut"]))


func _card(title: String, aside: float, rim: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.box(Color("66717a"), 12, rim, 18))
	var v := UiKit.vbox(8)
	p.add_child(v)
	v.add_child(_words(title, 26))
	v.add_child(Picture.new(aside, rim, Vector2(330, 178)))
	return p


func _finish(row: HBoxContainer) -> void:
	var all: Array = GameSettings.read("coach/done", []).duplicate()
	if not _lesson["id"] in all:
		all.append(_lesson["id"])
		GameSettings.write("coach/done", all)
	var i := LESSONS.find(_lesson)
	if i + 1 < LESSONS.size():
		var next: Dictionary = LESSONS[i + 1]
		row.add_child(UiKit.primary("Bài sau: %s" % next["name"], start.bind(next["id"]), 340))
	else:
		row.add_child(UiKit.primary("Chọn bài", main.pick_drill, 280))


func _mix_up() -> void:
	_mixed = true
	_reps = 0
	_next()


func _next() -> void:
	_clear()
	_new_position()
	if _set.has("seed"):   # nothing to guess: every rack is broken alike
		_shoot()
	else:
		_guess()


func _easier() -> void:
	_ease *= 0.75
	_misses = 0
	_next()


## One line on what was wrong.
static func sentence(said: Dictionary, breaking := false) -> String:
	var fault: String = said.get("fault", "lost")
	match fault:
		"lost":
			return "Cú này khó quá, thử lại nhé"
		"":
			if breaking:
				return "Bi 1 vào lỗ giữa! Phá chuẩn"
			return "Vào giữa lỗ! Nhớ lấy hình này" if said["edge"] < 0.4 else "Vào rồi, nhưng lệch về một mép lỗ"
		"luck":
			return "Ăn may! Bi dội lung tung rồi mới rơi, chưa tính"
		"scratch":
			return "Bi 1 vào, nhưng bi cái cũng rơi lỗ"
		"spin":
			return "Ngắm đúng rồi, nhưng đánh lệch tâm bi cái"
		"soft":
			return "Nhẹ tay quá, đánh mạnh hơn"
		"hard":
			return "Mạnh tay quá, đánh vừa thôi"
	var was: Variant = said["was"]["cut"]
	if was == null:
		return "Không chạm bi 1"
	var need: float = said["right"]["cut"]
	if absf(was - need) < 0.03:
		return "Suýt vào! Nhích ngắm một chút thôi"
	if signf(was) != signf(need) and absf(need) > 0.1 and absf(was) > 0.05:
		return "Chạm nhầm bên bi 1"
	if absf(need) < 0.06:
		return "Lệch rồi, cú này phải chạm giữa bi"
	return "Mỏng quá, ngắm dày hơn chút" if absf(was) > absf(need) else "Dày quá, ngắm mỏng hơn chút"


## For who wants the numbers: both shots on the cloth from above.
func _detail() -> void:
	_enter(Step.DETAIL)
	_draw_shots()
	if _set.has("seed"):
		_eye = _over_the_table()
	else:
		_from_above()
	var v := _plate(6)
	var text := "Bạn che %s mặt bi 1, cần %d%%" % [
		"%d%%" % fullness(_said["was"]["cut"]) if _said["was"]["cut"] != null else "0%", fullness(_said["right"]["cut"])]
	if _said.has("aside") and absf(_said["aside"]) >= 0.0005:
		text += ". Ngắm sang %s thêm %d mm" % ["trái" if _said["off"] > 0.0 else "phải", maxi(roundi(absf(_said["aside"]) * 1000.0), 1)]
	v.add_child(_words(text, 22))
	var row := UiKit.hbox(24)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	row.add_child(_words("Đỏ: bạn", 22, WAS_RIM))
	row.add_child(_words("Vàng: đúng", 22, RIGHT_RIM))
	row.add_child(UiKit.button("Quay lại", _compare, 150, 56))


## How much of the ball the cue ball covers as it comes at it, in percent.
static func fullness(cut: float) -> int:
	return roundi((1.0 - sin(minf(absf(cut), PI * 0.5))) * 100.0)


# ---- where to see it from ------------------------------------------------------------
## Where the cue ball is when it meets the 1.
func _contact(said: Dictionary) -> Vector2:
	var at: Variant = said["right"]["at"]
	return Vector2(at[0], at[1]) if at != null else _ball()


## From behind `at` looking along `way`, the lens as long as keeps the pocket in the picture.
func _look(at: Vector2, way: Vector2, back: float, up: float, pocket: Variant, sink := 0.12) -> void:
	var eye := at - way * back
	var a := way.angle()
	var half := 0.12
	if pocket != null:
		var off := wrapf(eye.angle_to_point(pocket) - a, -PI, PI)
		a += off * 0.5
		half = absf(off) * 0.5 + 0.09
	var view: Vector2 = get_viewport().get_visible_rect().size
	var lens := clampf(2.0 * atan(tan(half) * view.y / view.x), deg_to_rad(15.0), deg_to_rad(60.0))
	var far: float = back + main.ball_r
	# a little below the balls: the plate covers the bottom of the picture
	var down: float = up / far + lens * sink
	var e := Vector3(eye.x, eye.y, up + main.ball_r)
	_eye = [e, e + Vector3(cos(a), sin(a), -down), rad_to_deg(lens)]


## Standing behind the cue ball, everything up to the pocket in the picture above the plate.
func _stand_behind(cue: Vector2, pocket: Vector2) -> void:
	const BACK := 0.75
	const UP := 0.62
	const PLATE := 0.40      # of the height of the screen
	var way := cue.direction_to((_ball() + pocket) * 0.5)
	var eye := cue - way * BACK
	var near := atan2(UP, BACK - 0.08)
	var far := atan2(UP, eye.distance_to(pocket) + 0.12)
	# in what the plate and the bar leave free, and as wide as the pocket and the balls lie
	var view: Vector2 = get_viewport().get_visible_rect().size
	var lens := (near - far) / (1.0 - PLATE - 0.12)
	for p: Vector2 in [_ball(), pocket]:
		var side := absf(wrapf(eye.angle_to_point(p) - way.angle(), -PI, PI)) + 0.05
		lens = maxf(lens, 2.0 * atan(tan(side) * view.y / view.x))
	lens = clampf(lens, deg_to_rad(20.0), deg_to_rad(70.0))
	var pitch := near - (0.5 - PLATE) * lens
	var e := Vector3(eye.x, eye.y, UP)
	_eye = [e, e + Vector3(way.x * cos(pitch), way.y * cos(pitch), -sin(pitch)), rad_to_deg(lens)]


func _over_the_table() -> Array:
	var view: Vector2 = get_viewport().get_visible_rect().size
	return [Vector3(0, -2.5, 1.75), Vector3(0, -0.12, 0.0), clampf(34.0 * 1.6 * view.y / view.x, 30.0, 46.0)]


## Straight down on the shot, but for a slant toward where it was played from.
func _from_above() -> void:
	const PITCH := 1.1
	var cue: Vector2 = _set["cue"]
	var pocket: Vector2 = _set["pocket"]
	var d := cue.direction_to(pocket)
	var far := cue.distance_to(pocket) * 1.45 + 0.55
	var mid := (cue + pocket) * 0.5 - d * 0.10
	var at := Vector3(mid.x, mid.y, 0.0)
	_eye = [at + Vector3(-d.x * cos(PITCH), -d.y * cos(PITCH), sin(PITCH)) * far, at, 42.0]


# ---- lines on the cloth --------------------------------------------------------------
## Dashes from the 1 to the pocket it is meant for.
func _draw_way() -> void:
	var im := _lines.mesh as ImmediateMesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var from := _ball()
	var to: Vector2 = _set["pocket"]
	var d := from.direction_to(to)
	var u: float = main.ball_r * 1.3
	while u < from.distance_to(to) - 0.05:
		var a := from + d * u
		var b := from + d * (u + 0.03)
		_trail(im, [[a.x, a.y], [b.x, b.y]], 0.0035, Color(RIGHT, 0.95), 0.0012)
		u += 0.05
	im.surface_end()


## Where the cue ball goes for the break, and the balls between it and the rail or the line.
func _draw_spot() -> void:
	var im := _lines.mesh as ImmediateMesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var spot: Vector2 = _set["cue"]
	var r: float = main.ball_r
	var side := signf(spot.x)
	var from: float = main.table_len * 0.25 * _lesson["line"]
	var gap: float = _lesson["gap"]
	_circle(im, spot, Color(RIGHT, 0.95), 0.0014, r * 1.12, 0.006)
	for i in ceili(gap):
		var x := (from - (2.0 * i + 1.0) * r) * side
		var whole := gap >= i + 1.0
		_circle(im, Vector2(x, spot.y), Color(1, 1, 1, 0.85), 0.0012, r, 0.003, 0.0 if whole else side)
		if not whole:   # half a ball
			_trail(im, [[x, spot.y - r], [x, spot.y + r]], 0.0015, Color(1, 1, 1, 0.85), 0.0012)
	im.surface_end()


func _draw_shots() -> void:
	var im := _lines.mesh as ImmediateMesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := 0.0012
	for shot in [["was", WAS], ["right", RIGHT]]:
		var s: Dictionary = _said[shot[0]]
		_trail(im, s["cue"], 0.0035, Color(shot[1], 0.55), z)
		_trail(im, s["ball"], 0.006, Color(shot[1], 0.95), z + 0.0002)
		if s["at"] != null:
			_circle(im, Vector2(s["at"][0], s["at"][1]), Color(shot[1], 0.95), z + 0.0004)
		z += 0.0006
	im.surface_end()


func _trail(im: ImmediateMesh, way: Array, half: float, color: Color, z: float) -> void:
	im.surface_set_color(color)
	for i in way.size() - 1:
		var a := Vector2(way[i][0], way[i][1])
		var b := Vector2(way[i + 1][0], way[i + 1][1])
		var n := a.direction_to(b).orthogonal() * half
		for p: Vector2 in [a - n, a + n, b + n, a - n, b + n, b - n]:
			im.surface_add_vertex(Vector3(p.x, p.y, z))


## `half`: only the side of it toward +x (1) or -x (-1).
func _circle(im: ImmediateMesh, c: Vector2, color: Color, z: float, r: float = main.ball_r, wide := 0.003, half := 0.0) -> void:
	im.surface_set_color(color)
	for k in 40:
		var a := Vector2.from_angle(k * TAU / 40.0 - PI * 0.5)
		var b := Vector2.from_angle((k + 1) * TAU / 40.0 - PI * 0.5)
		if (a.x + b.x) * half < 0.0:
			continue
		for p in [a * (r - wide), a * r, b * r, a * (r - wide), b * r, b * (r - wide)]:
			im.surface_add_vertex(Vector3(c.x + p.x, c.y + p.y, z))
