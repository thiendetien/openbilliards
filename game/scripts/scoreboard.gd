# Copyright (c) 2026 Bida Sim fork authors.
#
# scoreboard.gd — top of the screen during a match: names, racks won, whose turn
# it is, the balls still up (the one to hit first ringed) and fouls in a row.
class_name Scoreboard
extends Control

const W := 620.0
const H := 50.0

var flow: MatchFlow


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -W * 0.5
	offset_right = W * 0.5
	offset_top = 12
	offset_bottom = 12 + H + 40


func show_flow(f: MatchFlow) -> void:
	flow = f
	visible = f != null
	queue_redraw()


static func draw_ball(on: CanvasItem, font: Font, c: Vector2, r: float, id: int) -> void:
	var stripe := id > 8
	var color: Color = BallTextures.COLORS.get(id - 8 if stripe else id, BallTextures.IVORY)
	on.draw_circle(c, r, BallTextures.BLACK if stripe else color, true, -1, true)
	if stripe:   # colour band, clipped to the disc
		var pts := PackedVector2Array()
		for i in 25:
			var a := lerpf(-0.6, 0.6, i / 24.0)
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		for i in 25:
			var a := lerpf(-0.6, 0.6, i / 24.0)
			pts.append(c - Vector2(cos(a), sin(a)) * r)
		on.draw_colored_polygon(pts, color)
	on.draw_arc(c, r, 0, TAU, 32, Color(1, 1, 1, 0.25), 1.0, true)
	if id == 0:
		return
	on.draw_circle(c, r * 0.56, BallTextures.IVORY, true, -1, true)
	var fs := int(r * 0.95)
	on.draw_string(font, c + Vector2(-r, fs * 0.36), str(id), HORIZONTAL_ALIGNMENT_CENTER, r * 2, fs, Color.BLACK)


func _draw() -> void:
	if flow == null:
		return
	var f := get_theme_default_font()
	draw_style_box(UiKit.box(Color(0.04, 0.045, 0.055, 0.82), 12), Rect2(0, 0, W, H))
	var mid := W * 0.5
	draw_style_box(UiKit.box(Color(1, 1, 1, 0.09), 8), Rect2(mid - 74, 5, 148, H - 10))
	draw_string(f, Vector2(mid - 70, 35), str(flow.score[0]), HORIZONTAL_ALIGNMENT_CENTER, 48, 28)
	draw_string(f, Vector2(mid + 22, 35), str(flow.score[1]), HORIZONTAL_ALIGNMENT_CENTER, 48, 28)
	draw_string(f, Vector2(mid - 24, 31), "đua %d" % flow.race, HORIZONTAL_ALIGNMENT_CENTER, 48, 13, UiKit.DIM)
	for s in 2:
		var turn := flow.shooter() == s
		var x := 16.0 if s == 0 else mid + 84.0
		var w := mid - 100.0
		var align := HORIZONTAL_ALIGNMENT_LEFT if s == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		draw_string(f, Vector2(x, 32), flow.names[s], align, w, 20, UiKit.GOLD if turn else Color(1, 1, 1, 0.75))
		if turn:
			draw_rect(Rect2(x, H - 5, w, 3), UiKit.GOLD)
		for k in flow.fouls_of(s):   # fouls in a row: the third loses the rack
			var fx := mid - 90.0 - k * 13.0 if s == 0 else mid + 90.0 + k * 13.0
			draw_circle(Vector2(fx, 11), 4.5, Color(0.9, 0.22, 0.18), true, -1, true)
	var ids: Array = flow.on_table().map(func(b): return int(b))
	ids.sort()
	var on := flow.on_ball()
	var x0 := mid - (ids.size() - 1) * 15.0
	for i in ids.size():
		var c := Vector2(x0 + i * 30.0, H + 20)
		if ids[i] == on:
			draw_circle(c, 15.5, UiKit.GOLD, true, -1, true)
		draw_ball(self, f, c, 12.5, ids[i])
