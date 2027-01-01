# Copyright (c) 2027 Bida Sim fork authors.
#
# den_test.gd — 3-6-9: which balls count as lucky and come back up (MatchFlow.lift), on shots played
# by the kernel.   godot --headless --path game --script res://tests/den_test.gd
extends SceneTree

var bad := 0


## `line`: how far each ball is from a corner pocket, all on one line to it; 0 strikes along it.
func play(what: String, line: Dictionary, call_ball: int, off: int, lift: bool, want: Dictionary, v := 2.5, b_off := 0.0) -> void:
	var sim := PoolSim.new()
	sim.new_rack(5)
	var f := MatchFlow.new(sim)
	f.play_as({"game": "den", "race": 20, "nine": 3, "strict": false, "lift": lift})
	f.start_rack()
	var pockets: Array = JSON.parse_string(sim.table_json())["pockets"]
	var k := -1
	var corner := Vector2.ZERO
	for i in pockets.size():
		var c := Vector2(pockets[i]["center"]["x"], pockets[i]["center"]["y"])
		if c.x > 0.3 and c.y > 1.0:
			k = i
			corner = c
	for b in range(1, 10):
		sim.remove_ball(b)
	sim.place_ball(0, -0.5, -1.0)
	for b: int in line:
		var p: Vector2 = corner + Vector2(-1, -1).normalized() * line[b]
		if not sim.place_ball(b, p.x, p.y):
			printerr("no room for ", b)
			bad += 1
	var up: Array = line.keys().filter(func(b): return b > 0)
	up.sort()
	f._take('{"phase":"play","shooter":1,"breaker":2,"onTable":[%s],"consecutiveFouls":{"1":1,"2":0},"pendingDecision":null,"foulContext":null,"result":null}' % ",".join(up.map(func(b): return str(b))))
	if call_ball > 0:
		f.called = {"ball": call_ball, "pocket": (k + off) % 6}
	if sim.shoot(v, PI / 4, 0.0, 0.0, b_off) != "":
		printerr("shot refused")
		bad += 1
	var r := f.settle()
	r["next"] = f.shooter()
	r["table"] = f.on_table().map(func(b): return int(b))
	var ok := want.keys().all(func(w): return r[w] == want[w])
	if r["winner"] < 0:      # the referee understands what was made of its state
		sim.shoot(1.0, 1.0, 0.0, 0.0, 0.0)
		ok = ok and not JSON.parse_string(sim.rules_judge(f.ruleset, f.state, "null")).has("error")
	print("ok   " if ok else "BAD  ", what, "" if ok else "  %s" % r)
	bad += int(not ok)


func _init() -> void:
	var three := {3: 0.22, 2: 0.50, 0: 0.9, 9: 1.6}
	var nine := {9: 0.22, 2: 0.50, 0: 0.9, 3: 1.6, 6: 1.7}
	play("2 onto 3, not called", three, 0, 0, true, {"lifted": [3], "potted": [], "points": [0, 0], "next": 1, "hand": false, "winner": -1, "table": [2, 3, 9]})
	play("2 onto 3, called", three, 3, 0, true, {"lifted": [], "potted": [3], "points": [1, 0], "next": 0})
	play("2 onto 3, another pocket called", three, 3, 1, true, {"lifted": [3], "points": [0, 0], "next": 1})
	play("2 onto 3, luck counts", three, 0, 0, false, {"lifted": [], "points": [1, 0], "next": 0})
	play("3 straight in", {3: 0.3, 0: 0.8, 9: 1.6}, 0, 0, true, {"fouls": [], "lifted": [], "points": [1, 0], "next": 0}, 2.0, -0.45)
	play("2 and 3 both in", {3: 0.10, 2: 0.17, 0: 0.5, 9: 1.6}, 0, 0, true, {"lifted": [3], "potted": [2], "points": [0, 0], "next": 0, "table": [3, 9]}, 5.0)
	play("2 onto 9, not called", nine, 0, 0, true, {"lifted": [9], "points": [0, 0], "next": 1, "winner": -1, "table": [2, 3, 6, 9]})
	play("2 onto 9, called", nine, 9, 0, true, {"lifted": [], "points": [3, 0], "winner": 0})
	print("bad ", bad)
	quit(int(bad > 0))
