# Copyright (c) 2026 Bida Sim fork authors.
#
# versus.gd — the beginning of a match online: both names, and the cue each has brought, for the other
# to see. It is in nobody's way: fingers go through it, and it is gone after a few seconds or
# with the first stroke.
class_name Versus
extends Control

const STAY := 4.5              # [s]
const PARTS := ["fore", "wrap", "sleeve"]
const SHARE := [0.46, 0.36, 0.18]     # of the cue's length, as on the cards of the shop
const HIGH := 176.0
const GAP := 14.0

var _sides: Array              # [name, cue, racks won with it], mine first; ranked: and their points, -1 for no tier yet
var _art := []
var _in := 0.0                 # how far the two have come in from their sides
var _going := false


func _init(sides: Array) -> void:
	_sides = sides
	for s in sides:
		_art.append(PARTS.map(func(p): return load("res://assets/cues/side/%s_%s.webp" % [p, s[1]])))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	var t := create_tween()
	t.tween_method(_come, 0.0, 1.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_interval(STAY)
	t.tween_callback(leave)


func _come(u: float) -> void:
	_in = u
	modulate.a = u
	queue_redraw()


func leave() -> void:
	if not _going:
		_going = true
		var t := create_tween()
		t.tween_property(self, "modulate:a", 0.0, 0.3)
		t.tween_callback(queue_free)


func _draw() -> void:
	var w := minf((size.x - 80.0 - 2.0 * UiKit.safe_inset().x - GAP) * 0.5, 520.0)
	var top := size.y * 0.5 - HIGH * 0.5
	for s in 2:
		var out := -1.0 if s == 0 else 1.0
		var x := size.x * 0.5 + (-w - GAP * 0.5 if s == 0 else GAP * 0.5) + out * 60.0 * (1.0 - _in)
		_side(Rect2(x, top, w, HIGH), s)


func _side(r: Rect2, s: int) -> void:
	var id: String = _sides[s][1]
	var fine := CueParts.stars_of(id) >= UiKit.FINE
	draw_style_box(UiKit.plate(), r)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 4)), UiKit.GOLD if fine else UiKit.LINE)
	var x := r.position.x + 22.0
	var w := r.size.x - 44.0
	draw_string(UiKit.TITLE, Vector2(x, r.position.y + 42), _sides[s][0], HORIZONTAL_ALIGNMENT_LEFT, w if _sides[s].size() < 4 else w - 190.0, 32, UiKit.IVORY)
	if _sides[s].size() > 3:
		var p: int = _sides[s][3]
		var said := Rank.name_of(p) if p >= 0 else Lang.t("Chưa có hạng")
		var tail := r.end.x - 22.0
		if p >= 0:
			draw_texture_rect(Rank.badge(Rank.tier(p)), Rect2(tail - 52.0, r.position.y + 5.0, 52, 52), false)
			tail -= 60.0
		draw_string(UiKit.HEAD, Vector2(tail - 160.0, r.position.y + 40), said, HORIZONTAL_ALIGNMENT_RIGHT, 160.0, 22, Rank.color(p) if p >= 0 else UiKit.DIM)
	var at := x
	for i in 3:
		draw_texture_rect(_art[s][i], Rect2(at, r.position.y + 58, SHARE[i] * w, w * 0.098), false)
		at += SHARE[i] * w
	var low := r.position.y + 58 + w * 0.098 + 29.0
	draw_string(UiKit.HEAD, Vector2(x, low), CueParts.name_of(id), HORIZONTAL_ALIGNMENT_LEFT, w * 0.5, 24, UiKit.GOLD if fine else UiKit.IVORY)
	UiKit.stars(self, Vector2(r.end.x - 22.0 - 9.5 * 7.0 * 2.5, low - 8.0), CueParts.stars_of(id), 7.0)
	if _sides[s][2] > 0:
		draw_string(UiKit.BODY, Vector2(x, low + 24), Lang.t("Thắng %d ván bằng cây này") % _sides[s][2], HORIZONTAL_ALIGNMENT_LEFT, w, 16, UiKit.DIM)
