# Copyright (c) 2026 Bida Sim fork authors.
#
# coach.gd — "Thầy AI": one ball to pot at a time. Once the balls have come to rest the
# teacher says what was wrong and by how much, draws the shot beside the right one, plays
# the right one if asked, and lets the player have another go at the same position. All
# numbers come from the kernel (coach.rs). Nothing is drawn while the player aims: the
# game has no aiming aids, and the eye has to learn it.
class_name Coach
extends Practice

const LESSON := {"id": "coach", "name": "Thầy AI", "tries": 1, "run": ""}
# name, cut from .. to [degrees], ball to pocket and cue ball to ball [m]
const LEVELS := [
	["Bi thẳng", 0.0, 3.0, 0.45, 0.35],
	["Cắt dày", 10.0, 22.0, 0.45, 0.40],
	["Nửa bi", 24.0, 36.0, 0.50, 0.45],
	["Cắt mỏng", 38.0, 52.0, 0.50, 0.45],
	["Mọi góc, xa hơn", 5.0, 50.0, 0.85, 0.80],
]
const UP_AFTER := 3             # new positions potted in a row to go up a level
const RIGHT := Color(0.95, 0.52, 0.02)      # deep: the exposure of the hall washes colours out
const WAS := Color(0.80, 0.05, 0.04)

var _card: PanelContainer
var _title: Label
var _body: Label
var _legend: Label
var _buttons: VBoxContainer
var _lines: MeshInstance3D
var _set := {}                  # this position: balls, cue, pocket, cut [deg]
var _said := {}                 # what coach.rs made of the shot
var _with := "play"             # the cue it was played with
var _demo := false              # the teacher is playing
var _fresh := true              # first go at this position
var _streak := 0
var _eye: Array = []            # [eye, target], kernel metres, while the card is up


func _ready() -> void:
	super()
	_lines = MeshInstance3D.new()
	_lines.mesh = ImmediateMesh.new()
	_lines.material_override = _ring.material_override
	_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	main.kroot.add_child(_lines)
	_card = PanelContainer.new()
	_card.theme = UiKit.theme()
	_card.add_theme_stylebox_override("panel", UiKit.plate(22))
	_card.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_card.offset_left = 16 + UiKit.safe_inset().x
	_card.visible = false
	var v := UiKit.vbox(10)
	_card.add_child(v)
	_title = UiKit.label("", 38, UiKit.GOLD, UiKit.TITLE)
	_body = UiKit.label("", 20)
	_legend = UiKit.label("Vàng: đường đúng.  Đỏ: cú của bạn.", 17, UiKit.DIM)
	for l: Label in [_title, _body, _legend]:
		l.custom_minimum_size.x = 340
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
	_buttons = UiKit.vbox(8)
	v.add_child(_buttons)
	main.ui.add_child(_card)


func reviewing() -> bool:
	return _card != null and _card.visible


func camera() -> Array:
	return _eye if reviewing() else []


func start(_id: String) -> void:
	stop()
	drill = LESSON
	_streak = 0
	_next_try()


func stop() -> void:
	super()
	if main.ai:
		main.ai.cancel()
	main.watching = false
	_demo = false
	_hide()


func _hide() -> void:
	_eye = []
	if _card:
		_card.visible = false
		(_lines.mesh as ImmediateMesh).clear_surfaces()


static func level() -> int:
	return clampi(GameSettings.read("coach/level", 0), 0, LEVELS.size() - 1)


# ---- the position ---------------------------------------------------------------
## A pot at one of the corners, cut within the bounds of the level.
static func position(at_level: int, r: float, rng: RandomNumberGenerator) -> Dictionary:
	var l: Array = LEVELS[at_level]
	for i in 200:
		var pocket := Vector2(CORNER.x * (1 if rng.randf() < 0.5 else -1), CORNER.y * (1 if rng.randf() < 0.5 else -1))
		# out of the corner, not too close along either rail
		var way := (-pocket).normalized().rotated(rng.randf_range(-0.28, 0.28))
		var ball: Vector2 = pocket + way * (l[3] + rng.randf_range(-0.08, 0.15))
		var cut := deg_to_rad(rng.randf_range(l[1], l[2])) * (1 if rng.randf() < 0.5 else -1)
		var ghost := ball + way * r * 2.0
		var cue: Vector2 = ghost + way.rotated(cut) * (l[4] + rng.randf_range(-0.05, 0.15))
		# room for the bridge hand, or the rail lifts the cue
		if absf(cue.x) < 0.50 and absf(cue.y) < 1.13 and absf(ball.x) < 0.58 and absf(ball.y) < 1.2:
			return {"balls": {SPOT_BALL: ball}, "cue": cue, "pocket": pocket, "cut": absf(rad_to_deg(cut))}
	return {"balls": {SPOT_BALL: CORNER - DIAGONAL * 0.5}, "cue": CORNER - DIAGONAL * 1.0, "pocket": CORNER, "cut": 0.0}


func _next_try() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_set = position(level(), main.ball_r, rng)
	_fresh = true
	_again()


## The same position once more.
func _again() -> void:
	_turn += 1
	_hide()
	_demo = false
	main.watching = false
	_lay(_set["balls"], _set["cue"])
	_show_score()
	_go(main.Hand.NONE)
	main._capture_mouse()


## The teacher plays the right shot, from the player's place behind the cue.
func _play_it() -> void:
	_turn += 1
	_hide()
	_demo = true
	_lay(_set["balls"], _set["cue"])
	main._aim_at_ball(SPOT_BALL)
	main.hand = main.Hand.NONE
	main._look_ahead()
	main._take_cue(_with)
	main.watching = true
	main.state = main.State.AI
	main.ai.show_shot(PackedFloat64Array(_said["shot"]))


func _show_score() -> void:
	_panel.visible = true
	_name.text = "Thầy AI"
	_facts[0].text = "Cấp %d/%d: %s" % [level() + 1, LEVELS.size(), LEVELS[level()][0]]
	_facts[1].text = "%d/%d bi liền" % [_streak, UP_AFTER] if level() < LEVELS.size() - 1 else "%d bi liền" % _streak
	_facts[2].text = "Góc cắt %d°" % roundi(_set["cut"])
	_panel.reset_size()


# ---- after the shot ---------------------------------------------------------------
func judge(_first: int) -> void:
	if not _demo:
		var p: Vector2 = _set["pocket"]
		var got: Variant = JSON.parse_string(main.sim.coach(SPOT_BALL, p.x, p.y))
		_said = got if got is Dictionary else {}
		_with = main._shot_cue
	main.sim.commit_shot()
	main._apply_samples(main.sim.rest_samples())
	main.state = main.State.WAIT
	main.watching = false
	if _demo:
		_say("Thầy vừa đánh", _why_right())
		return
	var good: bool = _said.get("fault", "lost") == ""
	var up := false
	if _fresh:
		_streak = _streak + 1 if good else 0
		up = _streak >= UP_AFTER and level() < LEVELS.size() - 1
		if up:
			_streak = 0
			GameSettings.write("coach/level", level() + 1)
	_fresh = false
	_show_score()
	var words := verdict(_said)
	if up:
		words[1] += "\nVào %d bi liền, lên cấp %d: %s." % [UP_AFTER, level() + 1, LEVELS[level()][0].to_lower()]
	_say(words[0], words[1])


func _say(title: String, text: String) -> void:
	_title.text = title
	_body.text = text
	_legend.visible = _said.has("shot") and not _demo
	for b in _buttons.get_children():
		b.queue_free()
		_buttons.remove_child(b)
	var next := func(): _next_try()
	var again := func(): _again()
	var good: bool = _said.get("fault", "") == "" and not _demo
	_buttons.add_child(UiKit.primary("Cú khác" if good else "Đánh lại", next if good else again, 340))
	if _said.has("shot"):
		_buttons.add_child(UiKit.button("Xem lại lần nữa" if _demo else "Xem thầy đánh", _play_it, 340))
	_buttons.add_child(UiKit.button("Đánh lại" if good else "Cú khác", again if good else next, 340))
	_card.visible = true
	_card.reset_size()
	if _said.has("shot"):
		_draw_shots()
	_look()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## How much of the ball the cue ball covers as it comes at it, in percent.
static func fullness(cut: float) -> int:
	return roundi((1.0 - sin(minf(absf(cut), PI * 0.5))) * 100.0)


static func _side(turn: float) -> String:
	return "trái" if turn > 0.0 else "phải"


## [title, words] for what coach.rs found.
static func verdict(said: Dictionary) -> Array:
	var fault: String = said.get("fault", "lost")
	if fault == "lost":
		return ["Thế này khó", "Từ chỗ này không có đường vào lỗ gọn. Thử cú khác nhé."]
	var off: float = said["off"]
	var aside := absf(said["aside"]) * 1000.0
	var move := "Lần sau ngắm sang %s thêm %s ở chỗ bi 1." % [_side(off), _mm(aside)]
	var need := fullness(said["right"]["cut"])
	var was: Variant = said["was"]["cut"]
	match fault:
		"":
			if said["edge"] < 0.4:
				return ["Vào giữa lỗ!", "Chuẩn. Cú này bạn chạm %d%% mặt bi, nhớ lấy hình này." % need]
			return ["Vào lỗ", "Được rồi, nhưng bi vào lệch về một mép lỗ. Muốn vào giữa thì ngắm sang %s thêm %s." % [_side(off), _mm(aside)]]
		"luck":
			return ["Ăn may!", "Bi dội ra rồi mới rơi lỗ, cú này chưa tính. " + move]
		"scratch":
			return ["Bi cái rơi lỗ", "Bi 1 vào rồi nhưng bi cái cũng rơi. Đánh nhẹ hơn, hoặc hạ điểm đánh xuống để bi cái không chạy theo."]
		"spin":
			return ["Lệch vì áp phê", "Ngắm thì đúng rồi. Đánh lệch tâm làm bi cái đi chệch đi. Đánh vào giữa bi, ngắm y như vậy là vào."]
		"soft":
			return ["Nhẹ tay quá", "Lực này bi không tới lỗ, còn thiếu %d cm. Kéo cơ dài hơn chút.%s" % [
				roundi(said["short"] * 100.0), "" if said["edge"] < 1.0 else " " + move]]
		"hard":
			return ["Mạnh tay quá", "Đánh mạnh thế này lỗ hẹp lại, bi dội ra. Đánh vừa tay thôi.%s" % ("" if said["edge"] < 1.0 else " " + move)]
	if not said["hit"] or was == null:
		return ["Không chạm bi", "Bi cái đi trượt bi 1. " + move]
	if need >= 95:
		return ["Lệch sang %s" % _side(-off), "Cú này gần như thẳng, phải chạm đúng giữa bi. " + move]
	if absi(fullness(was) - need) <= 2:
		return ["Suýt vào", "Bi chạm mép lỗ dội ra. " + move]
	# on the wrong side of the ball, or on the right one but too full or too thin
	var thin: bool = signf(was) == signf(said["right"]["cut"]) and absf(was) > absf(said["right"]["cut"])
	return ["Mỏng quá" if thin else "Dày quá",
		"Bạn chạm %d%% mặt bi, cú này cần %d%%. %s" % [fullness(was), need, move]]


static func _mm(x: float) -> String:
	return "%d mm" % maxi(roundi(x), 1) if x < 100.0 else "%d cm" % roundi(x / 10.0)


func _why_right() -> String:
	var need := fullness(_said["right"]["cut"])
	if need >= 95:
		return "Thẳng một đường: đầu cơ, bi cái, bi 1 và lỗ. Giờ tới lượt bạn."
	return "Vòng vàng là chỗ bi cái phải nằm lúc chạm, che %d%% mặt bi 1. Nhớ chỗ đó rồi đánh lại." % need


# ---- lines on the cloth --------------------------------------------------------------
func _draw_shots() -> void:
	var im := _lines.mesh as ImmediateMesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := 0.0012
	for shot in ([["right", RIGHT]] if _demo else [["was", WAS], ["right", RIGHT]]):
		var s: Dictionary = _said[shot[0]]
		_trail(im, s["cue"], 0.0035, Color(shot[1], 0.55), z)
		_trail(im, s["ball"], 0.006, Color(shot[1], 0.95), z + 0.0002)
		if s["at"] != null:
			_circle(im, Vector2(s["at"][0], s["at"][1]), Color(shot[1], 0.95), z + 0.0004)
		z += 0.0006
	var b: Vector2 = _set["balls"][SPOT_BALL]
	_circle(im, b, Color(UiKit.IVORY, 0.9), z)
	im.surface_end()


func _trail(im: ImmediateMesh, way: Array, half: float, color: Color, z: float) -> void:
	im.surface_set_color(color)
	for i in way.size() - 1:
		var a := Vector2(way[i][0], way[i][1])
		var b := Vector2(way[i + 1][0], way[i + 1][1])
		var n := a.direction_to(b).orthogonal() * half
		for p: Vector2 in [a - n, a + n, b + n, a - n, b + n, b - n]:
			im.surface_add_vertex(Vector3(p.x, p.y, z))


func _circle(im: ImmediateMesh, c: Vector2, color: Color, z: float) -> void:
	im.surface_set_color(color)
	var r: float = main.ball_r
	for k in 40:
		var a := Vector2.from_angle(k * TAU / 40.0)
		var b := Vector2.from_angle((k + 1) * TAU / 40.0)
		for p in [a * (r - 0.003), a * r, b * r, a * (r - 0.003), b * r, b * (r - 0.003)]:
			im.surface_add_vertex(Vector3(c.x + p.x, c.y + p.y, z))


## From behind the shot and well above it, all of it to the right of the card.
func _look() -> void:
	const PITCH := 1.0
	var cue: Vector2 = _set["cue"]
	var pocket: Vector2 = _set["pocket"]
	var ball: Vector2 = _set["balls"][SPOT_BALL]
	var d := (pocket - cue).normalized()
	var side := Vector2(d.y, -d.x)      # to the right
	var wide := absf((ball - cue).dot(side))
	var far := maxf(cue.distance_to(pocket) * 1.25, wide * 3.0) + 0.55
	var mid := (cue + pocket) * 0.5 - side * far * 0.24
	var at := Vector3(mid.x, mid.y, 0.0)
	_eye = [at + Vector3(-d.x * cos(PITCH), -d.y * cos(PITCH), sin(PITCH)) * far, at]
