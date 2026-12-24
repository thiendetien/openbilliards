# Copyright (c) 2026 Bida Sim fork authors.
#
# ai_player.gd — the computer at the table. The kernel side (PoolSim.ai_*) picks
# the shot; this acts it out: thinking, putting the cue ball down, lining up,
# a few practice strokes, then the shot itself.
class_name AiPlayer
extends Node

const NAMES := ["Tập sự", "Nghiệp dư", "Khá", "Giỏi", "Cao thủ"]

enum Step { IDLE, THINK, JUDGE, PLACE, TURN, STROKE }

var main: Node3D
var step := Step.IDLE
var _t := 0.0
var _shot := PackedFloat64Array()   # as ai_poll gives it
var _from := Vector3.ZERO
var _phi0 := 0.0


func _init(p_main: Node3D) -> void:
	main = p_main


func hint() -> String:
	match step:
		Step.THINK:
			return "Máy đang tính"
		Step.JUDGE:
			return "Máy đang xem thế bi"
		Step.PLACE:
			return "Máy đặt bi cái"
	return "Máy đang ngắm"


## The cue is in its hands.
func has_cue() -> bool:
	return step == Step.TURN or step == Step.STROKE


## Play the shot that is due.
func take_turn() -> void:
	var flow: MatchFlow = main.flow
	_ask(int(main.hand), flow.can_push(), flow.ai[flow.shooter()], Step.THINK)


## The other side pushed out: play from here, or hand the table back?
func judge_push() -> void:
	var flow: MatchFlow = main.flow
	_ask(0, false, flow.ai[1 - flow.shooter()], Step.JUDGE)


## A shot worked out elsewhere (coach.gd): turn to it, stroke, strike.
func show_shot(shot: PackedFloat64Array) -> void:
	_shot = shot
	_go(Step.TURN)


func cancel() -> void:
	main.sim.ai_cancel()
	step = Step.IDLE


func _ask(hand: int, can_push: bool, level: int, next: Step) -> void:
	var flow: MatchFlow = main.flow
	main.sim.ai_start(JSON.stringify(flow.goal()), hand, flow.is_break(), can_push, level)
	step = next
	_t = 0.0


func _process(delta: float) -> void:
	if step == Step.IDLE or main.menu.is_open():
		return
	_t += delta
	match step:
		Step.THINK, Step.JUDGE:
			if _t < 0.8:   # nobody decides in no time
				return
			var got: PackedFloat64Array = main.sim.ai_poll()
			if not got.is_empty():
				_decided(got)
		Step.PLACE:
			var f := smoothstep(0.0, 0.7, _t)
			var to := Vector3(_shot[1], _shot[2], main.ball_r)
			main.ball_nodes[0].position = _from.lerp(to, f) + Vector3(0, 0, sin(f * PI) * 0.06)
			if _t > 0.9:
				main.sim.place_ball(0, to.x, to.y)
				main._apply_samples(main.sim.rest_samples())
				_go(Step.TURN)
		Step.TURN:
			main.phi = lerp_angle(_phi0, _shot[4], smoothstep(0.0, 0.9, _t))
			main.pull = 0.02
			if _t > 1.2:
				_go(Step.STROKE)
		Step.STROKE:
			# two practice strokes, then a backswing as long as the shot is hard
			var back := clampf(0.05 + _shot[3] * 0.025, 0.06, 0.25)
			if _t < 1.4:
				main.pull = 0.015 + back * 0.45 * (0.5 - 0.5 * cos(_t / 0.7 * TAU))
			elif _t < 2.1:
				main.pull = 0.015 + back * smoothstep(1.4, 2.0, _t)
			else:
				main.pull -= _shot[3] * delta
				if main.pull <= 0.0:
					step = Step.IDLE
					main.ai_strike(_shot)


func _decided(got: PackedFloat64Array) -> void:
	if step == Step.JUDGE:
		step = Step.IDLE
		main._answer_push(got.size() < 10 or got[9] < 0.45)
		return
	_shot = got
	if got.size() < 10:   # nothing found: just play at the ball
		main._aim_at_ball(main.flow.on_ball())
		_shot = PackedFloat64Array([0.0, 0.0, 0.0, 2.5, main.phi, 0.05, 0.0, 0.0, 0.0, 0.0])
	if _shot[8] > 0.0:
		main._toggle_push()
	_from = main.ball_nodes[0].position
	_go(Step.PLACE if _shot[0] > 0.0 else Step.TURN)


func _go(next: Step) -> void:
	step = next
	_t = 0.0
	if next == Step.TURN:
		_phi0 = main.phi
		main.show_ai_aim(_shot)
