# Copyright (c) 2026 Bida Sim fork authors.
#
# scoreboard.gd — top of the screen during a match: names, racks won, whose turn
# it is, the balls still up (the one to hit first ringed) and fouls in a row.
class_name Scoreboard
extends Control

const W := 640.0
const H := 54.0
const PLATE := Vector2(56, 44)     # a score
const SMALL := 0.82               # × on a phone

var flow: MatchFlow
var _on := UiKit.NineBall.new()    # whose turn it is
var _off := UiKit.box(UiKit.RAISED)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -W * 0.5
	offset_right = W * 0.5
	offset_top = 12
	offset_bottom = 12 + H + 40
	if UiKit.phone():                # the far end of the table is right under it
		offset_top = 6
		offset_bottom = 6 + H + 40
		pivot_offset = Vector2(W * 0.5, 0)
		scale = Vector2.ONE * SMALL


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


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _draw() -> void:
	if flow == null:
		return
	draw_style_box(UiKit.plate(), Rect2(0, 0, W, H))
	var mid := W * 0.5
	if flow.solo:
		_draw_solo(mid)
	else:
		_draw_seats(mid)
	_draw_balls(mid)


func _draw_solo(mid: float) -> void:
	var cells := [[Lang.t("Ván"), flow.rack], [Lang.t("Lượt"), flow.visits], [Lang.t("Lỗi"), flow.fouls]]
	for i in 3:
		var c := Vector2(mid + (i - 1) * 200.0, H * 0.5)
		_centred(UiKit.HEAD, c - Vector2(30, 0), cells[i][0], 24, UiKit.DIM)
		_centred(UiKit.TITLE, c + Vector2(26, 0), str(cells[i][1]), 32, UiKit.IVORY)
	for k in flow.fouls_of(0):   # in a row: the third loses the rack
		draw_circle(Vector2(mid + 268.0, H * 0.5 - 8 + k * 16.0), 5.0, UiKit.RED, true, -1, true)


func _draw_seats(mid: float) -> void:
	var far := (Lang.t("tới %d") if flow.game == "den" else Lang.t("đua %d")) % flow.race
	if flow.clock >= 0:
		_centred(UiKit.BODY, Vector2(mid, 12), far, 13, UiKit.DIM)
		_centred(UiKit.TITLE, Vector2(mid, H * 0.5 + 7), str(flow.clock), 28, UiKit.RED if flow.clock <= 10 else UiKit.IVORY)
	else:
		_centred(UiKit.BODY, Vector2(mid, H * 0.5), far, 16, UiKit.DIM)
	for s in 2:
		var turn := flow.shooter() == s
		var out := -1.0 if s == 0 else 1.0
		var c := Vector2(mid + out * 62.0, H * 0.5)
		var back: StyleBox = _on if turn else _off
		draw_style_box(back, Rect2(c - PLATE * 0.5, PLATE))
		_centred(UiKit.TITLE, c, str(flow.score[s]), 32, UiKit.INK if turn else UiKit.IVORY)
		var w := mid - 124.0
		var x := 20.0 if s == 0 else mid + 104.0
		var cue: String = flow.cues[s]
		draw_string(UiKit.HEAD, Vector2(x, 36 if cue == "" else 27), flow.names[s], HORIZONTAL_ALIGNMENT_LEFT if s == 0 else HORIZONTAL_ALIGNMENT_RIGHT,
			w, 26 if cue == "" else 24, UiKit.IVORY if turn else UiKit.DIM)
		if cue != "":
			_draw_cue(x, w, cue, s == 1)
		for k in flow.fouls_of(s):   # fouls in a row: the third loses the rack
			draw_circle(Vector2(mid + out * 104.0, H * 0.5 - 8 + k * 16.0), 5.0, UiKit.RED, true, -1, true)
		if flow.clock >= 0 and not flow.extras.is_empty():   # more time, still to be had in this rack
			var left: int = flow.extras[s]
			var at := Vector2(0.0 if s == 0 else W - 112.0, H + 7)
			draw_style_box(_off, Rect2(at, Vector2(112, 26)))
			draw_string(UiKit.BODY, at + Vector2(0, 18), Lang.t("Thêm giờ: %d") % left, HORIZONTAL_ALIGNMENT_CENTER, 112, 15, UiKit.GOLD if left > 0 else UiKit.DIM)


## What they play with, under the name: a star, how many, and the cue.
func _draw_cue(x: float, w: float, id: String, right: bool) -> void:
	var text := "%d  %s" % [CueParts.stars_of(id), CueParts.name_of(id)]
	var color := UiKit.GOLD if CueParts.stars_of(id) >= UiKit.FINE else UiKit.DIM
	if right:
		x += w - 18.0 - UiKit.HEAD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	UiKit.star(self, Vector2(x + 7.0, 40), 7.0, color)
	draw_string(UiKit.HEAD, Vector2(x + 18.0, 46), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, color)


func _draw_balls(mid: float) -> void:
	var ids: Array = flow.on_table().map(func(b): return int(b))
	ids.sort()
	var on := flow.on_ball()
	var gap := 30.0 if ids.size() < 12 else 26.0
	var at := {}      # ball: where
	if flow.group_of(0) == "":
		for i in ids.size():
			at[ids[i]] = mid + (i - (ids.size() - 1) * 0.5) * gap
	else:             # 8-ball: each side's own balls under its name, the 8 between them
		for s in 2:
			var own := ids.filter(func(b): return b != 8 and (b < 8) == (flow.group_of(s) == "solids"))
			for i in own.size():
				at[own[i]] = mid + (i - own.size() - 0.4 if s == 0 else i + 1.4) * 26.0
		if 8 in ids:
			at[8] = mid
	for i in ids.size():
		var c := Vector2(at[ids[i]], H + 20)
		if ids[i] == on:
			draw_circle(c, 16.5, UiKit.IVORY, true, -1, true)
			draw_circle(c, 14.5, UiKit.PANEL, true, -1, true)
		draw_ball(self, UiKit.TITLE, c, 12.5, ids[i])
		if flow.game == "den" and Den369.worth(ids[i], flow.nine) > 0:   # these pay
			draw_arc(c, 13.5, 0, TAU, 32, UiKit.GOLD, 2.5, true)


func _centred(f: Font, c: Vector2, text: String, fs: int, color: Color) -> void:
	draw_string(f, c + Vector2(-40, (f.get_ascent(fs) - f.get_descent(fs)) * 0.5), text, HORIZONTAL_ALIGNMENT_CENTER, 80, fs, color)
