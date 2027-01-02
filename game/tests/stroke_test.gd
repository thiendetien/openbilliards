# Copyright (c) 2026 Bida Sim fork authors.
#
# Headless check of the stroke pad's speed measurement:
#   godot --headless --path game --script res://tests/stroke_test.gd
# Each case draws back, pauses, then pushes through at a known hand speed;
# the struck speed must be within 15 % (timer jitter makes it read low).
extends SceneTree

var got := -1.0


func _init() -> void:
	var pad = load("res://scripts/stroke_pad.gd").new()
	pad.struck.connect(func(v): got = v)
	var ok := true
	for c in [[300, 4, 10000], [300, 10, 20000], [150, 6, 8000]]:
		got = -1.0
		var back: int = c[0]
		var steps: int = c[1]
		var dt_us: int = c[2]
		pad.begin_stroke(0)
		for i in 20:
			pad.move_stroke(back * (i + 1) / 20.0)
			OS.delay_usec(10000)
		OS.delay_usec(50000)
		var addr_px: float = StrokePad.ADDRESS / StrokePad.PX_TO_M
		var travel: float = back + addr_px + 10.0
		for i in range(1, steps + 1):
			OS.delay_usec(dt_us)
			pad.move_stroke(back - travel * i / float(steps))
		var expect: float = travel * StrokePad.PX_TO_M / (steps * dt_us / 1e6) * pad.sensitivity
		var good: bool = got > 0.0 and abs(got - expect) / expect < 0.15
		ok = ok and good
		print("%s backswing %dpx, push %d ms: %.2f m/s (hand %.2f)" % ["OK  " if good else "FAIL", back, steps * dt_us / 1000, got, expect])
	# soft push with NO backswing: the address gap alone must strike
	got = -1.0
	pad.begin_stroke(0)
	for i in range(1, 11):
		OS.delay_usec(15000)
		pad.move_stroke(-2.5 * i)
	var soft_ok: bool = got > 0.0 and got < 0.6
	ok = ok and soft_ok
	print("%s soft push, no backswing: %.2f m/s" % ["OK  " if soft_ok else "FAIL", got])
	# let go while still pushing forward: strikes at the hand speed
	got = -1.0
	pad.begin_stroke(0)
	for i in 10:
		pad.move_stroke(5.0 * (i + 1))
		OS.delay_usec(10000)
	for i in range(1, 4):
		OS.delay_usec(10000)
		pad.move_stroke(50.0 - 8.0 * i)
	pad.end_stroke()
	var rel_ok: bool = got > 0.0
	ok = ok and rel_ok
	print("%s release while pushing: %.2f m/s" % ["OK  " if rel_ok else "FAIL", got])
	# let go after the hand stopped: cancelled
	got = -1.0
	pad.begin_stroke(0)
	pad.move_stroke(40.0)
	OS.delay_usec(150000)
	pad.end_stroke()
	var cancel_ok: bool = got < 0.0
	ok = ok and cancel_ok
	print("%s release after stopping: cancelled" % ["OK  " if cancel_ok else "FAIL"])
	# "drag" style (touch default): pull back, stop, let go = strike; longer = harder
	pad.release_fires = true
	var drag: Array[float] = []
	for back in [60.0, 250.0]:
		got = -1.0
		pad.begin_stroke(0)
		pad.move_stroke(back)
		OS.delay_usec(150000)
		pad.end_stroke()
		drag.append(got)
	got = -1.0
	pad.begin_stroke(0)       # a tap with no pull does nothing
	pad.end_stroke()
	var drag_ok: bool = drag[0] > 0.0 and drag[1] > drag[0] and got < 0.0
	ok = ok and drag_ok
	print("%s drag-release: %.2f / %.2f m/s, tap cancelled" % ["OK  " if drag_ok else "FAIL", drag[0], drag[1]])
	pad.free()
	quit(0 if ok else 1)
