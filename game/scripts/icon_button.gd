# Copyright (c) 2026 Bida Sim fork authors.
#
# icon_button.gd — a touch tool: a drawn icon over one or two words. The words stay:
# an icon alone has to be guessed. Icons are drawn here, in a 44 × 44 box.
class_name IconButton
extends Button

const BOX := Vector2(88, 82)

var icon_id := "":
	set(v):
		if v != icon_id:
			icon_id = v
			queue_redraw()
var caption := "":
	set(v):
		if v != caption:
			caption = v
			queue_redraw()
var value := Vector2.ZERO:      # "face": where the tip is (R) · "elev": x = degrees
	set(v):
		if v != value:
			value = v
			queue_redraw()


func _init(p_icon: String, p_caption: String, cb: Callable) -> void:
	icon_id = p_icon
	caption = p_caption
	custom_minimum_size = BOX
	focus_mode = Control.FOCUS_NONE
	theme_type_variation = "Tool"
	pressed.connect(cb)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _draw() -> void:
	var ink := UiKit.INK if button_pressed and toggle_mode else UiKit.IVORY
	if disabled:
		ink = Color(UiKit.DIM, 0.4)
	var small := size.x < 80.0        # in a cell on a phone
	var px := 16 if small else 18
	while px > 12 and UiKit.HEAD.get_string_size(Lang.t(caption), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > size.x - 6.0:
		px -= 1
	draw_string(UiKit.HEAD, Vector2(0, size.y - 10), Lang.t(caption), HORIZONTAL_ALIGNMENT_CENTER, size.x, px, ink)
	var c := Vector2.ZERO
	draw_set_transform(Vector2(size.x * 0.5, 26 if small else 31), 0.0, Vector2.ONE * (0.84 if small else 1.0))
	match icon_id:
		"menu":
			for y in [-11, 0, 11]:
				_line(c + Vector2(-16, y), c + Vector2(16, y), ink, 4.0)
		"table":
			draw_style_box(_frame(ink), Rect2(c - Vector2(22, 14), Vector2(44, 28)))
			for x in [-18, 0, 18]:
				for y in [-10, 10]:
					draw_circle(c + Vector2(x, y), 3.2, ink, true, -1, true)
		"cue":       # back behind the cue ball
			draw_circle(c + Vector2(0, -9), 9.0, ink, true, -1, true)
			_line(c + Vector2(0, 4), c + Vector2(0, 19), ink, 5.0)
		"replay":
			_turn(c, ink, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-4, -7), c + Vector2(8, 0), c + Vector2(-4, 7)]), ink)
		"skip":      # on to the end
			for x in [-17.0, -3.0]:
				draw_colored_polygon(PackedVector2Array([c + Vector2(x, -13), c + Vector2(x + 14, 0), c + Vector2(x, 13)]), ink)
			_line(c + Vector2(16, -13), c + Vector2(16, 13), ink, 4.0)
		"undo":
			_turn(c, ink, false)
		"place":
			draw_circle(c, 8.0, ink, true, -1, true)
			for k in 4:
				var d := Vector2.RIGHT.rotated(k * PI * 0.5)
				_head(c + d * 21.0, d, ink)
		"push":
			draw_circle(c + Vector2(-10, 0), 9.0, ink, true, -1, true)
			_line(c + Vector2(4, 0), c + Vector2(15, 0), ink, 4.0)
			_head(c + Vector2(22, 0), Vector2.RIGHT, ink)
		"call":      # a pocket with an arrow into it
			draw_arc(c + Vector2(0, 8), 13.0, 0.0, TAU, 40, ink, 4.0, true)
			_line(c + Vector2(0, -20), c + Vector2(0, -2), ink, 4.0)
			_head(c + Vector2(0, 8), Vector2.DOWN, ink)
		"spot":      # a ball with the dead spot on it
			draw_arc(c, 17.0, 0.0, TAU, 40, ink, 3.0, true)
			draw_circle(c + Vector2(7, 3), 4.0, Color("d8261c"), true, -1, true)
		"laser":     # a ball cut by a line
			draw_arc(c, 17.0, 0.0, TAU, 40, ink, 3.0, true)
			_line(c + Vector2(0, -22), c + Vector2(0, 22), Color("d8261c"), 3.0)
		"stick":
			var a := c + Vector2(-20, 15)
			var b := c + Vector2(20, -15)
			var n := (b - a).normalized().orthogonal()
			draw_colored_polygon(PackedVector2Array([a + n * 4.5, b + n * 1.6, b - n * 1.6, a - n * 4.5]), ink)
			_line(b, b + (b - a).normalized() * 4.0, UiKit.CHALK if not disabled else ink, 4.0)
		"elev":
			var o := c + Vector2(-17, 15)
			draw_arc(o, 34.0, -PI * 0.5, 0.0, 24, Color(ink, 0.45), 2.0, true)
			_line(o, o + Vector2(36, 0), Color(ink, 0.45), 2.0)
			_line(o, o + Vector2.from_angle(-deg_to_rad(value.x)) * 34.0, UiKit.GOLD if not disabled else ink, 4.0)
		"face":
			draw_circle(c, 21.0, ink, true, -1, true)
			draw_circle(c + Vector2(value.x, -value.y) / SpinWidget.MISCUE_R * 16.5, 4.5, Color("1f62a8"), true, -1, true)


func _line(a: Vector2, b: Vector2, color: Color, w: float) -> void:
	draw_line(a, b, color, w, true)


func _head(tip: Vector2, d: Vector2, color: Color) -> void:
	var n := d.orthogonal()
	draw_colored_polygon(PackedVector2Array([tip, tip - d * 8.0 + n * 6.0, tip - d * 8.0 - n * 6.0]), color)


## An open circle ending in an arrow head, going back.
func _turn(c: Vector2, color: Color, full: bool) -> void:
	var from := -PI * 0.75
	var to := from + PI * (1.65 if full else 1.35)
	draw_arc(c, 17.0, from, to, 32, color, 4.0, true)
	var at := c + Vector2.from_angle(from) * 17.0
	_head(at + Vector2(-5, 5), Vector2(-1, 1).normalized(), color)


func _frame(color: Color) -> StyleBoxFlat:
	var b := UiKit.box(Color.TRANSPARENT, 5, color, 0)
	b.set_border_width_all(3)
	return b
