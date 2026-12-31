# Copyright (c) 2026 Bida Sim fork authors.
#
# film_shots.gd — the strokes of the opening film: a break that leaves the 1 to the 5 and the 9,
# the 3, the 4 and the 5, one after the other, and the 9. All are real strokes, played by the kernel when
# the game opens and always the same ones; each has a table of its own, so that the film can
# cut from one to the next at once. intro.gd says which one is on, and how far it has got.
class_name FilmShots
extends RefCounted

# Chosen from hundreds that the kernel tried: this rack, and strokes in the middle of what still goes in
const RACK := 562
# where the balls lie once the 1 and the 2 are gone, which is not shown [m, the kernel's]
const LIE := {3: [-0.45, -0.95], 4: [-0.30, 0.35], 5: [-0.50, 1.05], 9: [0.30, -0.75]}
# the cue ball, the way [rad], the speed [m/s], the butt raised [deg], how far above the middle it is
# struck (of its radius). The break goes at the 1; the 3 draws the cue ball back, the 4 is a bank.
# The 9 is cut thin, by 62 degrees, from 1.7 m away; it brushes the jaw of the pocket before it drops
const SHOTS := {
	"break": {"from": [0.40, -0.70], "v": StrokePad.V_MAX, "up": 2.45, "b": 0.0},
	"3": {"from": [-0.24, -0.52], "phi": -2.020908, "v": 4.4, "up": 4.0, "b": -0.45},
	"4": {"from": [0.15, 0.46], "phi": -2.912361, "v": 4.6, "up": 4.0, "b": 0.0},
	"5": {"from": [0.05, -0.50], "phi": 1.906725, "v": 7.5, "up": 4.0, "b": 0.0},
	"9": {"from": [0.25, 0.95], "phi": -1.510968, "v": 2.1, "up": 4.0, "b": 0.0},
}

var _sims := {}
var _phi := {}


func _init(table: String) -> void:
	var gone: Array[int] = []
	for id: String in SHOTS:
		var s: Dictionary = SHOTS[id]
		var sim := PoolSim.new()
		sim.new_rack_on(table, RACK)
		if id == "break":
			sim.place_cue_ball(s["from"][0], s["from"][1])
			var at := sim.rest_samples()      # (a Vector2 or a position is rounded: enough to send every ball elsewhere)
			var one := sim.ball_ids().find(1) * 8
			_phi[id] = atan2(at[one + 1] - at[1], at[one] - at[0])
		else:
			for ball in range(1, 10):
				if LIE.has(ball) and not ball in gone:
					sim.place_ball(ball, LIE[ball][0], LIE[ball][1])
				else:
					sim.remove_ball(ball)
			gone.append(int(id))
			sim.place_cue_ball(s["from"][0], s["from"][1])
			_phi[id] = s["phi"]
		sim.take_cue(cue(id))
		sim.shoot(s["v"], _phi[id], deg_to_rad(s["up"]), 0.0, s["b"])
		_sims[id] = sim


## How the 9 lies (a node under `kernel`) so that its number is upright and looks at the camera
## that waits in front of it. (The number is painted at +X of the ball.)
static func nine_up(kernel: Quaternion) -> Quaternion:
	var x := Vector3(-0.14, 0.035, -0.30).normalized()
	var z := x.cross(Vector3.UP).normalized()
	return kernel.inverse() * Basis(x, z.cross(x), z).get_rotation_quaternion()


## The balls `clock` seconds after the tip has met the ball.
func balls(id: String, clock: float) -> PackedFloat64Array:
	var sim: PoolSim = _sims[id]
	return sim.sample(minf(clock, sim.show_until())) if clock > 0.0 else sim.rest_samples()


func sounds(id: String) -> PackedFloat64Array:
	return _sims[id].sound_cues()


func cue(id: String) -> String:
	return "break" if id == "break" else "play"


func pose(stick: CueStick, id: String, pull: float, r: float, half: Vector2) -> void:
	var s: Dictionary = SHOTS[id]
	var from := Vector3(s["from"][0], s["from"][1], r)
	var up := deg_to_rad(s["up"])
	stick.take(cue(id))
	stick.pose(from, r, _phi[id], up, 0.0, s["b"], maxf(pull, -CueStick.room_ahead(from, r, _phi[id], up, 0.0, s["b"], half)))
