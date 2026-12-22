# Copyright (c) 2026 Bida Sim fork authors.
#
# game_ui.gd — everything drawn over the table that is not a cue control:
# scoreboard, announcements, questions.
class_name GameUi
extends CanvasLayer

var board: Scoreboard
var _banner: Label
var _banner_sub: Label
var _banner_box: Control
var _tween: Tween
var _dialog: Control


func _init() -> void:
	layer = 5
	board = Scoreboard.new()
	board.visible = false
	add_child(board)
	var v := UiKit.vbox(2)
	v.anchor_left = 0.0
	v.anchor_right = 1.0
	v.offset_top = 118
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner = _shadowed(UiKit.label("", 34))
	_banner_sub = _shadowed(UiKit.label("", 20, Color(1, 1, 1, 0.85)))
	v.add_child(_banner)
	v.add_child(_banner_sub)
	v.modulate.a = 0.0
	_banner_box = v
	add_child(v)


func _shadowed(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("outline_size", 8)
	return l


func announce(text: String, sub := "", color := Color.WHITE, secs := 2.6) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	_banner_sub.text = sub
	if _tween:
		_tween.kill()
	_banner_box.modulate.a = 1.0
	_tween = create_tween()
	_tween.tween_interval(secs)
	_tween.tween_property(_banner_box, "modulate:a", 0.0, 0.5)


## A modal question. `choices` = [[text, callable], ...]; the first is the main one.
func ask(title: String, text: String, choices: Array) -> void:
	close_dialog()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var v := UiKit.vbox(16)
	var head := UiKit.label(title, 30, UiKit.GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	if text != "":
		var body := UiKit.label(text, 20, Color(1, 1, 1, 0.85))
		body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(body)
	var row := UiKit.hbox()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in choices.size():
		var cb: Callable = choices[i][1]
		var act := func():
			close_dialog()
			cb.call()
		row.add_child(UiKit.primary(choices[i][0], act, 190) if i == 0 else UiKit.button(choices[i][0], act, 190))
	v.add_child(row)
	_dialog = overlay(v)


## Centre `content` in a panel over a dimmed table that takes every click.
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
