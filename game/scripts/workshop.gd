# Copyright (c) 2026 Bida Sim fork authors.
#
# workshop.gd — the bench where the player puts the playing cue together: the cue itself,
# large, and under it the parts for the place that is being looked at. Dragging turns the
# cue and slides along it. What was chosen is on the cue at once, and saved; a part that is
# still a prize is only shown on it.
class_name Workshop
extends Control

signal done
signal changed

# where the camera looks for each slot: metres from the tip, how much of the cue it sees [m],
# from how far to the side (+ from the butt) [rad], and its lens [deg]
const LOOK := {
	"cue": Vector4(1.05, 1.06, 0.36, 30), "shaft": Vector4(0.33, 0.74, -0.34, 30), "tip": Vector4(0.026, 0.100, -0.25, 14),
	"fore": Vector4(0.922, 0.40, 0.0, 14), "wrap": Vector4(1.213, 0.33, 0.0, 14), "sleeve": Vector4(1.395, 0.24, 0.15, 14),
	"ring": Vector4(1.385, 0.26, 0.15, 14), "weight": Vector4(1.05, 1.06, 0.36, 30),
}
const PITCH := 0.62                # from above: the lamp lies along the cue

static var _slot := "cue"          # the place last looked at

var _stage: Control
var _picture: TextureRect
var _view: SubViewport
var _cam: Camera3D
var _cue: CueStick
var _name: Label
var _about: Label
var _stars: Control
var _grade := 0                    # stars of the cue on the bench; 0: none to show
var _bars: Array[Bar] = []
var _strip: ScrollContainer
var _at := Vector4.ZERO           # where the camera is now, as LOOK
var _to := Vector4.ZERO
var _turn := 0.0
var _spin := 0.4                   # turns by itself until it is touched [rad/s]


## How good the cue is at something, and a mark where the standard one is.
class Bar extends Control:
	var title := ""
	var now := 0.0
	var usual := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(150, 44)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_string(UiKit.HEAD, Vector2(0, 20), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UiKit.IVORY)
		draw_style_box(UiKit.box(UiKit.LINE, 4), Rect2(0, 29, size.x, 8))
		draw_style_box(UiKit.box(UiKit.CHALK, 4), Rect2(0, 29, maxf(size.x * now, 8.0), 8))
		draw_rect(Rect2(size.x * usual - 1.0, 25, 2, 16), UiKit.IVORY)


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	_backdrop()
	_build_view()
	var side := maxf(48.0, UiKit.safe_inset().x + 12.0)
	var col := UiKit.vbox(10)
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.offset_top = 20
	col.offset_bottom = -maxf(16.0, UiKit.safe_inset().y)
	add_child(col)
	var row := func(c: Control):
		var m := MarginContainer.new()
		m.add_theme_constant_override("margin_left", int(side))
		m.add_theme_constant_override("margin_right", int(side))
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.add_child(c)
		col.add_child(m)
	var head := UiKit.hbox(16)
	row.call(head)
	var title := UiKit.label("Xưởng cơ", 54, UiKit.IVORY, UiKit.TITLE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var out := UiKit.primary("Xong", done.emit, 130)
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(out)

	_stage = Control.new()
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.custom_minimum_size.y = 120
	_stage.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_stage.gui_input.connect(_handle)
	resized.connect(_resize)
	col.add_child(_stage)

	var info := UiKit.hbox(28)
	row.call(info)
	var words := UiKit.vbox(-2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(words)
	_name = UiKit.label("", 30, UiKit.IVORY, UiKit.HEAD)
	_about = UiKit.label("", 19, UiKit.DIM)
	var named := UiKit.hbox(20)
	words.add_child(named)
	named.add_child(_name)
	_stars = Control.new()
	_stars.custom_minimum_size = Vector2(230, 30)
	_stars.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_stars.draw.connect(func():
		if _grade > 0:
			UiKit.stars(_stars, Vector2(9, 16), _grade, 9.0))
	named.add_child(_stars)
	words.add_child(_about)
	for i in 3:
		_bars.append(Bar.new())
		_bars[i].size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info.add_child(_bars[i])
	var track := PanelContainer.new()
	track.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	UiKit.segments(track, CueParts.SLOTS, _slot, _show, 126, 50)
	row.call(track)
	_strip = ScrollContainer.new()
	_strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_strip.custom_minimum_size.y = 128
	row.call(_strip)
	_show(_slot)
	_at = _to * Vector4(1.0, 1.25, 1.0, 1.0)


# ---- the bench ------------------------------------------------------------------
func _backdrop() -> void:
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.set_color(0, Color("3a5160"))
	g.gradient.set_color(1, Color("0b1319"))
	g.gradient.add_point(0.45, Color("1b2c38"))
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.36)
	g.fill_to = Vector2(1.12, 0.36)
	g.width = 256
	g.height = 256
	var back := TextureRect.new()
	back.texture = g
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)


func _build_view() -> void:
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	var env := Environment.new()       # as over the table (main.gd): cue.gdshader counts on it
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.1
	_cam = Camera3D.new()
	_cam.environment = env
	_cam.near = 0.02
	_cam.far = 20.0
	_view.add_child(_cam)
	_cue = CueStick.new()              # along z, its middle under the middle of the lamp
	_cue.position.z = -CueStick.LONG["play"] * 0.5
	_view.add_child(_cue)
	_cue.set_cloth(Color("2a3b46"))
	_picture = TextureRect.new()
	_picture.texture = _view.get_texture()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)               # behind everything: the cue may reach out of its place
	_resize()


## The pixels of the screen, not the units of the layout.
func _resize() -> void:
	var fine := float(get_window().size.y) / maxf(get_viewport_rect().size.y, 1.0)
	_view.size = Vector2i((get_viewport_rect().size * fine).clamp(Vector2(16, 16), Vector2(4096, 4096)))


func _process(dt: float) -> void:
	_turn += _spin * dt
	_at = _at.lerp(_to, 1.0 - exp(-7.0 * dt))
	_cue.rotation.z = _turn
	var high := _at.y * size.y / maxf(size.x, 1.0)          # what the camera sees from top to bottom [m]
	var far := high / (2.0 * tan(deg_to_rad(_at.w) * 0.5))
	var mid := Vector3(0, 0, _at.x + _cue.position.z)
	var from := Vector3(-cos(PITCH), sin(PITCH), 0.0).rotated(Vector3.UP, _at.z)          # the tip on the left
	_cam.fov = _at.w
	_cam.v_offset = (_stage.get_global_rect().get_center().y / maxf(size.y, 1.0) - 0.5) * high
	_cam.look_at_from_position(mid + from * far, mid)


func _handle(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_spin = 0.0
		_turn += ev.relative.y * 0.012
		_to.x = clampf(_to.x - ev.relative.x * _at.y / maxf(_stage.size.x, 1.0), 0.0, CueStick.LONG["play"])
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_to.y = clampf(_to.y * (0.87 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 1.15), 0.08, 1.7)


# ---- the parts ------------------------------------------------------------------
func _show(slot: String) -> void:
	_slot = slot
	_to = LOOK[slot]
	_spin = 0.4
	for c in _strip.get_children():
		_strip.remove_child(c)
		c.queue_free()
	var row := UiKit.hbox(10)
	_strip.add_child(row)
	var group := ButtonGroup.new()
	var build := CueParts.chosen()
	var now: String = CueParts.cue_of(build) if slot == "cue" else build[slot]
	var all := CueParts.options(slot)
	var own := func(o): return CueParts.owned(slot, o["id"])
	# whole cues by their stars; of parts, what can be had comes first
	for o in all if slot == "cue" else all.filter(own) + all.filter(func(o): return not own.call(o)):
		var b := UiKit.button("", _pick.bind(slot, o["id"]), 268 if slot == "cue" else (150 if slot in ["tip", "ring", "weight"] else 212), 112)
		b.toggle_mode = true
		b.set_meta("sfx", "step" if own.call(o) else "no")
		b.button_group = group
		b.set_pressed_no_signal(o["id"] == now)
		for st in ["pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(st, Slant.Box.new(Color("2f86ab"), Color("174f6a"), Slant.BRIGHT, 1.0))
		b.mouse_filter = Control.MOUSE_FILTER_PASS          # a finger on it can also drag the row
		b.draw.connect(_draw_part.bind(b, slot, o, _pictures(slot, o["id"])))
		row.add_child(b)
		if b.button_pressed:
			_strip.ensure_control_visible.call_deferred(b)
	_tell()


func _pick(slot: String, id: String) -> void:
	if not CueParts.owned(slot, id):
		_tell(CueParts.whole(id) if slot == "cue" else {slot: id})
		_about.text = Lang.t("Thắng %s để dùng") % Lang.t(Cup.CUPS[Cup.giving("cue", id)]["name"])
		return
	CueParts.choose(slot, id)
	_tell()
	changed.emit()


## The cue as it now is, and in words. `trying`: parts held against it that are not the player's.
func _tell(trying := {}) -> void:
	var build := CueParts.chosen().merged(trying, true)
	_cue.dress(build)
	_cue.take("play")
	if _slot == "cue":
		var id := CueParts.cue_of(build)
		_name.text = CueParts.name_of(id) if id != "" else Lang.t("Cơ tự ráp")
		_about.text = Lang.t("Ngọn %s, tẩy %s, nặng %s") % [Lang.t(CueParts.part("shaft", build["shaft"])["name"]).to_lower(),
			Lang.t(CueParts.part("tip", build["tip"])["name"]).to_lower(), CueParts.part("weight", build["weight"])["name"]]
	else:
		var p := CueParts.part(_slot, build[_slot])
		_name.text = p["name"]
		_about.text = p.get("about", Lang.t("Chỉ đổi hình thức"))
	_grade = CueParts.stars_of(CueParts.cue_of(build)) if _slot == "cue" else 0
	_stars.queue_redraw()
	var s := CueParts.strengths(build)
	for i in s.size():
		_bars[i].title = s[i][0]
		_bars[i].now = clampf(s[i][1], 0.0, 1.0)
		_bars[i].usual = s[i][2]
		_bars[i].queue_redraw()


## What lies on a card: [[picture, share of the width], ...].
func _pictures(slot: String, id: String) -> Array:
	var side := func(s: String) -> Texture2D: return load("res://assets/cues/side/%s_%s.webp" % [s, id])
	match slot:
		"cue": return [[side.call("fore"), 0.46], [side.call("wrap"), 0.36], [side.call("sleeve"), 0.18]]
		"tip", "weight": return []
	return [[side.call(slot), 1.0]]


func _draw_part(b: Button, slot: String, o: Dictionary, pictures: Array) -> void:
	var own := CueParts.owned(slot, o["id"])
	var fade := Color(1, 1, 1, 1.0 if own else 0.55)
	var w := b.size.x - 28.0
	b.draw_string(UiKit.HEAD, Vector2(14, 31), Lang.t(o["name"]), HORIZONTAL_ALIGNMENT_LEFT, w, 21, UiKit.IVORY if own else UiKit.DIM)
	var x := 14.0
	for p in pictures:
		var tex: Texture2D = p[0]
		var from := Rect2(Vector2.ZERO, tex.get_size())
		if slot == "shaft":                                 # a piece out of the middle, or it is a hair
			from = Rect2(tex.get_width() * 0.62, 6, w * 28.0 / 40.0, 28)
		b.draw_texture_rect_region(tex, Rect2(x, 48, w * p[1], 40), from, fade)
		x += w * p[1]
	match slot:
		"tip":
			var c: Color = o["color"].lightened(0.10)
			var mid := Vector2(b.size.x * 0.5, 0)
			var r: float = 26.0 * 0.0106 / o["curve"]             # its dome, a little overdone
			b.draw_style_box(UiKit.box(UiKit.IVORY, 0), Rect2(mid.x - 25, 84, 50, 20))
			b.draw_rect(Rect2(mid.x - 25, 81, 50, 3), UiKit.INK)
			var dome := PackedVector2Array([Vector2(mid.x - 26, 81), Vector2(mid.x - 25, 58)])
			for i in 13:
				var q := lerpf(-1.0, 1.0, i / 12.0)
				dome.append(Vector2(mid.x + q * 25.0, 58.0 - r * 0.36 * (1.0 - q * q)))
			dome.append(Vector2(mid.x + 26, 81))
			b.draw_colored_polygon(dome, c)
			b.draw_polyline(dome, c.lightened(0.25), 1.5, true)
		"weight":
			b.draw_multiline_string(UiKit.BODY, Vector2(14, 60), Lang.t(o["about"]), HORIZONTAL_ALIGNMENT_LEFT, w, 17, 2, UiKit.DIM)
	if slot == "cue":
		UiKit.stars(b, Vector2(21, 100), o["stars"], 5.5)
	if not own:
		b.draw_string(UiKit.BODY, Vector2(164 if slot == "cue" else 14, 105), ("%s" if slot == "cue" else Lang.t("Thắng %s")) % Lang.t(Cup.CUPS[Cup.giving("cue", o["id"])]["name"]),
			HORIZONTAL_ALIGNMENT_RIGHT if slot == "cue" else HORIZONTAL_ALIGNMENT_LEFT, w - 150.0 if slot == "cue" else w, 15, UiKit.IVORY)
