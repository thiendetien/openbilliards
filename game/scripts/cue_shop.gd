# Copyright (c) 2026 Bida Sim fork authors.
#
# cue_shop.gd — the cues: all of them on the left, the one being looked at large on the right,
# taken apart, butt and shaft side by side, and under it the one thing to do with it. Looking
# costs nothing and changes nothing. Dragging turns the cue and slides along it, the wheel or two fingers
# bring it closer.
class_name CueShop
extends HBoxContainer

signal changed                     # another cue is in use
signal to_packs                    # ... or to see the pack it is in
signal to_cups                     # the player wants to go and win this one

# where the camera looks: metres from the tip, how much it sees (1: all of the cue, as
# large as fits), and from how far to the side (+ from the butt) [rad]
const LOOK := {"pair": Vector3(1.105, 1.0, 0.0), "near": Vector3(1.378, 0.49, 0.62)}
const PAIR := Vector2(0.785, 0.078)          # both halves together: long and wide [m]
const GAP := 0.046                 # from the middle of one to the middle of the other [m]
const LENS := 28.0                 # [deg]
const PITCH := 0.62                # from above: the lamp lies along the cue

static var _part := "near"

var with_cups := true              # false in a match: there is no way to the cups from there
var _seen := ""                    # the cue being looked at
var _stage: Control
var _view: SubViewport
var _cam: Camera3D
var _cue: CueStick
var _name: Label
var _stars: Control
var _about: Label
var _story: Label
var _sure := false                 # the next press buys it
var _do: Button
var _cards := {}                   # id: Button
var _pictures := {}                # id: [Texture2D, ...], what lies on its card
var _at := Vector3.ZERO            # where the camera is now, as LOOK
var _to := Vector3.ZERO
var _turn := 0.0
var _fingers := {}                 # those on the picture: index, where
var _pinched := false              # there were two: what is left of them does not turn it
var _spin := 0.4                   # turns by itself until it is touched [rad/s]


## Two cards side by side, row under row, along the slope of the page however far it is scrolled.
class Rack extends Container:
	const HIGH := 108.0
	const GAP := 12.0
	const BAR := 14.0                  # room for the mark that shows how far down this is
	var scroll: ScrollContainer

	func _init(p_scroll: ScrollContainer) -> void:
		scroll = p_scroll
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.get_v_scroll_bar().value_changed.connect(func(_v):
			queue_sort()
			queue_redraw())
		scroll.resized.connect(queue_sort)

	func _get_minimum_size() -> Vector2:
		var rows := ceilf(get_child_count() / 2.0)
		return Vector2(400, rows * (HIGH + GAP) + 4.0)

	func top_of(i: int) -> float:
		return 3.0 + (i >> 1) * (HIGH + GAP)

	func _notification(what: int) -> void:
		if what != NOTIFICATION_SORT_CHILDREN:
			return
		var wide := (size.x - GAP * 2.0 - BAR) * 0.5
		for i in get_child_count():
			fit_child_in_rect(get_child(i), Rect2((i & 1) * (wide + GAP), top_of(i), wide, HIGH))

	func _draw() -> void:
		var high := scroll.size.y
		if size.y <= high + 1.0:
			return
		var at := func(y: float) -> Vector2: return Vector2(size.x - 3.0, y + scroll.scroll_vertical)
		var from := high * scroll.scroll_vertical / size.y
		draw_line(at.call(3.0), at.call(high - 3.0), Color(1, 1, 1, 0.14), 4.0)
		draw_line(at.call(from + 3.0), at.call(from + high * high / size.y - 3.0), Color(UiKit.IVORY, 0.6), 4.0)


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)


func _ready() -> void:
	_seen = CueParts.chosen()
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	add_child(scroll)
	var rack := Rack.new(scroll)
	scroll.add_child(rack)
	for c in CueParts.CUES:
		var id: String = c[0]
		var b := UiKit.button("", _look.bind(id), 0, 0, "Card")
		b.set_meta("sfx", "step")
		b.mouse_filter = Control.MOUSE_FILTER_PASS          # a finger on it can also drag the list
		b.draw.connect(_draw_card.bind(b, id))
		rack.add_child(b)
		_cards[id] = b
		_pictures[id] = ["fore", "wrap", "sleeve"].map(func(p): return load("res://assets/cues/side/%s_%s.webp" % [p, id]))

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_stretch_ratio = 1.35
	card.add_theme_stylebox_override("panel", Slant.Box.new(Slant.GLASS, Slant.GLASS_LOW, 24).flat())
	add_child(card)
	var col := UiKit.vbox(8)
	card.add_child(col)
	var track := PanelContainer.new()
	UiKit.segments(track, [["near", "Chuôi cơ"], ["pair", "Cả cây"]], _part, _show, 118, 46)
	_stage = Control.new()
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.custom_minimum_size.y = 110
	_stage.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_stage.gui_input.connect(_handle)
	col.add_child(_stage)
	_build_view()
	_stage.add_child(track)            # in the corner the cue leaves free
	_stage.resized.connect(func():
		_resize()
		_show(_part))
	var named := UiKit.hbox(18)
	col.add_child(named)
	_name = UiKit.label("", 42, UiKit.IVORY, UiKit.LOUD)
	named.add_child(_name)
	_stars = Control.new()
	_stars.custom_minimum_size = Vector2(230, 30)
	_stars.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_stars.draw.connect(func(): UiKit.stars(_stars, Vector2(10, 16), CueParts.stars_of(_seen), 9.0))
	named.add_child(_stars)
	_about = UiKit.label("", 19, UiKit.DIM)
	col.add_child(_about)
	_story = UiKit.label("", 19, UiKit.IVORY)
	_story.clip_text = true            # (its length must not widen the card)
	col.add_child(_story)
	_do = UiKit.primary("", _act)
	col.add_child(_do)
	_show(_part)
	_at = _to
	_look(_seen)
	(func(): scroll.scroll_vertical = int(rack.top_of(_cards.keys().find(_seen)) - (scroll.size.y - Rack.HIGH) * 0.5)).call_deferred()


# ---- the list -------------------------------------------------------------------
func _look(id: String) -> void:
	_seen = id
	_sure = false
	_cue.dress(id)
	_cue.take("play")
	_name.text = CueParts.name_of(id)
	_stars.queue_redraw()
	var own := CueParts.owned(id)
	var used := id == CueParts.chosen()
	var shaft := Lang.t(CueParts.SHAFTS[CueParts.cue(id)["shaft"]])
	if own:
		_about.text = shaft + ". " + Lang.t("Càng nhiều sao, đánh áp phê càng ít bạt.")
		_do.text = Lang.t("Đang dùng") if used else Lang.t("Dùng cây này")
		_do.disabled = used
		_story.text = CueLog.words(id)
		var got := CueLog.bands(id)
		if got > 0:
			_story.text = Lang.t(CueLog.NAMES[got - 1]) + ". " + _story.text
	elif Wallet.price("cue", id) > 0:
		var cost := Wallet.price("cue", id)
		_about.text = shaft + ". " + Lang.t("Càng nhiều sao, đánh áp phê càng ít bạt.")
		_story.text = Lang.t("Giá %s xu, bạn có %s.") % [Wallet.number(cost), Wallet.number(Wallet.coins())]
		_do.disabled = Wallet.coins() < cost
		if _do.disabled:
			_story.text += " " + (Lang.t("Hôm nay còn kiếm được %d.") % Wallet.left_today() if Wallet.left_today() > 0 else Lang.t("Hôm nay đã nhận đủ xu."))
		_do.text = Lang.t("Chưa đủ xu") if _do.disabled else Lang.t("Mua")
	elif id in Wallet.PACK:
		_about.text = shaft + ". " + Lang.t("Càng nhiều sao, đánh áp phê càng ít bạt.")
		_story.text = Lang.t("Có trong gói Mở khóa tất cả.")
		_do.text = Lang.t("Xem gói") if Packs.on_sale() else Lang.t("Chưa mở bán")
		_do.disabled = not (Packs.on_sale() and with_cups)
	else:
		var cup: String = Lang.t(Cup.CUPS[Cup.giving("cue", id)]["name"])
		_about.text = shaft + ". " + Lang.t("Càng nhiều sao, đánh áp phê càng ít bạt.")
		_story.text = Lang.t("Phần thưởng của %s.") % cup
		_do.text = (Lang.t("Tới %s") if with_cups else Lang.t("Thắng %s để nhận")) % cup
		_do.disabled = not with_cups
	for other: String in _cards:
		var b: Button = _cards[other]
		b.theme_type_variation = "CardOn" if other == id else "Card"
		b.queue_redraw()


func _act() -> void:
	var cost := Wallet.price("cue", _seen)
	if not CueParts.owned(_seen) and cost > 0:
		if not _sure:
			_sure = true
			_do.text = Lang.t("Bấm lần nữa để mua")
			return
		else:
			Wallet.buy("cue", _seen)
		_look(_seen)
		return
	if not CueParts.owned(_seen):
		(to_packs if _seen in Wallet.PACK else to_cups).emit()
		return
	CueParts.choose(_seen)
	_look(_seen)
	changed.emit()


func _draw_card(b: Button, id: String) -> void:
	var own := CueParts.owned(id)
	var w := b.size.x - 28.0
	b.draw_string(UiKit.SAY, Vector2(18, 29), CueParts.name_of(id), HORIZONTAL_ALIGNMENT_LEFT, w, 21, UiKit.IVORY if own else UiKit.DIM)
	var x := 14.0
	for i in 3:
		var part: float = [0.46, 0.36, 0.18][i] * w
		b.draw_texture_rect(_pictures[id][i], Rect2(x, 41, part, 34), false, Color(1, 1, 1, 1.0 if own else 0.45))
		x += part
	UiKit.stars(b, Vector2(18, 91), CueParts.stars_of(id), 5.0)
	var at := Vector2(b.size.x - 20.0, 22.0)
	if id == CueParts.chosen():        # a tick
		b.draw_polyline(PackedVector2Array([at + Vector2(-8, 0), at + Vector2(-2.5, 6), at + Vector2(8, -6)]), UiKit.GOLD, 3.5, true)
	elif not own and Wallet.price("cue", id) == 0:       # a padlock
		b.draw_arc(at + Vector2(0, -3), 4.5, PI, TAU, 12, UiKit.DIM, 2.2, true)
		b.draw_style_box(UiKit.box(UiKit.DIM, 2), Rect2(at + Vector2(-7, -3), Vector2(14, 11)))
	if not own and Wallet.price("cue", id) > 0:
		PurseView.price(b, b.size.x - 20.0, 97.0, Wallet.price("cue", id), 17)
	for i in CueLog.bands(id) if own else 0:             # gold bands
		b.draw_rect(Rect2(b.size.x - 27.0 - i * 9.0, 83, 5, 16), UiKit.GOLD)


# ---- the one being looked at ----------------------------------------------------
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
	_cam.fov = LENS
	_view.add_child(_cam)
	_cue = CueStick.new()              # along z, its middle under the middle of the lamp
	_cue.apart = true
	_cue.position.z = -LOOK["pair"].x
	_view.add_child(_cue)
	_cue.set_cloth(Color("2a3b46"))
	var picture := TextureRect.new()
	picture.texture = _view.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fade := ShaderMaterial.new()   # the cue goes on beyond the picture
	fade.shader = Shader.new()
	fade.shader.code = "shader_type canvas_item;\nvoid fragment() {\n\tvec2 e = smoothstep(vec2(0.0), vec2(0.07), min(UV, 1.0 - UV));\n\tCOLOR = texture(TEXTURE, UV) * e.x * e.y;\n}\n"
	fade.shader.code = fade.shader.code.replace("canvas_item;", "canvas_item;\nrender_mode blend_premul_alpha;")
	picture.material = fade
	_stage.add_child(picture)


## The pixels of the screen, not the units of the layout.
func _resize() -> void:
	var fine := (_stage.get_global_transform_with_canvas().get_scale() * get_viewport().get_final_transform().get_scale()).x
	_view.size = Vector2i((_stage.size * fine).clamp(Vector2(16, 16), Vector2(4096, 4096)))


func _show(part: String) -> void:
	_part = part
	_to = LOOK[part]
	_to.y *= _lie().y


## How steeply the two halves lie across the picture to be as large as they can [rad], and how
## much the camera then sees from side to side [m].
func _lie() -> Vector2:
	var room := (_stage.size * 0.9).max(Vector2.ONE)
	var best := Vector2(0, INF)
	for i in 31:
		var a := i * 0.03
		var need := maxf((PAIR.x * cos(a) + PAIR.y * sin(a)) / room.x, (PAIR.x * sin(a) + PAIR.y * cos(a)) / room.y)
		if need * _stage.size.x < best.y:
			best = Vector2(a, need * _stage.size.x)
	return best


func _process(dt: float) -> void:
	_turn += _spin * dt
	_at = _at.lerp(_to, 1.0 - exp(-7.0 * dt))
	_cue.lay_apart(Vector3(-sin(PITCH), cos(PITCH), 0.0) * GAP, _turn)          # the shaft above
	var high := _at.y * _stage.size.y / maxf(_stage.size.x, 1.0)          # what the camera sees from top to bottom [m]
	var far := high / (2.0 * tan(deg_to_rad(LENS) * 0.5))
	var mid := Vector3(0, 0, _at.x + _cue.position.z)
	var from := Vector3(cos(PITCH), sin(PITCH), 0.0).rotated(Vector3.UP, -_at.z)          # the butt on the left
	_cam.look_at_from_position(mid + from * far, mid)
	_cam.rotate_object_local(Vector3.BACK, -_lie().x * (1.0 - 0.55 * _at.z))          # (seen from the end it already looks steeper)


func _closer(by: float) -> void:
	_to.y = clampf(_to.y / by, 0.12, 1.3)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:       # their lifting may never be told
		_fingers.clear()


func _handle(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		if ev.pressed:
			if _fingers.is_empty():
				_pinched = false
			_fingers[ev.index] = ev.position
			_pinched = _pinched or _fingers.size() > 1
		else:
			_fingers.erase(ev.index)
	elif ev is InputEventScreenDrag and _fingers.has(ev.index):
		var was := _fingers.values()
		_fingers[ev.index] = ev.position
		if _fingers.size() == 2:
			_spin = 0.0
			var now := _fingers.values()
			_closer(maxf(now[0].distance_to(now[1]), 20.0) / maxf(was[0].distance_to(was[1]), 20.0))
	elif ev is InputEventMouseMotion and _pinched:       # (the first finger is a mouse too)
		return
	elif ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_spin = 0.0
		_turn += ev.relative.y * 0.012
		_to.x = clampf(_to.x + ev.relative.x * _at.y / maxf(_stage.size.x, 1.0), CueStick.JOINT, CueStick.LONG["play"])
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_closer(1.15 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 0.87)
