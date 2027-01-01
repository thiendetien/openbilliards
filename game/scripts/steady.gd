# Copyright (c) 2026 Bida Sim fork authors.
#
# steady.gd — keeps phones and tablets at their 60 pictures a second: where one falls behind (a close
# look at many balls, a warm device), the 3D picture gets a few pixels fewer, one step at a time. It
# stays so until the level or the hall changes: going up and down would show. Only the 3D picture:
# what is written and pressed stays as sharp as the screen.
class_name Steady
extends RefCounted

const STEP := 0.08
const LEAST := 0.68
const LOOK := 0.5                  # seconds that count as one
const ENOUGH := 0.94               # of the pictures there should be
const WORTH := 1.04                # so much faster a step has to make it, or it was not the pixels

static var share := 1.0            # of the pixels across that the level has (GameSettings.apply_graphics)

var _for := ""                     # level and hall it was found for
var _time := 0.0
var _count := 0
var _bad := 0                      # looks in a row
var _before := 0.0                 # pictures a second before the last step, 0: none to be judged
var _rest := 0                     # looks not to count after a step
var _done := false                 # fewer pixels do not help here: something else is slow


## A picture took `delta` seconds; there should be `goal` a second. True: `share` is another now.
func took(delta: float, goal: float, what: String) -> bool:
	if what != _for:
		var other := share != 1.0
		_for = what
		share = 1.0
		_done = false
		_before = 0.0
		_start_over(2)             # a new hall: the first pictures are always slow
		return other
	if _done or delta > 0.1:           # (a hitch is not a slow device)
		return false
	_time += delta
	_count += 1
	if _time < LOOK:
		return false
	var rate := _count / _time
	_time = 0.0
	_count = 0
	if _rest > 0:
		_rest -= 1
		return false
	if rate >= goal * ENOUGH:
		_bad = 0
		_before = 0.0
		return false
	_bad += 1
	if _bad < 2:
		return false
	if _before > 0.0 and rate < _before * WORTH:       # held back by something else, such as the system saving power
		share = minf(share + STEP, 1.0)
		_done = true
		return true
	if share - STEP < LEAST - 0.001:
		return false
	_before = rate
	share -= STEP
	_start_over(1)
	return true


func _start_over(rest: int) -> void:
	_time = 0.0
	_count = 0
	_bad = 0
	_rest = rest
