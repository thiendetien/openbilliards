# Copyright (c) 2026 Bida Sim fork authors.
#
# game_ui.gd — everything drawn over the table that is not a cue control:
# scoreboard, announcements, questions.
class_name GameUi
extends CanvasLayer

var board: Scoreboard
var _banner: Label
var _banner_sub: Label
var _banner_box: PanelContainer
var _tween: Tween
var _dialog: Control
var _meeting: Versus


func _init() -> void:
	layer = 5
	board = Scoreboard.new()
	board.visible = false
	add_child(board)
	_banner_box = PanelContainer.new()
	_banner_box.theme = UiKit.theme()
	_banner_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner_box.offset_top = 112
	_banner_box.modulate.a = 0.0
	var v := UiKit.vbox(-2)
	var small := UiKit.phone()
	_banner = UiKit.label("", 25 if small else 38, UiKit.IVORY, UiKit.TITLE)
	_banner_sub = UiKit.label("", 16 if small else 19)
	if small:
		v.add_theme_constant_override("separation", -2)
	for l: Label in [_banner, _banner_sub]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	_banner_box.add_child(v)
	for c: Control in [_banner_box, v]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_banner_box)


const LETTERS := "aàáảãạăằắẳẵặâầấẩẫậbcdđeèéẻẽẹêềếểễệghiìíỉĩịjklmnoòóỏõọôồốổỗộơờớởỡợpqrstuùúủũụưừứửữựvwxyỳýỷỹỵz0123456789–,.:!?()%°+"
var _win: Texture2D            # kept: to load it only once the match is won would show


## Everything it may have to say, once, behind something that hides it: a letter is painted when it is first written.
func rehearse(on: bool) -> void:
	close_dialog()
	hush()
	if on:
		var all := LETTERS + LETTERS.to_upper()
		ask(all, all, [[all, func(): pass], [all, func(): pass]], null, true)
		announce(all, all, true)


## `bad`: a foul or a miss.
func announce(text: String, sub := "", bad := false, secs := 2.6) -> void:
	_banner.text = text
	_banner_sub.text = sub
	_banner_sub.visible = sub != ""
	var back := UiKit.plate(26)
	if UiKit.phone():      # no room beside the balls: it takes the place of the scores for as long as it is up
		back = UiKit.plate(18)
		back.content_margin_top = 2
		back.content_margin_bottom = 4
		_banner_box.offset_top = 6 if board.visible else 72
		_banner_box.custom_minimum_size.x = Scoreboard.W * Scoreboard.SMALL if board.visible else 0.0
		board.modulate.a = 0.0
	if bad:
		back.bg_color = Color(UiKit.RED, 0.96)
	_banner_box.add_theme_stylebox_override("panel", back)
	_banner_box.reset_size()
	if _tween:
		_tween.kill()
	_banner_box.modulate.a = 1.0
	_tween = create_tween()
	_tween.tween_interval(secs)
	_tween.tween_property(_banner_box, "modulate:a", 0.0, 0.5)
	_tween.parallel().tween_property(board, "modulate:a", 1.0, 0.5)


func hush() -> void:
	end_meeting()
	if _tween:
		_tween.kill()
	_banner_box.modulate.a = 0.0
	board.modulate.a = 1.0


## A modal question. `choices` = [[text, callable], ...]; the first is the main one.
## `more`: something to show between the words and the buttons. `won`: with a picture over it all.
func ask(title: String, text: String, choices: Array, more: Control = null, won := false) -> void:
	close_dialog()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var v := UiKit.vbox(16)
	if won:
		var art := Still.new("win")
		_win = art.picture()
		art.custom_minimum_size = Vector2(460, 120 if UiKit.phone() else 190)
		v.add_child(art)
	var head := UiKit.label(title, 50, UiKit.IVORY, UiKit.LOUD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	if text != "":
		var body := UiKit.label(text, 20, UiKit.DIM)
		body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(body)
	if more:
		v.add_child(more)
	var row := UiKit.hbox()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in choices.size():
		var cb: Callable = choices[i][1]
		var act := func():
			close_dialog()
			cb.call()
		row.add_child(UiKit.primary(choices[i][0], act, 190) if i == 0 else UiKit.button(choices[i][0], act, 170, 62))
	v.add_child(row)
	_dialog = overlay(v)


## Centre `content` in a panel over a dimmed table that takes every click.
## Two people online sit down: who they are and what they play with. See versus.gd.
func meet(sides: Array) -> void:
	end_meeting()
	_meeting = Versus.new(sides)
	add_child(_meeting)


func end_meeting() -> void:
	if is_instance_valid(_meeting):
		_meeting.leave()


func overlay(content: Control, dim := 0.45) -> Control:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, dim)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.theme = UiKit.theme()
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_child(content)
	center.add_child(panel)
	shade.add_child(center)
	add_child(shade)
	return shade


func close_dialog() -> void:
	if _dialog:
		_dialog.queue_free()
		_dialog = null


func dialog_open() -> bool:
	return _dialog != null
