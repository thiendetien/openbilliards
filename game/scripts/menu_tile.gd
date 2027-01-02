# Copyright (c) 2026 Bida Sim fork authors.
#
# menu_tile.gd — a tile of the menu: one thing to do, with a picture of it, so that nobody
# has to read to find their way: a photograph without a border, large words at its foot.
class_name MenuTile
extends Button

var title := ""
var about := ""
var fact := ""                    # a number worth knowing, large
var picture: Texture2D
var focus := Vector2(0.5, 0.5)    # what must stay in sight when the picture is cropped
var big := 30
var small := 18
var calm := false                 # the picture hardly moves: what it shows would come under the words
var note := ""                    # the same as fact, beside the title
var trophy: Texture2D             # instead of a picture: stands at the foot of the tile, the words over it
var badge: Texture2D              # on top of the picture, at its right
var won := false                  # else it is only a black shape
var locked := false               # it takes a pack (packs.gd)
var chosen := false:              # one of a few: this one
	set(v):
		chosen = v
		queue_redraw()
var _zoom := 1.0
var _near := 1.0                  # the picture drifts a little, nearer and farther and to the sides
var _way := Vector2.ZERO
var _t := 0.0
var arrives := false              # comes in by itself
var _in := 1.0                    # how far it has come in
var _say := 1.0                   # and its words, a little later
var _tween: Tween
var _frame := Transform2D.IDENTITY   # what all of it is drawn in


func _init(p_title: String, p_about: String, p_picture: String, act: Callable) -> void:
	title = Lang.t(p_title)
	about = Lang.t(p_about)
	if p_picture != "":
		picture = load(p_picture)
	focus_mode = Control.FOCUS_NONE
	set_process(false)                # (only those that arrive())
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(st, StyleBoxEmpty.new())
	if act.is_valid():
		pressed.connect(act)
	for s: Signal in [button_down, button_up]:
		s.connect(queue_redraw)
	button_down.connect(_go_to.bind(1.06))
	button_up.connect(func(): _go_to(1.06 if is_hovered() and not UiKit.touch else 1.0))
	mouse_entered.connect(func(): if not UiKit.touch: _go_to(1.06))
	mouse_exited.connect(_go_to.bind(1.0))
	Slant.Shine.on(self, 0.0)


## Slides in when the page opens, `wait` seconds after it.
func arrive(wait: float) -> MenuTile:
	arrives = true
	set_process(picture != null and not Motion.still())
	if not Motion.fresh:
		return self
	_in = 0.0
	_say = 0.0
	modulate.a = 0.0
	ready.connect(func():
		var t := create_tween().set_parallel()
		t.tween_method(func(u: float):
			_in = u
			queue_redraw(), 0.0, 1.0, 0.38).set_delay(wait).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.tween_property(self, "_say", 1.0, 0.45).set_delay(wait + 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.tween_property(self, "modulate:a", 1.0, 0.25).set_delay(wait))
	return self


func _process(delta: float) -> void:
	_t += delta
	var t := _t + get_index() * 7.0
	if calm:
		_near = 1.012 + 0.012 * sin(t * 0.19)
	else:
		_near = 1.045 + 0.035 * sin(t * 0.19)
		_way = Vector2(sin(t * 0.15), sin(t * 0.11 + 1.0)) * 0.10
	queue_redraw()


func _go_to(zoom: float) -> void:
	if disabled or picture == null or Motion.still():
		queue_redraw()
		return
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(func(z: float):
		_zoom = z
		queue_redraw(), _zoom, zoom, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	var down := get_draw_mode() in [DRAW_PRESSED, DRAW_HOVER_PRESSED]
	var lit := not disabled and (down or (is_hovered() and not UiKit.touch))
	_frame = Transform2D(0.0, Vector2(46.0 * (1.0 - _in), 0))
	draw_set_transform_matrix(_frame)
	var ci := get_canvas_item()
	var r := Rect2(Vector2.ZERO, size)
	Slant.shadow(ci, r)
	if trophy:
		Slant.band(ci, r, 0.0, size.y, Slant.GLASS, Slant.GLASS_LOW)
		_stand(ci, r)
		_words_over()
	else:
		cover(self, picture, Slant.shape(r), focus + _way, Color.WHITE, _zoom * _near)
		if is_processing():
			Motion.wave(self, _t)
		if badge:
			var d := minf(size.y * 0.74, size.x * 0.33)
			draw_texture_rect(badge, Rect2(size.x - d * 1.08, (size.y - d) * 0.36, d, d), false)
		_words_under(ci, r)
	draw_set_transform_matrix(_frame)      # (the words have moved on their own)
	if locked:
		var at := Vector2(size.x - 24.0, size.y - 25.0 if trophy else 24.0)      # (over a trophy the name is at the top)
		draw_circle(at, 16.0, Color(0, 0, 0, 0.62), true, -1, true)
		UiKit.padlock(self, at - Vector2(0, 1), UiKit.GOLD)
	if lit:
		Slant.band(ci, r, 0.0, size.y, Color(1, 1, 1, 0.07), Color(1, 1, 1, 0.03))
	if chosen or lit:
		Slant.frame(ci, r, UiKit.IVORY)


## At the foot of the picture: the title, what it is, and a number on the right. Where there is
## no room for both, the number is worth more. A short gold line under them runs across the
## whole tile when one comes to it.
func _words_under(ci: RID, r: Rect2) -> void:
	var pad := 20.0 if big >= 30 else 14.0
	var room := size.x - pad * 2.0
	var px := 22 if big >= 50 else small
	var wide := UiKit.SAY.get_string_size(fact, HORIZONTAL_ALIGNMENT_LEFT, -1, px + 3).x if fact != "" else 0.0
	var says := about
	while fact != "" and px > 15 and UiKit.SAY.get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room - wide - 16.0:
		px -= 1                            # (rather a little smaller than not at all)
		wide = UiKit.SAY.get_string_size(fact, HORIZONTAL_ALIGNMENT_LEFT, -1, px + 3).x
	if fact != "" and UiKit.SAY.get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room - wide - 16.0:
		says = ""
	var high := 0.0
	if says != "":
		high = UiKit.SAY.get_multiline_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, room - (wide + 16.0 if fact != "" else 0.0), px).y
	elif fact != "":
		high = px * 1.2
	Slant.foot(ci, r, high + big * 1.25 + pad)
	var warm := clampf((_zoom - 1.0) / 0.06, 0.0, 1.0)
	draw_rect(Rect2(0, size.y - 4.0, lerpf(big * 1.5 * _say, size.x, warm), 4.0), UiKit.GOLD)
	draw_set_transform_matrix(_frame * Transform2D(0.0, Vector2(8.0 * warm - 34.0 * (1.0 - _say), 0)))
	var y := size.y - pad * 0.7 - high
	if says != "":
		draw_multiline_string(UiKit.SAY, Vector2(pad, y + px), says, HORIZONTAL_ALIGNMENT_LEFT, room - (wide + 16.0 if fact != "" else 0.0), px, -1, Color(UiKit.IVORY, 0.80))
	if fact != "":
		_say_it(UiKit.SAY, Vector2(pad if says == "" else size.x - pad - wide, size.y - pad * 0.7 - px * 0.2), fact, HORIZONTAL_ALIGNMENT_LEFT, -1, px + 3, UiKit.GOLD)
	y -= big * 0.16 if high > 0.0 else big * 0.22
	var left := room
	if note != "":
		left -= UiKit.LOUD.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x + 10.0
		_say_it(UiKit.LOUD, Vector2(pad, y), note, HORIZONTAL_ALIGNMENT_RIGHT, room, big, UiKit.GOLD)
	_say_it(UiKit.LOUD, Vector2(pad, y), title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, _fits(left), UiKit.IVORY)


## Words on a photograph: a soft dark edge under them.
func _say_it(font: Font, at: Vector2, text: String, side: HorizontalAlignment, wide: float, px: int, color: Color) -> void:
	draw_string_outline(font, at + Vector2(0, 2), text, side, wide, px, 8, Color(Slant.SHADE, 0.16))
	draw_string(font, at + Vector2(0, maxf(px * 0.05, 1.5)), text, side, wide, px, Color(Slant.SHADE, 0.55))
	draw_string(font, at, text, side, wide, px, color)


## The size of the title, smaller if it is too long for its tile.
func _fits(room: float) -> int:
	var px := big
	while px > 16 and UiKit.LOUD.get_string_size(title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
		px -= 1
	return px


## At the top, over a trophy.
func _words_over() -> void:
	var pad := 18.0
	var px := _fits(size.x - pad * 2.0)
	var y := pad + big * 0.85
	draw_string(UiKit.LOUD, Vector2(pad, y), title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiKit.DIM if disabled else UiKit.IVORY)
	draw_multiline_string(UiKit.BODY, Vector2(pad, y + small + 9), about, HORIZONTAL_ALIGNMENT_LEFT, size.x - pad * 2.0, small, -1, Color(UiKit.DIM if disabled else UiKit.IVORY, 0.86))
	draw_string(UiKit.SAY, Vector2(pad, size.y - 16), fact, HORIZONTAL_ALIGNMENT_LEFT, -1, mini(27, int(27.0 * (size.x - pad * 2.0) / maxf(UiKit.SAY.get_string_size(fact, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x, 1.0))), UiKit.DIM if disabled else UiKit.GOLD)


func _stand(ci: RID, r: Rect2) -> void:
	var top := size.y * 0.32
	var foot := size.y - 58.0
	var glow := Color("8d8a84") if won else Color("6d7074")
	Slant.band(ci, r, top - 30.0, foot - 20.0, Color(glow, 0.0), Color(glow, 0.55))
	Slant.band(ci, r, foot - 20.0, size.y, Color(glow, 0.55), Color(glow, 0.05))
	var t := trophy.get_size()
	var k := minf((foot - top) / t.y, (size.x - 24.0) / (t.x * 0.76))
	var mid := size.x * 0.5
	draw_set_transform_matrix(_frame * Transform2D(0.0, Vector2(mid, foot + 6.0)).scaled_local(Vector2(t.x * k * 0.27, 9.0)))
	draw_circle(Vector2.ZERO, 1.0, Color(0, 0, 0, 0.45), true, -1, true)
	draw_set_transform_matrix(_frame)
	draw_texture_rect(trophy, Rect2(mid - t.x * k * 0.5, foot + 12.0 - t.y * k, t.x * k, t.y * k), false, Color.WHITE if won else Color.BLACK)


## A picture filling a shape, cropped, never stretched. `zoom`: closer than it needs to be.
static func cover(on: CanvasItem, tex: Texture2D, shape: PackedVector2Array, at: Vector2, color := Color.WHITE, zoom := 1.0) -> void:
	var r := Rect2(shape[0], Vector2.ZERO)
	for p in shape:
		r = r.expand(p)
	if not r.has_area():
		return
	var t := tex.get_size()
	var k := maxf(r.size.x / t.x, r.size.y / t.y) * zoom
	var seen := r.size / k / t                    # of the picture, 0..1
	var from := (at - seen * 0.5).clamp(Vector2.ZERO, Vector2.ONE - seen)
	var uv := PackedVector2Array()
	for p in shape:
		uv.append(from + (p - r.position) / r.size * seen)
	on.draw_colored_polygon(shape, color, uv, tex)
