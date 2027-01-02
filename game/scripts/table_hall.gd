# Copyright (c) 2026 Bida Sim fork authors.
#
# table_hall.gd — playing with strangers: a hall seen from above, a picture for each of its
# tables, so that one sees what is played there and who sits at it (assets/seats, made by
# tools/blender/stills.py). Beside it the table one has pressed, and the way to its chairs.
# What goes on in the halls comes from lobby.gd.
class_name TableHall
extends HBoxContainer

signal sit(code: String)                       # at the table of somebody who waits
signal take(hall: String, n: int)              # a table of my own; 0: any that is free
signal set_up(key: String)                     # a setting has changed what the panel has to show

const NAMES := {"plain": "Sảnh thường", "club": "Sảnh Câu lạc bộ"}
const SEATS := [Vector2(0.322, 0.21), Vector2(0.678, 0.21)]     # the chairs in the pictures, in shares of them
const SHAPE := 380.0 / 640.0
const FACES := ["3f86a8", "a8553f", "5f8f4a", "8a5aa5", "b08a35", "4a6fb5"]

static var hall := "plain"                     # the one last looked at
static var _pictures := {}

var beside: Control                            # something to stand at the end of the line over the tables
var _at := 0                                   # the table pressed; 0: none
var _lobby := Lobby.new()
var _tiles: Array[Tile] = []
var _grid := GridContainer.new()
var _scroll := ScrollContainer.new()
var _note: Label
var _panel: VBoxContainer
var _rolled := 0                               # how far its settings are
var _shown := "?"                              # what the panel was built for


func _init() -> void:
	add_theme_constant_override("separation", 22)
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	var left := UiKit.vbox(8)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(left)
	_note = UiKit.label("Đang vào sảnh…", 20, UiKit.IVORY)
	var line := UiKit.hbox(14)
	left.add_child(line)
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(_note)
	if beside:
		line.add_child(beside)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(_scroll)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.columns = 3 if UiKit.phone() else 4
	for k in ["h_separation", "v_separation"]:
		_grid.add_theme_constant_override(k, 14)
	var clear := MarginContainer.new()         # (the shadows need room)
	clear.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		clear.add_theme_constant_override("margin_" + side, {"left": 0, "right": 14, "top": 2, "bottom": 14}[side])
	_scroll.add_child(clear)
	clear.add_child(_grid)
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 330
	card.add_theme_stylebox_override("panel", Slant.Box.new(Slant.GLASS, Slant.GLASS_LOW, 22).flat())
	add_child(card)
	_panel = UiKit.vbox(10)
	card.add_child(_panel)
	_lobby.changed.connect(_look)
	add_child(_lobby)
	_look()


func go_to(which: String) -> void:
	hall = which
	_at = 0
	_scroll.scroll_vertical = 0
	_look()


## To the first who waits, or else to a table where somebody may come.
func play_now() -> void:
	for n: int in range(1, _lobby.size[hall] + 1):
		if _lobby.at(hall, n).has("code") and not _lobby.at(hall, n)["id"] in Online.shunned:
			sit.emit(_lobby.at(hall, n)["code"])
			return
	take.emit(hall, 0)


func _look() -> void:
	var size_: int = _lobby.size[hall] if _lobby.there else 0
	while _tiles.size() > size_:
		_tiles.pop_back().queue_free()
	while _tiles.size() < size_:
		var t := Tile.new(_tiles.size() + 1)
		t.pressed.connect(_press.bind(t.n))
		_tiles.append(t)
		_grid.add_child(t)
	var waits := 0
	var plays := 0
	for t in _tiles:
		var what := _lobby.at(hall, t.n)
		waits += int(what.has("code"))
		plays += int(what.has("name2"))
		t.show_(what, t.n == _at)
	_note.text = Lang.t("Không vào được sảnh, kiểm tra mạng. Đang thử lại…") if _lobby.lost else Lang.t("Đang vào sảnh…") if not _lobby.there \
		else Lang.t("%d bàn chờ người, %d bàn đang đánh, %d bàn trống") % [waits, plays, size_ - waits - plays]
	_fill()


func _press(n: int) -> void:
	_at = n
	_look()


# ---- the table one has pressed -----------------------------------------------------
func _fill() -> void:
	var what := _lobby.at(hall, _at) if _at > 0 else {}
	var now := JSON.stringify([hall, _at, what, _lobby.there])
	if now == _shown:
		return
	_shown = now
	for old in _panel.get_children():
		_panel.remove_child(old)
		old.queue_free()
	var tight := _at > 0 and what.is_empty() and (hall == "club" or get_viewport_rect().size.y < 800.0)     # no room for the settings as well
	_panel.add_theme_constant_override("separation", 5 if tight else 10)
	if not tight:
		var big := Tile.new(_at)
		big.large = true
		big.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_panel.add_child(big)
		big.show_(what, false)
	var say := func(text: String, px := 20, color := UiKit.IVORY, font: Font = null):
		var l := UiKit.label(text, px, color, font)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 270
		_panel.add_child(l)
	if _at == 0:
		say.call(Lang.t(NAMES[hall]), 32, UiKit.IVORY, UiKit.LOUD)
		say.call(Lang.t("9 bi, đua 3 ván, mỗi cú 30 giây. Ai ngồi vào trước thì chọn phòng.") if hall == "plain" else Lang.t("Đủ thể thức, đủ phòng. Ai ngồi vào trước thì đặt luật, người sau chơi theo."), 19, UiKit.DIM)
		say.call(Lang.t("Bấm vào một bàn để ngồi. Bàn có dấu + là đang chờ người."), 19, UiKit.DIM)
		return
	say.call(Lang.t("Bàn %d") % _at, 26 if tight else 32, UiKit.IVORY, UiKit.LOUD)
	if what.has("name2"):
		say.call("%s  %d – %d  %s" % [what["name"], what["s"][0], what["s"][1], what["name2"]], 24, UiKit.IVORY, UiKit.SAY)
		say.call(rules(what), 19, UiKit.DIM)
		say.call(Lang.t("Bàn này đủ người rồi."), 19, UiKit.DIM)
	elif what.has("code"):
		say.call(Lang.t("%s đang chờ người") % what["name"], 24, UiKit.IVORY, UiKit.SAY)
		say.call(rules(what), 19, UiKit.DIM)
		_foot(func(): sit.emit(what["code"]))
	elif what.has("name"):
		say.call(Lang.t("Bạn đã chặn người này."), 19, UiKit.DIM)
	else:
		if hall == "plain":
			say.call(rules({"game": "nine", "race": Online.PLAIN["race"], "secs": Online.PLAIN["secs"]}), 19, UiKit.DIM)
			say.call(Lang.t("Bạn ngồi trước nên được chọn phòng:"), 19, UiKit.IVORY)
			_places()
			_foot(func(): take.emit(hall, _at))
			return
		var game: String = GameSettings.read("match/game")
		var kind := OptionTile.new("Thể thức", "match/game", MatchFlow.GAMES.keys().map(func(g): return [g, Lang.t(MatchFlow.GAMES[g]["name"])]))
		kind.chosen.connect(func():
			_shown = "?"
			_fill(), CONNECT_DEFERRED)
		var tiles := [OptionTile.new("Phòng", "table/hall", ClothPicker.HALLS.keys().map(func(id): return [id, ClothPicker.HALLS[id]])), kind]
		tiles.append(OptionTile.new("Đánh tới", "match/points", Den369.TARGETS.map(func(n): return [n, Lang.t("%d điểm") % n])) if game == "den" \
			else OptionTile.new("Đua tới", "match/race", GameMenu.RACES.map(func(n): return [n, Lang.t("%d ván") % n])))
		tiles.append(OptionTile.new("Thời gian mỗi cú", "online/secs", Online.CLOCKS))
		var roll := ScrollContainer.new()          # (on a phone not all of them are seen at once)
		roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		roll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_panel.add_child(roll)
		var list := UiKit.vbox(0)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		roll.add_child(list)
		for t: OptionTile in tiles:
			t.size_flags_vertical = Control.SIZE_FILL
			var paper := t.get_theme_stylebox("panel").duplicate() as StyleBox
			paper.content_margin_top = 2
			paper.content_margin_bottom = 3
			t.add_theme_stylebox_override("panel", paper)
			list.add_child(t)
			t.mouse_filter = Control.MOUSE_FILTER_PASS
			for c: Control in t.find_children("*", "Control", true, false):
				if c.mouse_filter == Control.MOUSE_FILTER_STOP:
					c.mouse_filter = Control.MOUSE_FILTER_PASS      # (so that they can be dragged)
		roll.set_deferred("scroll_vertical", _rolled)
		roll.get_v_scroll_bar().value_changed.connect(func(at: float): _rolled = int(at))
		_panel.add_child(UiKit.primary("Ngồi vào bàn" if Packs.open("table") else Lang.t("Mở bằng gói %s") % Packs.name_of("table"), func(): take.emit(hall, _at)))


## The places one may choose from in the plain hall, as pictures.
func _places() -> void:
	var all := {}
	for id: String in Switches.places():
		var b := MenuTile.new(ClothPicker.HALLS[id], "", "res://assets/halls/%s.webp" % id, func():
			GameSettings.write("online/place", id)
			for k: String in all:
				all[k].chosen = k == id)
		b.big = 24
		b.custom_minimum_size.y = 96
		b.size_flags_vertical = Control.SIZE_FILL
		b.chosen = id == Online.plain_place()
		all[id] = b
		_panel.add_child(b)


func _foot(act: Callable) -> void:
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel.add_child(gap)
	_panel.add_child(UiKit.primary("Ngồi vào bàn", act))


static func rules(what: Dictionary) -> String:
	return "%s, %s, %s%s" % [Lang.t(MatchFlow.GAMES[what["game"]]["name"]), (Lang.t("%d điểm") if what["game"] == "den" else Lang.t("đua %d ván")) % what["race"],
		Lang.t("mỗi cú %d giây") % what["secs"], ", " + ClothPicker.HALLS[what["place"]] if what.get("place", "") != "" else ""]


# ---- one table ---------------------------------------------------------------------
class Tile extends Button:
	const FOOT := 54.0
	var n := 0
	var large := false                         # in the panel: nothing but the picture
	var _what := {}
	var _on := false
	var _hall := ""

	func _init(number: int) -> void:
		n = number
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_PASS       # (so that the hall can be dragged)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		resized.connect(func():
			var high := roundf(size.x * SHAPE) + (0.0 if large else FOOT)
			if absf(custom_minimum_size.y - high) > 0.5:
				set_deferred("custom_minimum_size", Vector2(0, high)))
		for s: Signal in [button_down, button_up, mouse_entered, mouse_exited]:
			s.connect(queue_redraw)

	func show_(what: Dictionary, on: bool) -> void:
		if what == _what and on == _on and TableHall.hall == _hall:
			return
		_what = what
		_on = on
		_hall = TableHall.hall
		queue_redraw()

	func _picture() -> Texture2D:
		var path := "res://assets/seats/%s_%s.webp" % [TableHall.hall, "empty" if not _what.has("game") else "%s_%s" % [_what["game"], "play" if _what.has("name2") else "wait"]]
		if not TableHall._pictures.has(path):
			TableHall._pictures[path] = load(path)
		return TableHall._pictures[path]

	func _draw() -> void:
		var high := size.y - (0.0 if large else FOOT)
		var r := Rect2(Vector2.ZERO, size)
		var ci := get_canvas_item()
		var down := get_draw_mode() in [DRAW_PRESSED, DRAW_HOVER_PRESSED]
		var lit := down or (is_hovered() and not UiKit.touch)
		Slant.shadow(ci, r)
		MenuTile.cover(self, _picture(), Slant.shape(Rect2(0, 0, size.x, high)), Vector2(0.5, 0.5))
		if lit:
			Slant.band(ci, r, 0.0, high, Color(1, 1, 1, 0.10), Color(1, 1, 1, 0.04))
		var sit_at := func(i: int) -> Vector2: return SEATS[i] * Vector2(size.x, high)
		var face := clampf(size.x * 0.072, 15.0, 26.0)
		if _what.has("name"):
			_face(sit_at.call(0), face, _what["name"], _what["id"])
		if _what.has("name2"):
			_face(sit_at.call(1), face, _what["name2"], _what["id2"])
		elif _what.has("code"):
			var c: Vector2 = sit_at.call(1)
			draw_circle(c, face + 2.0, Color(0, 0, 0, 0.5), true, -1, true)
			draw_circle(c, face, UiKit.GOLD, true, -1, true)
			for d in [Vector2(face * 0.5, 0), Vector2(0, face * 0.5)]:
				draw_line(c - d, c + d, UiKit.INK, 4.0, true)
		if not large:
			Slant.band(ci, r, high, size.y, Slant.GLASS_LOW, Slant.GLASS_LOW)
			_words(0.0, size.y - FOOT * 0.5)
		if _on or lit:
			Slant.frame(ci, r, UiKit.IVORY)
		elif _what.has("code") and not large:
			Slant.frame(ci, r, UiKit.GOLD, 2.0)

	## Its number and who is there; under that what they play and how they stand.
	func _words(x: float, y: float) -> void:
		draw_string(UiKit.LOUD, Vector2(x + 12.0, y + 8.0), str(n), HORIZONTAL_ALIGNMENT_LEFT, 44, 26, UiKit.IVORY if _what.has("name") else UiKit.DIM)
		x += 50.0
		if not _what.has("game"):
			draw_string(UiKit.HEAD, Vector2(x, y + 6.0), _what["name"] if _what.has("name") else Lang.t("Trống"), HORIZONTAL_ALIGNMENT_LEFT, size.x - 60.0, 18, UiKit.DIM)
			return
		var who: String = _what["name"] + (" – " + _what["name2"] if _what.has("name2") else "")
		var words := who
		while words != "" and UiKit.HEAD.get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x > size.x - 62.0:
			words = words.left(-1)
			who = words.strip_edges() + "…"
		draw_string(UiKit.HEAD, Vector2(x, y - 4.0), who, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UiKit.IVORY)
		var game := Lang.t({"nine": "9 bi", "ten": "10 bi", "eight": "8 bi", "den": "3-6-9"}[_what["game"]])
		draw_string(UiKit.HEAD, Vector2(x, y + 17.0), game + ("   %d – %d" % [_what["s"][0], _what["s"][1]] if _what.has("name2") else ", " + Lang.t("đang chờ")), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UiKit.GOLD)

	func _face(at: Vector2, r: float, who: String, id: String) -> void:
		draw_circle(at, r + 2.0, Color(0, 0, 0, 0.5), true, -1, true)
		draw_circle(at, r, Color(FACES[absi(hash(id + who)) % FACES.size()]), true, -1, true)
		draw_arc(at, r, 0, TAU, 40, UiKit.IVORY, 2.0, true)
		var px := int(r * 1.15)
		draw_string(UiKit.HEAD, at + Vector2(-r, px * 0.36), who.left(1).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, px, UiKit.IVORY)
