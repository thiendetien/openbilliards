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


func _init(p_sim: PoolSim) -> void:
	sim = p_sim


func start_rack() -> void:
	push = false
	_take(sim.rules_start(ruleset, breaker + 1))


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
	return view.get("phase", "") == "pushout" and view.get("pendingDecision") == null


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
		breaker = 1 - breaker
	return out


## Answer to a push out: true = the pusher shoots again, false = I take the table.
func answer_push(pusher_shoots: bool) -> void:
	_take(sim.rules_decide(ruleset, state, 12, 1 if pusher_shoots else 2))


func match_winner() -> int:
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
