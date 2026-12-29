# Copyright (c) 2026 Bida Sim fork authors.
#
# curtain.gd — the picture of the splash screen, kept up while the game is put together
# behind it. The engine takes its own splash down with the first frame it draws, and that is
# long before there is anything to see. It lies exactly where that one lay, so the change
# does not show, and dissolves into what comes after.
class_name Curtain
extends CanvasLayer

const PICTURE := preload("res://assets/splash.png")
const LINE := Rect2(1101, 1052, 656, 6)    # where the bar goes: on the picture, under the name [its pixels]
const FADE := 0.6                          # [s]

var _all := Control.new()
var _bar := ColorRect.new()
var _fill := ColorRect.new()
var _word: Label
var _share := 0.0                          # how far the work is
var _shown := 0.0                          # and what the bar shows of it
var _up := 0.0                             # how long it has been up [s]
var _watch := Callable()                   # says how far the rest is; 1: it can go
var _seen := 0                             # pictures since `follow`
var _first := false


func _init() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_first = not GameSettings.read("game/prepared")
	_all.set_anchors_preset(Control.PRESET_FULL_RECT)
	_all.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_all)
	var p := TextureRect.new()
	p.texture = PICTURE
	p.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_all.add_child(p)
	_bar.color = Color(UiKit.IVORY, 0.18)
	_fill.color = UiKit.GOLD
	_word = UiKit.label("Đang chuẩn bị bàn. Chỉ lần đầu mới lâu." if _first else "Đang chuẩn bị bàn", 20, UiKit.IVORY)
	_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for c: Control in [_bar, _fill, _word]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_all.add_child(c)
	_lay_out()


## The work has come this far. Awaitable: until a picture with the bar there has been drawn.
func reach(share: float) -> void:
	_share = share
	_shown = share
	_lay_out()
	await get_tree().process_frame
	await get_tree().process_frame


## Goes as soon as `how_far` says 1; the bar runs through what is left by it.
func follow(how_far: Callable) -> void:
	_watch = how_far


func _process(delta: float) -> void:
	_up += delta
	if _watch.is_valid():
		_seen += 1
		var far: float = _watch.call() if _seen > 6 else 0.0     # (a menu needs a few pictures to be there)
		_shown = maxf(_shown, lerpf(_share, 1.0, far))
		if far >= 1.0:
			if _first:
				_first = false
				GameSettings.write("game/prepared", true)
			_all.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_all.modulate.a -= minf(delta, 0.034) / FADE
			if _all.modulate.a <= 0.0:
				queue_free()
	_lay_out()


func _lay_out() -> void:
	var size := get_viewport().get_visible_rect().size
	var of := PICTURE.get_size()
	var k := maxf(size.x / of.x, size.y / of.y)
	var at := (size - of * k) * 0.5 + LINE.position * k
	_bar.position = at
	_bar.size = LINE.size * k
	_fill.position = at
	_fill.size = Vector2(LINE.size.x * clampf(_shown, 0.0, 1.0), LINE.size.y) * k
	_word.reset_size()
	_word.position = Vector2(at.x + (LINE.size.x * k - _word.size.x) * 0.5, at.y + 14.0)
	# a quick start does not need to be explained
	var seen := 1.0 if _first else smoothstep(0.5, 0.9, _up)
	for c: Control in [_bar, _fill, _word]:
		c.modulate.a = seen
