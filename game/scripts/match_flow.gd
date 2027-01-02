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
	"bad-break": "phá bi chưa đủ 4 bi chạm băng",
	"bad-kitchen-shot": "đánh bi nằm sau vạch đầu bàn",
	"kitchen-no-exit": "bi cái không ra khỏi vạch đầu bàn",
}
## "%s": who lost the rack by it.
const ENDS := {
	"nine-ball-pocketed": "Bi 9 vào lỗ hợp lệ",
	"ten-ball-pocketed": "Bi 10 vào lỗ hợp lệ",
	"eight-ball-pocketed": "Bi 8 vào lỗ hợp lệ",
	"eight-on-break": "Bi 8 vào ngay cú phá",
	"three-consecutive-fouls": "%s phạm ba lỗi liên tiếp",
	"nine-on-foul": "%s làm rơi bi 9 khi phạm lỗi",
	"eight-with-foul": "%s làm rơi bi 8 khi phạm lỗi",
	"early-eight": "%s đánh rơi bi 8 khi chưa hết bi của mình",
	"eight-wrong-pocket": "%s đánh bi 8 vào lỗ không gọi",
	"eight-off-table": "%s đánh bi 8 văng khỏi bàn",
	"eight-on-break-scratch": "%s phá vào bi 8 nhưng rơi bi cái",
	"too-slow": "%s hết giờ ba lần liên tiếp",
}
const GAMES := {
	"nine": {"name": "9 bi", "rules": "nineball-v2", "balls": 9},
	"den": {"name": "Đánh đền 3-6-9", "rules": "nineball-v2", "balls": 9},
	"ten": {"name": "10 bi", "rules": "tenball-v1", "balls": 10},
	"eight": {"name": "8 bi", "rules": "eightball-v2", "balls": 15},
}
## 8-ball as most people play it: lucky balls count, only the 8 has to go where it was meant to, the
## 8 on the break wins, and a break too soft is played again. No list of choices after a break.
const EIGHT := '{"schema":"task-config-v1","kind":"rules-variant","family":"eightball","config":{"call_shot":"eight_only",' \
	+ '"safety_call":false,"open_table_assignment":"any_legal_pot","eight_on_break":"win_unless_scratch",' \
	+ '"dry_break_consequence":"re_break","break_scratch_bih":"anywhere"}}'

var sim: PoolSim
var ruleset := "nineball-v2"
var game := "nine"          # of GAMES; "den": 9-ball for points (den_369.gd)
var called := {}            # {ball, pocket} for the coming shot, if it was called (call_picker.gd)
var nine := 3               # den: what the 9 is worth
var strict := false         # den: the 9 on a foul loses the rack
var lift := true            # den: a 3, 6 or 9 that went in by luck comes back up and pays nothing
var done := false           # this rack is over
var race := 5               # racks to win; den: points
var names := [Lang.t("Người chơi 1"), Lang.t("Người chơi 2")]
var cues := ["", ""]      # online: what each plays with (CueParts.CUES), for all to see
var ai := [0, 0]            # per seat: 0 a person, 1..5 the computer at that level
var score := [0, 0]
var breaker := 0            # seat 0 / 1; the break alternates
var _groups_told := false
var _late := [0, 0]         # 8-ball, which counts no fouls: how often each has let the clock run out in a row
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


## The game that was chosen (GameMenu, or the host of a room). Another device's word is not taken blindly.
func play_as(cfg: Dictionary) -> void:
	game = str(cfg.get("game", "nine")) if GAMES.has(str(cfg.get("game", "nine"))) else "nine"
	ruleset = GAMES[game]["rules"]
	race = clampi(int(cfg.get("race", 0)), 0, 100)
	nine = clampi(int(cfg.get("nine", 3)), 3, 4)
	strict = cfg.get("strict") == true
	lift = cfg.get("lift") == true


## Alone: where the fewest visits of this game are kept (GameSettings).
func record_key() -> String:
	return "solo/best_ten" if game == "ten" else "solo/best"


## How far it goes, in words.
func target() -> String:
	if game == "den":
		return Lang.t("Đánh đền tới %d điểm") % race + (Lang.t(", bi rùa nhặt lên") if lift else "")
	return ("" if game == "nine" else Lang.t(GAMES[game]["name"]) + ", ") + (Lang.t("Đua %d ván") if game == "nine" else Lang.t("đua %d ván")) % race


func balls() -> int:
	return GAMES[game]["balls"]


## What a shot has paid: "Minh +2", "" if nothing.
func paid(r: Dictionary) -> String:
	var got: Array = r.get("points", [0, 0])
	return ", ".join(range(2).filter(func(s): return got[s] > 0).map(func(s): return "%s +%d" % [names[s], got[s]]))


func start_rack() -> void:
	push = false
	done = false
	called = {}
	_late = [0, 0]
	_groups_told = false
	rack = score[0] + score[1] + 1
	visits = 1
	fouls = 0
	_take(sim.rules_start_with(EIGHT, breaker + 1) if game == "eight" else sim.rules_start(ruleset, breaker + 1))


## Everything a shot can change, and back to it (practice: "Đánh lại").
func keep() -> Dictionary:
	return {"state": state, "score": score.duplicate(), "breaker": breaker, "visits": visits, "fouls": fouls}


func put_back(was: Dictionary) -> void:
	push = false
	score = was["score"].duplicate()
	breaker = was["breaker"]
	visits = was["visits"]
	fouls = was["fouls"]
	called = {}
	_take(was["state"])


func shooter() -> int:
	return int(view.get("shooter", 1)) - 1


func on_table() -> Array:
	return view.get("onTable", [])


## The ball that must be hit first (0: there is a choice).
func on_ball() -> int:
	if game == "eight":
		return 8 if group_of(shooter()) != "" and _mine().is_empty() else 0
	return int(on_table().min()) if not on_table().is_empty() else 0


## One that may be hit first, to turn the cue to.
func aim_ball() -> int:
	return on_ball() if on_ball() > 0 or _mine().is_empty() else int(_mine()[0])


## 8-ball: "solids", "stripes", or "" while that is open.
func group_of(seat: int) -> String:
	var g: Variant = view.get("groups")
	return str(g.get(str(seat + 1), "")) if g is Dictionary else ""


## 8-ball: who has which balls, said once when it has just been settled; else "".
func new_groups() -> String:
	if _groups_told or group_of(0) == "":
		return ""
	_groups_told = true
	return ", ".join(range(2).map(func(s): return "%s: %s" % [names[s], Lang.t("bi trơn") if group_of(s) == "solids" else Lang.t("bi sọc")]))


## 8-ball: the balls of whoever shoots that are still up. While it is open, all but the 8.
func _mine() -> Array:
	var group := group_of(shooter())
	return on_table().filter(func(b): return b != 8 and (group == "" or (b < 8) == (group == "solids")))


## 8-ball: may the 8 be potted now?
func _on_eight() -> bool:
	if group_of(shooter()) != "":
		return _mine().is_empty()
	return not is_break() and (on_table().all(func(b): return b >= 8) or on_table().all(func(b): return b <= 8))


## A shot that can be called: every one in 10-ball, the 8 in 8-ball, the balls that pay in 3-6-9.
func may_call() -> bool:
	return not is_break() and not push and asked() == "" and (game == "ten" or (game == "eight" and _on_eight()) or (game == "den" and lift))


## The balls a call can be for, the likeliest first.
func callable_balls() -> Array:
	var up := on_table().map(func(b): return int(b))
	if game == "eight":
		return [8]
	if game == "den":
		up = up.filter(func(b): return Den369.worth(b, nine) > 0)
	up.sort()
	return up


## 3-6-9: which of the balls that pay went in by luck. Meant was what was called, and the lowest
## ball when it went straight in. On the break, on a push out and on a foul nothing is lifted.
func _lucky(j: Dictionary, breaking: bool, pushed: bool) -> Array:
	if game != "den" or not lift or breaking or pushed or j.has("error") or not j["fouls"].is_empty():
		return []
	var c := called
	return j["pocketed"].map(func(b): return int(b)).filter(func(b):
		if Den369.worth(b, nine) == 0:
			return false
		if c.get("ball", 0) == b:
			return sim.pocket_of(b) != c["pocket"]
		return sim.obvious_pocket(b) < 0)


## The rack goes on with `back` up again, for seat `next`.
func _lift(back: Array, next: int) -> void:
	for id: int in back:
		sim.spot_ball(id)
	var up := on_table().map(func(b): return int(b)) + back.filter(func(b): return not on_table().has(float(b)))
	up.sort()
	_take('{"phase":"play","shooter":%d,"breaker":%d,"onTable":[%s],"consecutiveFouls":{"1":%d,"2":%d},"pendingDecision":null,"foulContext":null,"result":null}' % [
		next + 1, int(view["breaker"]), ",".join(up.map(func(b): return str(b))), fouls_of(0), fouls_of(1)])


## What the rules hear about the shot just played. What went in plainly was meant to.
func _call() -> String:
	if push:
		return '{"kind":"push"}'
	if not may_call() or game == "den":     # (9-ball knows no calls: _lucky)
		return "null"
	var c := called
	if c.is_empty():
		var ball := 8 if game == "eight" else on_ball()
		c = {"ball": ball, "pocket": sim.obvious_pocket(ball)}
	if c["pocket"] < 0:
		return "null" if game == "eight" else '{"kind":"none"}'
	return '{"kind":"call","ball":%d,"pocket":%d}' % [c["ball"], c["pocket"]]


## What the other side has to decide: "pushout_response", "wrongful_pot" (10-ball: something went in
## that was not called), or "".
func asked() -> String:
	var p: Variant = view.get("pendingDecision")
	return str(p.get("kind")) if p is Dictionary else ""


## What the computer needs to know about the rules (PoolSim.ai_start).
func goal() -> Dictionary:
	if game == "eight":
		var may := _on_eight()
		return {"first": _mine() + ([8] if may else []), "keep": _mine(), "money": 8, "money_on": may, "rotation": false, "called": true}
	if game == "ten":
		return {"first": [on_ball()], "keep": [on_ball()], "money": 10, "money_on": on_ball() == 10, "rotation": true, "called": true}
	return {"first": [on_ball()], "keep": on_table(), "money": 9, "money_on": true, "rotation": true, "called": game == "den" and lift}


func can_push() -> bool:
	return not solo and view.get("phase", "") == "pushout" and view.get("pendingDecision") == null


func is_break() -> bool:
	return view.get("phase", "") == "break"


func fouls_of(seat: int) -> int:
	return int(view.get("consecutiveFouls", {}).get(str(seat + 1), 0))


## Judge the shot just played and commit it to the table. Returns
## {fouls: [codes], potted: [ids], lifted: [ids, 3-6-9: potted by luck and back up], respot: [ids], hand: bool, ask: bool, winner: seat or -1, by: code}.
func settle() -> Dictionary:
	var seat := shooter()
	var breaking := is_break()
	var pushed := push
	var j: Dictionary = JSON.parse_string(sim.rules_judge(ruleset, state, _call()))
	var lifted := _lucky(j, breaking, pushed)
	sim.commit_shot()
	push = false
	called = {}
	_late[seat] = 0
	if j.has("error"):
		push_error("referee: " + str(j["error"]))
		return {"fouls": [], "potted": [], "respot": [], "hand": false, "ask": false, "winner": -1, "by": ""}
	_take(j["next"])
	for id in j["respot"]:
		sim.spot_ball(int(id))
	if asked() == "break_foul":   # nobody would turn down ball in hand
		if not on_table().any(func(b): return b == 8):   # it flew off
			sim.spot_ball(8)
		_take(sim.rules_decide(ruleset, state, 4, 2))
	var out := {
		"fouls": j["fouls"].map(func(f): return f["code"]),
		"potted": j["pocketed"].map(func(b): return int(b)).filter(func(b): return b > 0),
		"respot": j["respot"],
		"hand": j["ballInHand"] != "none",
		"ask": asked() != "",
		"winner": -1,
		"by": "",
		"uncalled": solo and asked() == "wrongful_pot",
	}
	if j["terminal"] != null:
		out["winner"] = int(j["terminal"]["winner"]) - 1
		out["by"] = j["terminal"]["reason"]
	out["lifted"] = lifted
	if not lifted.is_empty():
		out["potted"] = out["potted"].filter(func(b): return not b in lifted)
		if out["winner"] < 0 or 9 in lifted:    # (else the rack is won anyway)
			_lift(lifted, seat if not out["potted"].is_empty() else 1 - seat)
			out.merge({"winner": -1, "by": "", "respot": lifted}, true)
	if game == "den":
		Den369.settle(out, seat, breaking, pushed, nine, strict)
	_count(out)
	if solo:
		fouls += 0 if out["fouls"].is_empty() else 1
		if out["uncalled"]:   # 10-ball: there is nobody to choose, so it costs a visit
			out["ask"] = false
			visits += 1
			answer_push(true)
		if j["terminal"] == null and shooter() == 1:   # nobody sits there: the player comes back
			visits += 1
			_take(state.replace('"shooter":2', '"shooter":1'))
	return out


func _count(r: Dictionary) -> void:
	if game == "den":
		for s in 2:
			score[s] += r["points"][s]
	elif r["winner"] >= 0:
		score[r["winner"]] += 1
	if r["winner"] >= 0:
		done = true
		breaker = 0 if solo else 1 - breaker


## Answer to a push out, or to a ball that was not called: true = the shooter goes on, false = I take the table.
func answer_push(pusher_shoots: bool) -> void:
	_take(sim.rules_decide(ruleset, state, 13 if asked() == "wrongful_pot" else 12, 1 if pusher_shoots else 2))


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
	_late[seat] += 1
	if game == "eight" and _late[seat] >= 3:
		out.merge({"winner": 1 - seat, "by": "too-slow"}, true)
	if game == "den":
		Den369.settle(out, seat, false, false, nine, strict)
	_count(out)
	return out


## Rules and score as another device has them. false: that makes no sense, nothing is changed.
func take_over(m: Dictionary) -> bool:
	var v: Variant = JSON.parse_string(str(m.get("rules")))
	var s: Variant = m.get("score")
	if not (v is Dictionary and v.get("onTable") is Array and (game == "eight" or v.get("consecutiveFouls") is Dictionary) and v.get("phase") is String \
			and v.get("shooter") in [1.0, 2.0] and s is Array and s.size() == 2 and s.all(func(x): return x is float or x is int)):
		return false
	push = false
	done = m.get("r") is Dictionary and m["r"].get("winner") in [0, 1, 0.0, 1.0]
	score = [int(s[0]), int(s[1])]
	breaker = 1 if m.get("breaker") in [1, 1.0] else 0
	state = str(m["rules"])
	view = v
	return true


func match_winner() -> int:
	if solo:   # rack after rack, until the player has had enough
		return -1
	if game == "den":   # the rack is played to its end; level: one more
		return -1 if not done or maxi(score[0], score[1]) < race or score[0] == score[1] else int(score[1] > score[0])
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
