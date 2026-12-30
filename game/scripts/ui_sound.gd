# Copyright (c) 2026 Bida Sim fork authors.
#
# ui_sound.gd — every sound that no ball makes: buttons, chalk, the rack being set, fouls, wins.
# It listens to each button there is by itself; which sound a button makes follows from its kind,
# or from its meta "sfx" ("": none). The clips are made by tools/ui_sfx.py.
class_name UiSound
extends Node

const NAMES := ["over", "tap", "step", "back", "no", "go", "chalk", "set", "rack", "tick", "foul", "good", "win", "lose", "match", "cup"]
const OF_BUTTONS := ["over", "tap", "step", "back", "no", "go"]
const BACK := ["Quay lại", "Hủy", "Xong", "Về menu", "Về menu chính", "Rời phòng", "Bỏ giải"]
const VOICES := 6

static var _me: UiSound

var _clips := {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0


static func play(what: String, wait := 0.0) -> void:
	if is_instance_valid(_me):
		_me._play(what, wait)


func _init() -> void:
	_me = self


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n: String in NAMES:
		_clips[n] = load("res://assets/sfx/ui-%s.wav" % n)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
	for n in get_tree().root.find_children("*", "BaseButton", true, false):
		_listen(n)
	get_tree().node_added.connect(_listen)


func _exit_tree() -> void:
	get_tree().node_added.disconnect(_listen)


func _listen(n: Node) -> void:
	if not n is BaseButton or n.has_meta("heard"):
		return
	var b := n as BaseButton
	b.set_meta("heard", true)            # (one that is moved comes into the tree again)
	b.pressed.connect(func(): _play(_kind(b)))
	b.mouse_entered.connect(func():
		if not UiKit.touch and not b.disabled and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			_play("over"))


static func _kind(b: BaseButton) -> String:
	if b.has_meta("sfx"):
		return b.get_meta("sfx")
	if b is Button and b.text in BACK:
		return "back"
	match b.theme_type_variation:
		&"Primary": return "go"
		&"Segment", &"Key", &"Tool": return "step"
	return "tap"


func _play(what: String, wait := 0.0) -> void:
	if not _clips.has(what) or (what in OF_BUTTONS and not GameSettings.read("sound/ui")):
		return
	if wait > 0.0:
		await get_tree().create_timer(wait).timeout
	var p := _voices[_next]
	_next = (_next + 1) % VOICES
	p.stream = _clips[what]
	p.pitch_scale = randf_range(0.97, 1.03) if what in ["tap", "step", "over", "set", "chalk", "rack"] else 1.0
	p.play()
