# Copyright (c) 2026 Bida Sim fork authors.
#
# ball_chalk.gd — the chalk the tip leaves on the cue ball: a small blue smudge just where
# it struck, turning with the ball. Every shot rubs the older ones off a little.
class_name BallChalk
extends RefCounted

const MOST := 8          # as many as ball.gdshader draws
const STAYS := 0.70      # of a mark after another shot
const GONE := 0.10

var _ball: ShaderMaterial
var _marks: Array[Vector4] = []      # where on the ball (its own frame), w: how much chalk
var _shown := -1


func _init(ball: ShaderMaterial) -> void:
	_ball = ball


## Struck at `point`, from the middle of the ball, with the ball lying as `lies`.
func strike(point: Vector3, lies: Quaternion, speed: float) -> void:
	var left: Array[Vector4] = []
	for m in _marks:
		m.w *= STAYS
		if m.w > GONE:
			left.append(m)
	var at := lies.inverse() * point.normalized()
	left.append(Vector4(at.x, at.y, at.z, lerpf(0.55, 1.0, clampf(speed / 3.0, 0.0, 1.0))))
	_marks = left.slice(-MOST)
	_shown = -1


## The newest mark is not there yet while the cue is still on its way.
func show(struck := true) -> void:
	var n := _marks.size() if struck else maxi(_marks.size() - 1, 0)
	if n == _shown:
		return
	_shown = n
	var all := PackedVector4Array(_marks)
	all.resize(MOST)
	_ball.set_shader_parameter("chalk", all)
	_ball.set_shader_parameter("chalk_count", n)


func keep() -> Array[Vector4]:
	return _marks.duplicate()


func put_back(was: Array[Vector4]) -> void:
	_marks = was.duplicate()
	_shown = -1
	show()


func wipe() -> void:
	put_back([] as Array[Vector4])
