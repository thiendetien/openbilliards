# Copyright (c) 2026 Bida Sim fork authors.
#
# menu_tile.gd — a tile of the menu: one thing to do, with a picture of it, so that nobody
# has to read to find their way. It leans, and its edges are lit (slant.gd).
class_name MenuTile
extends Button

var title := ""
var about := ""
var fact := ""                    # a number worth knowing, large
var picture: Texture2D
var focus := Vector2(0.5, 0.5)    # what must stay in sight when the picture is cropped
var big := 30
var small := 18
var narrow := 0.0                 # the words keep to this width, clear of what the picture shows; 0: all of it
var note := ""                    # the same as fact, beside the title
var below := 0.0                  # the picture under the words, this much of the height; 0: all over
var tint := Color.WHITE
var trophy: Texture2D             # stands at the bottom of the tile, on a light
var won := false                  # else it is only a black shape
var chosen := false:              # one of a few: this one
	set(v):
		chosen = v
		queue_redraw()
var _zoom := 1.0
var _near := 1.0                  # the picture drifts a little, nearer and farther and to the sides
var _way := Vector2.ZERO
var _t := 0.0
var _in := 1.0                    # how far it has come in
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
	mouse_entered.connect(_go_to.bind(1.06))
	mouse_exited.connect(_go_to.bind(1.0))
	Slant.Shine.on(self)


## Slides in when the page opens, `wait` seconds after it.
func arrive(wait: float) -> MenuTile:
	_in = 0.0
	modulate.a = 0.0
	set_process(picture != null and DisplayServer.accessibility_should_reduce_animation() != 1)
	ready.connect(func():
		var t := create_tween().set_parallel()
		t.tween_method(func(u: float):
			_in = u
			queue_redraw(), 0.0, 1.0, 0.38).set_delay(wait).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.tween_property(self, "modulate:a", 1.0, 0.25).set_delay(wait))
	return self


func _process(delta: float) -> void:
	_t += delta
	var t := _t + get_index() * 7.0
	if narrow > 0.0:               # (the words stand beside what it shows: no wandering into them)
		_near = 1.012 + 0.012 * sin(t * 0.19)
	else:
		_near = 1.045 + 0.035 * sin(t * 0.19)
		_way = Vector2(sin(t * 0.15), sin(t * 0.11 + 1.0)) * 0.10
	queue_redraw()


func _go_to(zoom: float) -> void:
	if UiKit.touch or disabled or picture == null:
		queue_redraw()
		return
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(func(z: float):
		_zoom = z
		queue_redraw(), _zoom, zoom, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## The corners it does not fill belong to its neighbours.
func _has_point(p: Vector2) -> bool:
	var x := p.x - _over(p.y)
	return p.y >= 0.0 and p.y < size.y and x >= 0.0 and x < size.x


## Where its left edge is at a height.
func _over(y: float) -> float:
	return (size.y * 0.5 - y) * Slant.LEAN


func _draw() -> void:
	var down := get_draw_mode() in [DRAW_PRESSED, DRAW_HOVER_PRESSED]
	var lit := not disabled and (down or (is_hovered() and not UiKit.touch))
	var scale_ := 0.985 if down else 1.0
	_frame = Transform2D(0.0, Vector2(scale_, scale_), 0.0, size * 0.5 * (1.0 - scale_) + Vector2(46.0 * (1.0 - _in), 0))
	draw_set_transform_matrix(_frame)
	var ci := get_canvas_item()
	var r := Rect2(Vector2.ZERO, size)
	var pad := 20.0
	var deep := Color(0.02, 0.05, 0.07, 0.93)
	var none := Color(deep, 0.0)
	Slant.band(ci, Rect2(Vector2(-(size.y + 12.0) * Slant.LEAN * 0.5, size.y), Vector2(size.x, 12)), 0.0, 12.0, Color(0, 0, 0, 0.45), Color(0, 0, 0, 0.0))
	if picture and below <= 0.0:
		Slant.band(ci, r, 0.0, size.y, Color("1d3a4b"), Color("0d1e29"))
	else:
		Slant.band(ci, r, 0.0, size.y, Slant.GLASS, Slant.GLASS_LOW)
	if picture:
		var top := size.y * (1.0 - below) if below > 0.0 else 0.0
		cover(self, picture, PackedVector2Array([Vector2(_over(top), top), Vector2(size.x + _over(top), top), Vector2(size.x + _over(size.y), size.y), Vector2(_over(size.y), size.y)]), focus + _way, tint, _zoom * _near)
		if below > 0.0:
			Slant.band(ci, r, top - 0.5, top + size.y * 0.16, Color("152b39"), Color("152b3900"))
		else:
			var words := pad + big + (0.0 if about == "" else 34.0 + 22.0 * about.count("\n"))
			var end := minf(words + maxf(size.y * 0.34, 40.0), size.y)
			Slant.band(ci, r, 0.0, words, deep, Color(deep, 0.74))
			Slant.band(ci, r, words, end, Color(deep, 0.74), none)
		if fact != "":
			Slant.band(ci, r, size.y - 84.0, size.y - 34.0, none, Color(deep, 0.72))
			Slant.band(ci, r, size.y - 34.0, size.y, Color(deep, 0.72), Color(deep, 0.80))
	if trophy:
		_stand(ci, r)
	if lit:
		Slant.band(ci, r, 0.0, size.y, Color(Slant.BLUE, 0.16), Color(Slant.BLUE, 0.10))
	if disabled and trophy == null:
		Slant.band(ci, r, 0.0, size.y, Color(UiKit.PANEL, 0.66), Color(UiKit.PANEL, 0.66))
	var room := (narrow if narrow > 0.0 else size.x) - pad * 2.0
	var y := pad + big * 0.80
	draw_string(UiKit.TITLE, Vector2(pad + _over(y), y), title, HORIZONTAL_ALIGNMENT_LEFT, size.x - pad * 2.0, big, UiKit.DIM if disabled else UiKit.IVORY)
	if note != "":
		draw_string(UiKit.TITLE, Vector2(pad + _over(y), y), note, HORIZONTAL_ALIGNMENT_RIGHT, size.x - pad * 2.0, big, UiKit.GOLD)
	if about != "":
		var px := 20 if big >= 40 else small
		draw_multiline_string(UiKit.BODY, Vector2(pad + _over(y + px + 22.0), y + px + 9), about, HORIZONTAL_ALIGNMENT_LEFT, minf(room, 460.0), px, -1, Color(UiKit.DIM if disabled else UiKit.IVORY, 0.86))
	if fact != "":
		draw_string(UiKit.TITLE, Vector2(pad + _over(size.y - 16), size.y - 16), fact, HORIZONTAL_ALIGNMENT_LEFT, size.x - pad * 2.0, 28, UiKit.DIM if disabled else UiKit.GOLD)
	var p := Slant.shape(r)
	for i in [1, 3]:
		draw_line(p[i], p[(i + 1) % 4], Color(Slant.BLUE, 0.7 if chosen else 0.22), 3.0 if chosen else 1.4, true)
	Slant.edges(ci, r, Slant.BRIGHT if chosen else Slant.BLUE, 0.12 if disabled else 1.0 if lit or chosen else 0.62)


func _stand(ci: RID, r: Rect2) -> void:
	var top := size.y * (1.0 - below)
	var foot := size.y - 58.0
	var glow := Color("4b9ec2") if won else Color("3b7f9e")
	Slant.band(ci, r, top - 30.0, foot - 20.0, Color(glow, 0.0), Color(glow, 0.62))
	Slant.band(ci, r, foot - 20.0, size.y, Color(glow, 0.62), Color(glow, 0.10))
	var t := trophy.get_size()
	var k := minf((foot - top) / t.y, (size.x - 24.0) / (t.x * 0.76)) * lerpf(1.0, _zoom, 0.6)
	var mid := size.x * 0.5 + _over(foot - t.y * k * 0.5)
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
