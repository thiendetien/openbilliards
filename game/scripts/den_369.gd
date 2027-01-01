# Copyright (c) 2026 Bida Sim fork authors.
#
# den_369.gd — "đánh đền 3-6-9", as 9-ball is played in Vietnamese pool halls: the same rules, but
# the 3, the 6 and the 9 are worth points. Potted cleanly they pay the shooter; the 3 or the 6 going
# down on a foul pays the other one instead. Points only, never money.
#
#   one of them by luck        back on its spot, pays nothing, and the turn goes on only if another ball
#                              went in (MatchFlow.lift, _lucky); or it counts like any other, as they agree
#   the 9 on the break         all three at once
#   the 9 on a foul            back on its spot; "strict": the rack is lost and the 9 paid
#   three fouls in a row       the rack is lost and the 9 paid
#   3 or 6 on a push-out       nothing
class_name Den369
extends RefCounted

const TARGETS := [10, 20, 30, 50]
const NINES := [3, 4]


static func worth(ball: int, nine: int) -> int:
	return {3: 1, 6: 2, 9: nine}.get(ball, 0)


## Adds "points" (what each seat gets) to what MatchFlow found for a shot of `seat`, and may end the rack.
static func settle(r: Dictionary, seat: int, breaking: bool, push: bool, nine: int, strict: bool) -> void:
	var got := [0, 0]
	var other := 1 - seat
	if r["fouls"].is_empty():
		if breaking and r["winner"] == seat:
			got[seat] = worth(3, nine) + worth(6, nine) + nine
		elif not push:
			for b in r["potted"]:
				got[seat] += worth(b, nine)
	else:
		for b in r["potted"]:
			got[other] += worth(b, nine) if b != 9 else 0
		if strict and r["winner"] < 0 and 9 in r["potted"]:
			r.merge({"winner": other, "by": "nine-on-foul", "hand": false, "ask": false}, true)
		if r["winner"] == other:
			got[other] += nine
	r["points"] = got
