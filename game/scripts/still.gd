# Copyright (c) 2026 Bida Sim fork authors.
#
# still.gd — a picture beside the words of a page, leaning like the rest of the menu
# (assets/still, made by tools/blender/stills.py).
class_name Still
extends Control

# what stays in sight when a picture is cropped, if that is not its middle
const FOCUS := {"stats": Vector2(0.40, 0.5), "settings": Vector2(0.62, 0.5), "goals": Vector2(0.72, 0.5), "about": Vector2(0.46, 0.5), "wait": Vector2(0.52, 0.5)}

var _focus: Vector2
var _picture: Texture2D


func _init(what: String) -> void:
	_picture = load("res://assets/still/%s.webp" % what)
	_focus = FOCUS.get(what, Vector2(0.5, 0.5))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	resized.connect(queue_redraw)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var ci := get_canvas_item()
	Slant.band(ci, Rect2(Vector2(-(size.y + 12.0) * Slant.LEAN * 0.5, size.y), Vector2(size.x, 12)), 0.0, 12.0, Color(0, 0, 0, 0.45), Color(0, 0, 0, 0.0))
	MenuTile.cover(self, _picture, Slant.shape(r), _focus)
	Slant.edges(ci, r, Slant.BLUE, 0.5)
