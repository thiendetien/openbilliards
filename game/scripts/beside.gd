# Copyright (c) 2026 Bida Sim fork authors.
#
# beside.gd — where one looks from while a friend online is at the table: from beside them, near enough
# to see what cue they play with, and how. It stays until the ball is away; then the
# whole table is seen again. It follows their aim slowly, so that the picture keeps calm
# when they look around. Kernel frame: z is up.
class_name Beside
extends RefCounted

const BACK := 1.45             # behind the cue ball [m]: by the butt, where a cue has its looks
const ASIDE := 0.92            # from the line of the cue
const UP := 0.60
const LOOK := 0.66             # at the cue, so far behind the ball
const FOLLOW := 1.8            # how fast it comes round [1/s]
const STAY := 0.5              # with the cue after the hit [s]

var _ball := Vector3.ZERO
var _yaw := 0.0
var _side := 0.0               # 1: on their left, -1: on their right; 0: not there yet
var _turn := 0.0               # the watcher has walked round ...
var _far := 1.0                # ... and stepped closer, or away


## Another turn: it is looked at afresh from where it suits.
func leave() -> void:
	_side = 0.0
	_turn = 0.0
	_far = 1.0


func advance(delta: float, ball: Vector3, phi: float) -> void:
	if _side == 0.0:
		_yaw = phi
		_ball = ball
		# on the outside of the table, with the cloth behind the cue
		var mid := ball - Vector3(cos(phi), sin(phi), 0.0) * LOOK
		_side = 1.0 if mid.dot(Vector3(-sin(phi), cos(phi), 0.0)) >= 0.0 else -1.0
		return
	var f := 1.0 - exp(-FOLLOW * delta)
	_yaw = lerp_angle(_yaw, phi, f)
	_ball = _ball.lerp(ball, f)


func turn(by: float) -> void:
	_turn = clampf(_turn + by, -1.1, 1.1)


func closer(f: float) -> void:
	_far = clampf(_far * f, 0.6, 1.5)


## [eye, what it looks at]. `narrow`: main.gd _narrow().
func view(narrow: float) -> Array:
	var d := Vector3(cos(_yaw), sin(_yaw), 0.0)
	var at := _ball - d * LOOK
	var off := -d * (BACK - LOOK) + Vector3(-d.y, d.x, 0.0) * _side * ASIDE + Vector3(0.0, 0.0, UP)
	return [at + off.rotated(Vector3(0, 0, 1), _turn) * narrow * _far, at]
