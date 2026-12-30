# Copyright (c) 2026 Bida Sim fork authors.
#
# match_flow.gd — one match: racks, turns, score. The referee is the kernel-side
# rules engine (PoolSim.rules_*); this keeps its state string between shots and
# turns its judgments into what the table should do next.
class_name MatchFlow
extends RefCounted

const FOULS := {
	"no-contact": "bi cái không chạm bi nào",
	"wrong-first-ball": "chạm sai bi trước",
	"no-rail-after-contact": "không bi nào chạm băng",
	"illegal-break": "phá bi chưa đủ 4 bi chạm băng",
	"ball-off-table": "bi văng khỏi bàn",
	"scratch": "bi cái rơi lỗ",
	"three-consecutive-fouls": "ba lỗi liên tiếp",
	"time": "hết giờ",
}

var sim: PoolSim
var ruleset := "nineball-v2"
var race := 5
var names := ["Người chơi 1", "Người chơi 2"]
var ai := [0, 0]            # per seat: 0 a person, 1..5 the computer at that level
var score := [0, 0]
var breaker := 0            # seat 0 / 1; the break alternates
var push := false           # a push out is declared for the coming shot
var state := ""             # the ruleset's own JSON, passed back verbatim
var view: Dictionary = {}   # the same, parsed
var solo := false           # one player, the full rules: seat 0 always shoots, seat 1 is nobody
var rack := 1               # solo: which one this is
var remote := -1            # the seat of a friend on another device (online.gd); -1: nobody
var clock := -1             # seconds left for this shot, -1: no clock
var extras := []            # how often each seat can still have more time in this rack; empty: no such thing
var visits := 1             # solo: times at the table in this rack, a miss or a foul ends one
var fouls := 0              # solo: in this rack


func _init(p_sim: PoolSim) -> void:
	sim = p_sim


func start_rack() -> void:
	push = false
	rack = score[0] + score[1] + 1
	visits = 1
	fouls = 0
	_take(sim.rules_start(ruleset, breaker + 1))


## Everything a shot can change, and back to it (practice: "Đánh lại").
func keep() -> Dictionary:
	return {"state": state, "score": score.duplicate(), "breaker": breaker, "visits": visits, "fouls": fouls}


func put_back(was: Dictionary) -> void:
	push = false
	score = was["score"].duplicate()
	breaker = was["breaker"]
	visits = was["visits"]
	fouls = was["fouls"]
	_take(was["state"])


func shooter() -> int:
	return int(view.get("shooter", 1)) - 1


func on_table() -> Array:
	return view.get("onTable", [])


## The ball that must be hit first (0: no such rule).
func on_ball() -> int:
	return int(on_table().min()) if ruleset != "eightball-v2" and not on_table().is_empty() else 0


## What the computer needs to know about the rules (PoolSim.ai_start).
func goal() -> Dictionary:
	return {"first": [on_ball()], "keep": on_table(), "money": 9, "money_on": true, "rotation": true}


func can_push() -> bool:
	return not solo and view.get("phase", "") == "pushout" and view.get("pendingDecision") == null


func is_break() -> bool:
	return view.get("phase", "") == "break"


func fouls_of(seat: int) -> int:
	return int(view.get("consecutiveFouls", {}).get(str(seat + 1), 0))


## Judge the shot just played and commit it to the table. Returns
## {fouls: [codes], potted: [ids], respot: [ids], hand: bool, ask: bool, winner: seat or -1, by: code}.
func settle() -> Dictionary:
	var j: Dictionary = JSON.parse_string(sim.rules_judge(ruleset, state, '{"kind":"push"}' if push else "null"))
	sim.commit_shot()
	push = false
	if j.has("error"):
		push_error("referee: " + str(j["error"]))
		return {"fouls": [], "potted": [], "respot": [], "hand": false, "ask": false, "winner": -1, "by": ""}
	_take(j["next"])
	for id in j["respot"]:
		sim.spot_ball(int(id))
	var out := {
		"fouls": j["fouls"].map(func(f): return f["code"]),
		"potted": j["pocketed"].map(func(b): return int(b)).filter(func(b): return b > 0),
		"respot": j["respot"],
		"hand": j["ballInHand"] != "none",
		"ask": j["decisionRequired"] != null,
		"winner": -1,
		"by": "",
	}
	if j["terminal"] != null:
		out["winner"] = int(j["terminal"]["winner"]) - 1
		out["by"] = j["terminal"]["reason"]
		score[out["winner"]] += 1
		breaker = 0 if solo else 1 - breaker
	if solo:
		fouls += 0 if out["fouls"].is_empty() else 1
		if j["terminal"] == null and shooter() == 1:   # nobody sits there: the player comes back
			visits += 1
			_take(state.replace('"shooter":2', '"shooter":1'))
	return out


## Answer to a push out: true = the pusher shoots again, false = I take the table.
func answer_push(pusher_shoots: bool) -> void:
	_take(sim.rules_decide(ruleset, state, 12, 1 if pusher_shoots else 2))


## The shooter took too long, a foul like any other: the other one gets the table, ball in hand,
## and the third in a row loses the rack. As settle() returns it.
func time_out() -> Dictionary:
	var seat := shooter()
	var row := [fouls_of(0), fouls_of(1)]
	var was := '"1":%d,"2":%d' % row
	row[seat] += 1
	push = false
	_take(state.replace('"shooter":%d' % (seat + 1), '"shooter":%d' % (2 - seat)).replace('"phase":"pushout"', '"phase":"play"') \
		.replace(was, '"1":%d,"2":%d' % row))
	var out := {"fouls": ["time"], "potted": [], "respot": [], "hand": true, "ask": false, "winner": -1, "by": ""}
	if row[seat] >= 3:
		out.merge({"winner": 1 - seat, "by": "three-consecutive-fouls"}, true)
		score[1 - seat] += 1
		breaker = 1 - breaker
	return out


## Rules and score as another device has them. false: that makes no sense, nothing is changed.
func take_over(m: Dictionary) -> bool:
	var v: Variant = JSON.parse_string(str(m.get("rules")))
	var s: Variant = m.get("score")
	if not (v is Dictionary and v.get("onTable") is Array and v.get("consecutiveFouls") is Dictionary and v.get("phase") is String \
			and v.get("shooter") in [1.0, 2.0] and s is Array and s.size() == 2 and s.all(func(x): return x is float or x is int)):
		return false
	push = false
	score = [int(s[0]), int(s[1])]
	breaker = 1 if m.get("breaker") in [1, 1.0] else 0
	state = str(m["rules"])
	view = v
	return true


func match_winner() -> int:
	if solo:   # rack after rack, until the player has had enough
		return -1
	for s in 2:
		if score[s] >= race:
			return s
	return -1


func _take(json: String) -> void:
	var v: Dictionary = JSON.parse_string(json)
	if v.has("error"):
		push_error("referee: " + str(v["error"]))
		return
	state = json
	view = v
