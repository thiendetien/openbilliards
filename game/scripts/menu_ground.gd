# Copyright (c) 2026 Bida Sim fork authors.
#
# menu_ground.gd — what is behind a page of the menu: a photograph of the club out of
# focus that drifts slowly, and dust in the light before it. On the first page a cue ball lies
# sharp below the tiles, so there it hardly moves. All of it runs on the GPU from the time alone, so
# it goes on where it was when the next page comes; only the picture fades over.
class_name MenuGround
extends ColorRect

const PICTURES := {
	"play": [preload("res://assets/menu/back_play.webp"), Color("e8eee8")],
	"play_wide": [preload("res://assets/menu/back_play_wide.webp"), Color("e8eee8")],     # for a phone, which is low
	"versus": [preload("res://assets/menu/back_versus.webp"), Color("e8eee8")],
	"online": [preload("res://assets/menu/back_online.webp"), Color("e8eee8")],
	"cups": [preload("res://assets/menu/back_cups.webp"), Color("e8eee8")],
	"shop": [preload("res://assets/menu/back_shop.webp"), Color("e8eee8")],
	"stats": [preload("res://assets/menu/back_stats.webp"), Color("e8eee8")],
	"settings": [preload("res://assets/menu/back_settings.webp"), Color("e8eee8")],
}
const SPECKS := 64
const TURN := 0.055                 # of the page: how far turning one carries the nearest dust

static var _last := ""              # the picture of the page before this one
static var _pushed := 0.0

var _wall := ShaderMaterial.new()
var _dust := ShaderMaterial.new()


func _init(picture: String) -> void:
	if picture == "play" and UiKit.phone():
		picture = "play_wide"
	var before := _last if _last != "" else picture
	_last = picture
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_wall.shader = preload("res://shaders/menu_back.gdshader")
	_wall.set_shader_parameter("wall", PICTURES[picture][0])
	_wall.set_shader_parameter("last", PICTURES[before][0])
	_wall.set_shader_parameter("calm", float(picture.begins_with("play")))
	_wall.set_shader_parameter("last_calm", float(before.begins_with("play")))
	_wall.set_shader_parameter("fresh", 0.0 if before != picture else 1.0)
	material = _wall
	_dust.shader = preload("res://shaders/menu_dust.gdshader")
	_dust.set_shader_parameter("tint", PICTURES[picture][1])
	_dust.set_shader_parameter("pushed", _pushed)
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var many := MultiMesh.new()
	many.mesh = quad
	many.instance_count = SPECKS
	for i in SPECKS:
		many.set_instance_transform_2d(i, Transform2D.IDENTITY)
	var specks := MultiMeshInstance2D.new()
	specks.multimesh = many
	specks.material = _dust
	add_child(specks)
	resized.connect(func(): _both("size", size))


func _ready() -> void:
	# (asked for in the settings of the phone or the computer)
	if Motion.still():
		_both("moves", 0.0)
		_wall.set_shader_parameter("fresh", 1.0)
		return
	var from := _pushed
	_pushed = fposmod(_pushed - TURN, 1000.0)
	var t := create_tween().set_parallel()
	t.tween_method(func(x: float): _wall.set_shader_parameter("fresh", x), _wall.get_shader_parameter("fresh"), 1.0, 0.6)
	t.tween_method(func(x: float): _dust.set_shader_parameter("pushed", x), from, from - TURN, 1.6).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)


## The hole the table shows through, in pixels.
func open(window: Vector4) -> void:
	_both("window", window)


func _both(what: String, value: Variant) -> void:
	_wall.set_shader_parameter(what, value)
	_dust.set_shader_parameter(what, value)
