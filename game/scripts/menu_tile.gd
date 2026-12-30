# Copyright (c) 2026 Bida Sim fork authors.
#
# menu_tile.gd — a tile of the menu: one thing to do, with a picture of it, so that nobody
# has to read to find their way. Two kinds: the picture all over it (`photo`), or on paper,
# where it fills the right end behind a slanting cut.
class_name MenuTile
extends Button

const LEAN := 0.5                 # the slant of every cut: across for one down

var title := ""
var about := ""
var fact := ""                    # a number worth knowing, large
var photo := true
var picture: Texture2D
var focus := Vector2(0.5, 0.5)    # what must stay in sight when the picture is cropped
var share := 0.46                 # paper: how much of it the picture takes
var big := 30
var small := 18
var note := ""                    # the same, beside the title
var below := 0.0                  # paper: the picture under the words instead, this much of the height
var tint := Color.WHITE
var chosen := false:              # one of a few: framed
	set(v):
		chosen = v
		queue_redraw()


func _init(p_title: String, p_about: String, p_picture: String, act: Callable) -> void:
	title = p_title
	about = p_about
	if p_picture != "":
		picture = load(p_picture)
	focus_mode = Control.FOCUS_NONE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip_contents = true
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(st, StyleBoxEmpty.new())
	if act.is_valid():
		pressed.connect(act)
	for s: Signal in [mouse_entered, mouse_exited, button_down, button_up]:
		s.connect(queue_redraw)


## On paper instead: ink on ivory, the picture at one end.
func paper(p_share := 0.46) -> MenuTile:
	photo = false
	share = p_share
	return self


func _lit() -> bool:
	return not disabled and (button_pressed or get_draw_mode() in [DRAW_PRESSED, DRAW_HOVER_PRESSED] or (is_hovered() and not UiKit.touch))


func _draw() -> void:
	var lit := _lit()
	var ink := UiKit.IVORY if photo or lit else UiKit.INK
	var soft := Color(UiKit.IVORY, 0.82) if photo or lit else Color(UiKit.INK, 0.72)
	var pad := 18.0
	var room := size.x - pad * 2.0
	if photo:
		draw_rect(Rect2(Vector2.ZERO, size), UiKit.WELL)
		if picture:
			cover(self, picture, PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]), focus, tint * (1.12 if lit else 1.0))
		var deep := Color(0.02, 0.05, 0.07, 0.90)      # dark under the words, then the picture
		var none := Color(deep, 0.0)
		var words := pad + big + (0.0 if about == "" else 34.0 + 22.0 * about.count("\n"))
		var end := minf(words + maxf(size.y * 0.3, 40.0), size.y)
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, words), Vector2(0, words)]), PackedColorArray([deep, deep, Color(deep, 0.72), Color(deep, 0.80)]))
		draw_polygon(PackedVector2Array([Vector2(0, words), Vector2(size.x, words), Vector2(size.x, end), Vector2(0, end)]), PackedColorArray([Color(deep, 0.80), Color(deep, 0.72), none, none]))
		if lit:
			draw_rect(Rect2(Vector2.ZERO, size), Color(UiKit.CHALK, 0.22))
			draw_rect(Rect2(0, 0, 7, size.y), UiKit.CHALK)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color("2b7fa6") if lit else UiKit.IVORY)
		if picture and below > 0.0:
			var top := size.y * (1.0 - below)
			var drop := size.x * 0.22
			cover(self, picture, PackedVector2Array([Vector2(0, top + drop), Vector2(size.x, top), size, Vector2(0, size.y)]), focus, tint)
			draw_line(Vector2(0, top + drop), Vector2(size.x, top), UiKit.CHALK, 4.0, true)
			draw_rect(Rect2(0, size.y - 52, size.x, 52), Color(UiKit.WELL, 0.82))
		elif picture:
			var wide := size.x * share
			var lean := size.y * LEAN
			var x := size.x - wide
			cover(self, picture, PackedVector2Array([Vector2(x + lean, 0), Vector2(size.x, 0), size, Vector2(x, size.y)]), focus, tint)
			draw_line(Vector2(x + lean, 0), Vector2(x, size.y), UiKit.CHALK, 4.0, true)
			room = x + lean * 0.25 - pad - 6.0
	var y := pad + big * 0.86
	draw_string(UiKit.TITLE, Vector2(pad, y), title, HORIZONTAL_ALIGNMENT_LEFT, room, big, ink)
	if about != "":
		var px := 20 if big >= 40 else small
		draw_multiline_string(UiKit.BODY, Vector2(pad, y + px + 9), about, HORIZONTAL_ALIGNMENT_LEFT, minf(room, 460.0), px, -1, soft)
	if note != "":
		draw_string(UiKit.TITLE, Vector2(pad, y), note, HORIZONTAL_ALIGNMENT_RIGHT, size.x - pad * 2.0, big, Color("1f6f94") if not lit else UiKit.GOLD)
	if disabled:
		draw_rect(Rect2(Vector2.ZERO, size), Color(UiKit.PANEL, 0.62))
	if fact != "":
		draw_string(UiKit.TITLE, Vector2(pad, size.y - 15), fact, HORIZONTAL_ALIGNMENT_LEFT, size.x - pad * 2.0 if photo or below > 0.0 else room, 28, UiKit.DIM if disabled else UiKit.GOLD if photo or lit or below > 0.0 else Color("1f6f94"))
	if chosen:
		draw_rect(Rect2(Vector2.ONE * 2.0, size - Vector2.ONE * 4.0), UiKit.CHALK, false, 4.0)


## A picture filling a shape, cropped, never stretched.
static func cover(on: CanvasItem, tex: Texture2D, shape: PackedVector2Array, at: Vector2, color := Color.WHITE) -> void:
	var r := Rect2(shape[0], Vector2.ZERO)
	for p in shape:
		r = r.expand(p)
	if not r.has_area():
		return
	var t := tex.get_size()
	var k := maxf(r.size.x / t.x, r.size.y / t.y)
	var seen := r.size / k / t                    # of the picture, 0..1
	var from := (at - seen * 0.5).clamp(Vector2.ZERO, Vector2.ONE - seen)
	var uv := PackedVector2Array()
	for p in shape:
		uv.append(from + (p - r.position) / r.size * seen)
	on.draw_colored_polygon(shape, color, uv, tex)
