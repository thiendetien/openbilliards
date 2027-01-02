# Copyright (c) 2027 Bida Sim fork authors.
#
# rank.gd — the tiers of ranked play and how they look. The points are the server's (relay/rank.mjs):
# 100 to a step, four steps to a tier, and the top three tiers have none. Nobody has a tier before
# their first matches are played.
class_name Rank
extends RefCounted

const TIERS := [["Sắt", Color("8a8d90")], ["Đồng", Color("c9773a")], ["Bạc", Color("c3c9d1")], ["Vàng", Color("f0b43a")], ["Bạch kim", Color("4fc0c2")],
	["Lục bảo", Color("3fbf74")], ["Kim cương", Color("6fa8ff")], ["Cao thủ", Color("b07be6")], ["Đại cao thủ", Color("ef5a4c")], ["Thách đấu", Color("ffd468")]]
const STEPS := ["I", "II", "III", "IV"]
const TOP := 2800                  # from here on there are no steps ...
const WIDE := 400                  # ... and this is how wide a tier is

static var _art := {}


static func tier(points: int) -> int:
	return clampi(points / WIDE, 0, TIERS.size() - 1)


static func name_of(points: int) -> String:
	var who := Lang.t(TIERS[tier(points)][0])
	return who if points >= TOP else "%s %s" % [who, STEPS[3 - (points % WIDE) / 100]]


static func color(points: int) -> Color:
	return TIERS[tier(points)][1]


## Points since the last step, and how many lie between it and the next; 0: there is none.
static func into(points: int) -> Array:
	if points < TOP:
		return [points % 100, 100]
	return [points - tier(points) * WIDE, WIDE if tier(points) < TIERS.size() - 1 else 0]


static func badge(which: int) -> Texture2D:
	if not _art.has(which):
		_art[which] = load("res://assets/ranks/%d.webp" % which)
	return _art[which]


## {points, placed, placing, games, wins, left, limit, until, ends, season, last}, whatever has come: `last` is the
## season before, {season, points}, or {}.
static func clean(r: Dictionary) -> Dictionary:
	var out := {}
	for key in ["points", "placed", "placing", "games", "wins", "left", "limit"]:
		out[key] = clampi(int(Online._num(r, key)), -1, 1_000_000)
	out["placing"] = maxi(out["placing"], 1)
	out["until"] = Online._num(r, "until")
	out["ends"] = Online._num(r, "ends")
	out["season"] = _season(r.get("season"))
	var was: Variant = r.get("last")
	out["last"] = {"season": _season(was.get("season")), "points": clampi(int(Online._num(was, "points")), 0, 1_000_000)} if was is Dictionary and _season(was.get("season")) != "" else {}
	return out


## "2027-1", or "".
static func _season(what: Variant) -> String:
	return what if what is String and RegEx.create_from_string("^20\\d\\d-[1-4]$").search(what) else ""


static func season_name(which: String) -> String:
	return Lang.t("Mùa %s/%s") % [which.right(1), which.left(4)]


## Which season it is and how long it still goes on, and the tier of the one before; "" when that is not known.
static func season_line(r: Dictionary) -> String:
	if r.get("season", "") == "":
		return ""
	var days := ceili((r["ends"] / 1000.0 - Time.get_unix_time_from_system()) / 86400.0)
	var out := season_name(r["season"]) + (Lang.t(", còn %d ngày") % days if days > 0 else "")
	return out + (Lang.t(". Mùa trước: %s") % name_of(r["last"]["points"]) if not r["last"].is_empty() else "")


## The best of the season as the server tells them: {all: [{name, points, games, wins}], me: place or 0}.
static func clean_top(r: Dictionary) -> Dictionary:
	var all := []
	for a: Variant in (r["top"] as Array).slice(0, 100) if r.get("top") is Array else []:
		if a is Dictionary and Nick.ok(a.get("name")):
			all.append({"name": a["name"], "points": clampi(int(Online._num(a, "points")), 0, 1_000_000), "games": clampi(int(Online._num(a, "games")), 0, 99_999), "wins": clampi(int(Online._num(a, "wins")), 0, 99_999)})
	return {"all": all, "me": clampi(int(Online._num(r, "me")), 0, 100_000)}


static func placed(r: Dictionary) -> bool:
	return not r.is_empty() and r["placed"] >= r["placing"]


## In one line, for the home screen.
static func line(r: Dictionary) -> String:
	if r.is_empty():
		return ""
	return "%s, %s" % [name_of(r["points"]), Lang.t("%d điểm") % into(r["points"])[0]] if placed(r) else Lang.t("Xếp hạng %d / %d") % [r["placed"], r["placing"]]


## The badge, the tier and the way to the next step. grow() lets the points run from what they were.
class View extends Control:
	var _r := {}
	var _at := 0.0                 # the points shown now
	var _change := 0
	var _pop := 1.0

	func _init(r: Dictionary) -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(430, 200)
		show_(r)

	func show_(r: Dictionary) -> void:
		_r = r
		_at = r.get("points", 0)
		queue_redraw()

	func grow(r: Dictionary, before: int) -> void:
		_r = r
		_change = r["points"] - before
		_at = before
		if not Rank.placed(r) or Motion.still():
			_at = r["points"]
			queue_redraw()
			return
		var t := create_tween()
		t.tween_interval(0.4)
		t.tween_method(_run, float(before), float(r["points"]), clampf(absf(_change) / 60.0, 0.7, 2.2)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func _run(p: float) -> void:
		if Rank.tier(int(p)) != Rank.tier(int(_at)):
			_pop = 1.35
			create_tween().tween_method(func(x: float):
				_pop = x
				queue_redraw(), 1.35, 1.0, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_at = p
		queue_redraw()

	func _draw() -> void:
		var known := Rank.placed(_r)
		var p := int(round(_at))
		var d := minf(size.y, size.x * 0.50)
		var mid := Vector2(d * 0.5, size.y * 0.5)
		var art := Rank.badge(Rank.tier(p) if known else 0)
		var half := Vector2(d, d) * 0.5 * _pop
		draw_texture_rect(art, Rect2(mid - half, half * 2.0), false, Color.WHITE if known else Color(0.45, 0.45, 0.45, 0.5))
		var x := d + 20.0
		var w := size.x - x
		var y := size.y * 0.5 - 62.0
		if _r.is_empty():
			draw_string(UiKit.SAY, Vector2(x, size.y * 0.5 + 8.0), Lang.t("Đang hỏi máy chủ…"), HORIZONTAL_ALIGNMENT_LEFT, w, 24, UiKit.DIM)
			return
		if not known:
			draw_string(UiKit.SAY, Vector2(x, y), Lang.t("Chưa có hạng"), HORIZONTAL_ALIGNMENT_LEFT, w, 24, UiKit.DIM)
			y += 10.0             # (the marks over the letters)
			_big(Lang.t("Xếp hạng").to_upper(), Vector2(x, y + 56.0), w, UiKit.IVORY)
			var n: int = _r["placing"]
			var wide := minf((w - 8.0 * (n - 1)) / n, 64.0)
			for i in n:
				draw_rect(Rect2(x + i * (wide + 8.0), y + 78.0, wide, 10.0), UiKit.GOLD if i < _r["placed"] else Color(1, 1, 1, 0.16))
			draw_string(UiKit.BODY, Vector2(x, y + 118.0), Lang.t("Đánh %d trận nữa để biết hạng") % (n - _r["placed"]), HORIZONTAL_ALIGNMENT_LEFT, w, 19, UiKit.DIM)
			return
		var step := Rank.into(p)
		draw_string(UiKit.SAY, Vector2(x, y), Lang.t("%d trận, thắng %d") % [_r["games"], _r["wins"]] if _r["games"] > 0 else "", HORIZONTAL_ALIGNMENT_LEFT, w, 24, UiKit.DIM)
		_big(Rank.name_of(p).to_upper(), Vector2(x, y + 56.0), w, Rank.color(p))
		PurseView.bar(self, Rect2(x, y + 76.0, w, 12.0), float(step[0]) / step[1] if step[1] > 0 else 1.0, Rank.color(p))
		var now := Lang.t("%d điểm") % step[0]
		draw_string(UiKit.HEAD, Vector2(x, y + 120.0), now, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, UiKit.IVORY)
		var at := x + UiKit.HEAD.get_string_size(now, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x + 14.0
		if _change != 0:
			draw_string(UiKit.LOUD, Vector2(at, y + 121.0), "%+d" % _change, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, UiKit.GOLD if _change > 0 else UiKit.RED)
		elif step[1] > 0:
			var next := Lang.t("còn %d điểm lên %s") % [step[1] - step[0], Rank.name_of(p - step[0] + step[1])]
			var beside := at + UiKit.BODY.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x <= x + w
			draw_string(UiKit.BODY, Vector2(at if beside else x, y + (119.0 if beside else 146.0)), next, HORIZONTAL_ALIGNMENT_LEFT, x + w - (at if beside else x), 18, UiKit.DIM)

	func _big(text: String, at: Vector2, w: float, c: Color) -> void:
		var long := UiKit.LOUD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 60).x
		draw_string(UiKit.LOUD, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, mini(60, int(60.0 * w / long)), c)


## All the tiers in a row, one's own standing out.
class Road extends Control:
	var _r := {}

	func _init(r: Dictionary) -> void:
		_r = r
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size.y = 92 if UiKit.phone() else 120

	func show_(r: Dictionary) -> void:
		_r = r
		queue_redraw()

	func _draw() -> void:
		var n := Rank.TIERS.size()
		var w := size.x / n
		var mine := Rank.tier(_r["points"]) if Rank.placed(_r) else -1
		Slant.Box.new(Slant.GLASS, Slant.GLASS_LOW, 0).flat().draw(get_canvas_item(), Rect2(Vector2.ZERO, size))
		draw_line(Vector2(w * 0.5, size.y * 0.42), Vector2(size.x - w * 0.5, size.y * 0.42), Color(1, 1, 1, 0.14), 2.0)
		for i in n:
			var mid := Vector2(w * (i + 0.5), size.y * 0.42)
			var d := minf(w * 0.98, size.y * (0.80 if i == mine else 0.62))
			draw_texture_rect(Rank.badge(i), Rect2(mid - Vector2(d, d) * 0.5, Vector2(d, d)), false, Color.WHITE if i == mine or mine < 0 else Color(0.62, 0.62, 0.62))
			draw_string(UiKit.HEAD, Vector2(w * i, size.y - 9.0), Lang.t(Rank.TIERS[i][0]), HORIZONTAL_ALIGNMENT_CENTER, w, 18, Rank.TIERS[i][1] if i == mine else UiKit.DIM)


## How long one has been looking.
class Clock extends Label:
	var _since := Time.get_ticks_msec()

	func _init() -> void:
		add_theme_font_override("font", UiKit.LOUD)
		add_theme_font_size_override("font_size", 96)
		add_theme_color_override("font_color", UiKit.GOLD)
		horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	func _process(_delta: float) -> void:
		var s := (Time.get_ticks_msec() - _since) / 1000
		text = "%d:%02d" % [s / 60, s % 60]


## The best of the season, one under the other; `me` is one's own place.
class Top extends Control:
	const HIGH := 54.0
	var _all := []
	var _me := 0

	func _init(top: Dictionary) -> void:
		_all = top["all"]
		_me = top["me"]
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mouse_filter = Control.MOUSE_FILTER_PASS       # (a finger on it moves the page)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size.y = HIGH * _all.size()

	func _draw() -> void:
		for i in _all.size():
			var a: Dictionary = _all[i]
			var y := i * HIGH
			var mine := i + 1 == _me
			if mine or i % 2 == 0:
				draw_rect(Rect2(0, y, size.x, HIGH), Color(UiKit.GOLD, 0.20) if mine else Color(1, 1, 1, 0.035))
			if mine:
				draw_rect(Rect2(0, y, 4, HIGH), UiKit.GOLD)
			var base := y + HIGH * 0.5 + 9.0
			draw_string(UiKit.LOUD, Vector2(14, base + 1.0), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 56, 30 if i < 3 else 24, UiKit.GOLD if i < 3 else UiKit.DIM)
			draw_texture_rect(Rank.badge(Rank.tier(a["points"])), Rect2(84, y + 2, HIGH - 4, HIGH - 4), false)
			draw_string(UiKit.HEAD, Vector2(150, base), a["name"], HORIZONTAL_ALIGNMENT_LEFT, size.x * 0.32, 24, UiKit.IVORY)
			draw_string(UiKit.SAY, Vector2(size.x * 0.50, base), Rank.name_of(a["points"]), HORIZONTAL_ALIGNMENT_LEFT, size.x * 0.22, 22, Rank.color(a["points"]))
			draw_string(UiKit.BODY, Vector2(size.x * 0.70, base - 1.0), Lang.t("%d trận, thắng %d") % [a["games"], a["wins"]], HORIZONTAL_ALIGNMENT_LEFT, size.x * 0.18, 18, UiKit.DIM)
			draw_string(UiKit.HEAD, Vector2(size.x - 120, base), str(a["points"]), HORIZONTAL_ALIGNMENT_RIGHT, 100, 24, UiKit.IVORY)
