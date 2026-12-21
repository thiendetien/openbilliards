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
		for i in range(1, steps + 1):
			OS.delay_usec(dt_us)
			pad.move_stroke(back - (back + 10) * i / float(steps))
		var expect: float = (back + 10) * StrokePad.PX_TO_M / (steps * dt_us / 1e6) * pad.sensitivity
		var good: bool = got > 0.0 and abs(got - expect) / expect < 0.15
		ok = ok and good
		print("%s backswing %dpx, push %d ms: %.2f m/s (hand %.2f)" % ["OK  " if good else "FAIL", back, steps * dt_us / 1000, got, expect])
	pad.free()
	quit(0 if ok else 1)
