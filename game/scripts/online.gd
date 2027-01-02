# Copyright (c) 2026 Bida Sim fork authors.
#
# online.gd — a match with a friend, each on their own device. One opens a room, the other
# types its five digits. Only strokes travel: both kernels play them from the same numbers
# (crates/pool-godot/src/wire.rs), so both see the same balls run.
#
# Whoever shoots is also the referee of that shot, on their own device, and says afterwards how
# the table stands ("state"). The other side takes that over, so the two can never drift
# apart. `n` counts these states: after a break in the line the higher one is right.
# Friends trust each other: a game for points would need a referee nobody can tamper with.
#
# A room is for whoever has its code, or open: then it is a table in a hall that everybody sees (lobby.gd).
# Strangers do not trust each other: there each side works out the other's shot for itself, balls and
# rules, and the match stops where the two do not agree (_honest). So nobody may strike before the
# other has all that went before ("got"). It does not notice a program that aims for its player,
# nor a host who sets up a rack to their liking.
#
# A ranked match (relay/rank.mjs) is between strangers too. The relay finds the other one, sets the rules, hears the
# score from both sides and says at the end what the match was worth ({"t":"rank"}); who leaves has lost.
#
#   open   (to the relay) put my room in a hall, at this table; it answers `table`: which it is
#   score  (to the relay) how the two stand, for those who look on from the hall
#   hello  who I am, what I play with; the host also says which game it is
#   with   I have taken another of my cues
#   aim    the shooter's cue as it moves, to look at only: rounded, and only when it has changed
#   shot   the stroke, and the table it starts from if that is not the one of the last state.
#          `again`: said once more after a break in the line, for whoever has missed it
#   ext    my time was up: I take more of it
#   state  the rules, the score and the table, and what has just happened (`r`)
#   got    I have your state `n` (open rooms)
#   ready  on to the next rack
#   here   nothing to say, but still here
#   bye    I am leaving
#   dispute (to the relay) ranked: the two do not come to the same result
class_name Online
extends Node

const VERSION := 15            # of these messages: both sides must have the same
const RELAY := "wss://bida-relay.bidasim9.workers.dev"   # relay/README.md; `-- --relay=ws://…` for another
const GIVE_UP := 60.0          # a player who is cut off has this long to come back [s]
const REDIAL := 2.5
const LIST_EVERY := 300.0      # my table is told of again [s] (the relay forgets it after 15 min)
const HERE_EVERY := 5.0        # never quiet for longer than this [s]
const SILENT := 14.0           # the friend has been: gone, though the relay may not know it yet
const AIM_EVERY := 0.2         # (these are most of what a match sends)
const AIM_SLOW := 0.6          # on a bad line, so that strokes do not queue behind them
const SLOW := 600              # a bad line: there and back [ms]
# The clock is the World Nineball Tour's (Shot Clock Rules, July 2024): 30 s, 60 s for the first
# stroke after the break or after a push-out, one extension of 30 s for each player in a rack, and a
# standard foul when it runs out. Only that here the extension is taken by itself.
# Nobody plays online without a clock.
const CLOCKS := [[30, "30 giây"], [60, "60 giây"], [120, "120 giây"]]
const EXTS := [[1, "1 lần"], [2, "2 lần"], [0, "Không"]]
# The plain hall: nothing to set but where one plays, and whoever sits down first says that.
const PLAIN := {"race": 3, "secs": 30, "exts": 1}
const PLAIN_PLACES := ["club", "street"]      # ClothPicker.HALLS; unless the relay says others (switches.gd)
const FIRST := 60.0
const MORE := 30.0
# With a clock for the strokes nothing else waits for ever either:
const CHOOSE := 15.0           # who shoots after a push-out; then the one who pushed does [s]
const NEXT := 20.0             # until the next rack begins by itself [s]
# Nobody keeps a table, or the other player, by not being there:
const READY := 20.0            # to say that one is, when somebody has sat down; else one is out [s]
const GRACE := 4.0             # ... and so much later the other one acts, if that has not happened by itself [s]
const AGAIN := 60.0            # to ask for another match after one with a stranger [s]
const DOZED := 3               # strokes in a row that ran out of time: the match is lost
const ASLEEP := 30.0           # a stroke at most, for a player whose clock ran out the last time [s]

enum Phase { OFF, ROOM, PLAY, SEEK }

var main: Node3D
var phase := Phase.OFF
var friend := ""
var open := false              # this room is, or was, for everybody
var stranger := ""             # there: who the other one is (Lobby.me)
var ranked := false            # this match counts
var points := [-1, -1]         # ... and how the two stand, by seat; -1: no tier yet
var _rules := {}               # ... and what it is played by
var _found := false            # a new one: I have waited for it. Else I come back to one under way
var _late := false             # ... and have to take the others word for where it stands
var friend_cue := CueParts.PLAIN
var friend_racks := 0          # won with it, by their own word
var place := ""                # the hall this match is played in, the same for both: the one of whoever has the first seat
var cloth := ""                # ... and the cloth
var _with := ""                # the cue I have said I play with
var link := NetLink.new()
var _hall := "plain"           # where my open room is to be ...
var _table := 0                # ... and at which table; 0: any
var _told := []                # the score, as the hall knows it
var _path := ""
var _seat := 0
var _code := ""
var _key := ""
var _secs := 0                 # for each shot; 0: no clock
var _left := 0.0               # of it, for whoever is shooting (or has to choose)
var _asleep := [false, false]  # their clock ran out the last time
var _exts := 1                 # extensions in a rack
var _ext := [0, 0]             # still to be had, by seat
var _pushed := false           # ... or, in 10-ball, has potted what was not called
var _pusher := -1              # who has pushed out and waits for the answer
var _taken_over := false       # the table after that push-out
var _n := 0
var _stage := "turn"           # turn | push: the other one decides who shoots | over: the rack
var _acked := 0                # the last state the other side is known to have
var _checked := -1             # the state whose shot I have seen from its beginning, by my own reckoning
var _shot := {}                # ... and that shot
var _in_hand := false          # the cue ball may be put somewhere else now
var _last := {}                # the state as I last told it
var _queue: Array[Dictionary] = []   # their strokes and states, until the balls here have come to rest
var _ready := [false, false]
var _met := {}                 # two are in the room and have not both said that they are ready: what the other one's hello said
var _agreed := [false, false]  # who has, by seat
var _waited := 0.0             # since then, or since the match was over [s]
var _shown := []               # what the page says of it
var _put_out := []             # those I did not want at this table, by name
var _clearing := 0.0           # they are on their way out; my table is open again at the latest in [s]
var _dozes := [0, 0]           # strokes in a row that ran out of time, by seat
static var shunned := []       # hosts who did not want me or were not there: "Chơi ngay" goes past them
var _here := false             # the friend is on the line
var _apart := 0.0              # one of us has been away this long [s]
var _quiet := 0.0              # since the friend was last heard [s]
var _said := 0.0               # since I last said something [s]
var _redial := 0.0
var _listed := 0.0             # since my room was put on the list [s]
var _owe := false              # back on the line: say where I am
var _aim := {}
var _seen := false             # the friend's cue, in this turn
var _aim_sent := []
var _struck := {}              # my last stroke, as I told it
var _aim_at := 0.0


func _init(p_main: Node3D) -> void:
	main = p_main


func playing() -> bool:
	return phase == Phase.PLAY


static func relay() -> String:
	for a in OS.get_cmdline_user_args():
		if a.trim_prefix("--").begins_with("relay="):
			return a.get_slice("=", 1).trim_suffix("/")
	return RELAY


# ---- the room -------------------------------------------------------------------
## `hall`: for everybody, at table `n` there if it is free.
## `again`: the same table once more, for the next one.
func host(hall := "", n := 0, again := false) -> void:
	if not again:
		_put_out = []
		if _too_old():
			return
	ranked = false
	open = hall != ""
	_hall = hall
	_table = n
	_told = []
	_enter("/new/plain" if hall == "plain" else "/new")


func join(code: String) -> void:
	if _too_old():
		return
	ranked = false
	open = false               # (the relay says)
	_enter("/join/" + code)


## Looks for somebody to play a ranked match with.
func seek() -> void:
	if Switches.too_old() or not Switches.rank_open():
		main.menu.rank(_refused({"why": "old" if Switches.too_old() else "closed"}))
		return
	ranked = true
	_found = false
	_key = ""
	_hall = ""
	phase = Phase.SEEK
	link.dial("%s/rank/%d" % [relay(), VERSION], "", main.menu.account.badge())
	main.menu.seeking(0)


func _too_old() -> bool:
	if Switches.too_old():
		main.menu.friends(_refused({"why": "old"}))
	return Switches.too_old()


func _enter(path: String, key := "") -> void:
	phase = Phase.ROOM
	_met = {}
	_clearing = 0.0
	_path = path
	_seat = 0
	_late = false
	_key = key
	_here = false
	_apart = 0.0
	link.dial(relay() + path, key, main.menu.account.badge())
	if ranked:
		main.menu.found()
	else:
		main.menu.dialling()


## Out of the room, whatever is going on. Safe at any time.
func leave() -> void:
	if phase != Phase.OFF:
		_say({"t": "bye"})
	_end()


func _end() -> void:
	phase = Phase.OFF
	link.hang_up()
	_queue.clear()
	_owe = false
	_met = {}
	_clearing = 0.0


## It is over before it began: back to the screen with the codes. Or in the middle of a match.
func _stop(why: String) -> void:
	var was := phase
	_end()
	if ranked:
		main.ranked_off(why)
	elif was == Phase.ROOM:
		main.menu.friends(why)
	elif was == Phase.PLAY:
		main.online_over(why)


func _say(what: Dictionary) -> void:
	_said = 0.0
	link.send(what)


## What is played at my table and where, for everybody who comes to it.
func table_rules() -> Dictionary:
	var plain := open and _hall == "plain"
	var game := GameMenu.chosen_game()
	if plain:
		game.merge({"game": "nine", "race": PLAIN["race"]}, true)
	return {"game": game, "secs": PLAIN["secs"] if plain else wanted_secs(), "exts": PLAIN["exts"] if plain else int(GameSettings.read("online/exts")),
		"place": plain_place() if plain else GameSettings.read("table/hall") as String}


func _told_rules() -> String:
	var r := table_rules()
	return TableHall.rules({"game": r["game"]["game"], "race": r["game"]["race"], "secs": r["secs"], "place": r["place"]})


static func plain_place() -> String:
	var at: String = GameSettings.read("online/place")
	return at if at in Switches.places() else Switches.places()[0]


## My table, for the hall.
func _advertise() -> void:
	_listed = 0.0
	var mine := table_rules()
	var game: Dictionary = mine["game"]
	_say({"t": "open", "v": VERSION, "id": Lobby.me(), "name": GameSettings.read("match/name1"), "game": game["game"], "race": game["race"], "secs": mine["secs"], "place": mine["place"], "hall": _hall, "table": _table})


## `again`: said once more, to a friend who was cut off before they had heard it.
func _hello(again := false) -> void:
	_with = CueParts.chosen()
	_say({"t": "hello", "again": again, "n": _n if phase == Phase.PLAY else 0, "v": VERSION, "id": Lobby.me() if open else "", "kernel": main.sim.kernel_version(), "name": GameSettings.read("match/name1"),
		"cue": _with, "racks": CueLog.of(_with).get("racks", 0), "cloth": ClothPicker.COLORS[ClothPicker.load_choice()][0]}.merged(table_rules()))


func _meet(m: Dictionary) -> void:
	if _num(m, "v") != VERSION or str(m.get("kernel")) != main.sim.kernel_version():
		if ranked:
			_say({"t": "dispute"})
			return
		_stop(Lang.t("Hai máy khác phiên bản game, cập nhật cả hai rồi thử lại"))
		return
	friend = _name(m.get("name"))
	stranger = str(m.get("id")).left(32) if open else ""
	if open:
		friend = Lobby.shown(friend)
		if Lobby.blocked(stranger) and not ranked:
			_say({"t": "bye"})
			if _seat == 0:
				host(_hall, _table, true)     # another room, without them
			else:
				_stop(Lang.t("Bạn đã chặn người trong phòng này"))
			return
		if _seat == 0 and not ranked and friend in _put_out:
			_show_out()
			return
	friend_cue = _cue(m.get("cue"))
	friend_racks = clampi(int(_num(m, "racks")), 0, 99999)
	if ranked or m.get("again") == true or _num(m, "n") > 0.0:     # (they are in the match already)
		_begin(m)
		return
	_met = m
	_agreed = [false, false]
	_waited = 0.0
	_shown = []
	var r := _terms(m)
	main.menu.duel(friend, TableHall.rules({"game": r["game"]["game"], "race": r["game"]["race"], "secs": r["secs"], "place": r["place"]}), _seat == 0)
	_show_ready()


# ---- is everybody there ------------------------------------------------------------
func agree() -> void:
	if phase == Phase.ROOM and not _met.is_empty() and not _agreed[_seat] and link.state == NetLink.UP:
		_agreed[_seat] = true
		_say({"t": "agree"})
		_both()


func _both() -> void:
	if _agreed[0] and _agreed[1]:
		_begin(_met)
	else:
		_show_ready()


func _show_ready() -> void:
	var now := [_agreed[_seat], _agreed[1 - _seat], maxi(ceili(READY - _waited), 0)]
	if now != _shown:
		_shown = now
		main.menu.duel_told(now[0], now[1], now[2])


func _wait_ready(delta: float) -> void:
	_waited += delta
	if not _agreed[_seat] and _waited > READY:
		_say({"t": "bye"})
		_stop(Lang.t("Bạn không bấm Sẵn sàng nên đã rời bàn"))
	elif _waited > READY + GRACE:
		if _seat == 0:
			_show_out(false)
		else:
			shunned.append(stranger)
			_say({"t": "bye"})
			_stop(Lang.t("Chủ bàn không có ở đó, thử bàn khác nhé"))
	else:
		_show_ready()


## The host does not want to play this one. Only before the match.
func put_out() -> void:
	if phase == Phase.ROOM and _seat == 0 and not _met.is_empty():
		_put_out.append(friend)
		_show_out()


## `on_purpose`: else they were not there. Their game leaves by itself, and then my table is free for the next.
func _show_out(on_purpose := true) -> void:
	_met = {}
	_say({"t": "out", "on_purpose": on_purpose})
	if not open:
		_stop(Lang.t("%s đã rời phòng") % friend)
		return
	_clearing = 2.0
	main.menu.dialling()


## What is played, by the word of whoever sat down first.
func _terms(m: Dictionary) -> Dictionary:
	var mine := table_rules()
	var rules: Dictionary = {"game": {"game": "nine", "race": _rules.get("race")}}.merged(_rules) if ranked else m if _seat == 1 else mine
	var g: Dictionary = rules["game"] if rules.get("game") is Dictionary else {}
	var out := {"game": {"game": str(g.get("game")) if MatchFlow.GAMES.has(g.get("game")) else "nine", "race": clampi(int(_num(g, "race")), 1, 100), "nine": int(_num(g, "nine")), "strict": g.get("strict") == true, "lift": g.get("lift") == true},
		"secs": int(_num(rules, "secs")), "exts": clampi(int(_num(rules, "exts")), 0, 5), "place": mine["place"], "cloth": ClothPicker.COLORS[ClothPicker.load_choice()][0]}
	if not CLOCKS.any(func(c): return c[0] == out["secs"]):
		out["secs"] = PLAIN["secs"]
	if _seat == 1:             # whoever came second plays by what the first has chosen
		if m.get("place") is String and m["place"] in ClothPicker.HALLS:
			out["place"] = m["place"]
		if m.get("cloth") is String and ClothPicker.COLORS.any(func(c): return c[0] == m["cloth"]):
			out["cloth"] = m["cloth"]
	return out


func _begin(m: Dictionary) -> void:
	_met = {}
	var mine := _name(GameSettings.read("match/name1"))
	if friend == mine:   # (both never chose one)
		friend = Lang.t("Đối thủ")
	_late = ranked and not _found and _num(m, "n") > 0.0
	var r := _terms(m)
	_secs = r["secs"]
	_exts = r["exts"]
	place = r["place"]
	cloth = r["cloth"]
	_dozes = [0, 0]
	_waited = 0.0
	_n = 0
	_acked = 0
	_checked = -1
	_stage = "turn"
	_ready = [false, false]
	_asleep = [false, false]
	_queue.clear()
	_last = {}
	_struck = {}
	_owe = false
	phase = Phase.PLAY
	main.start_online([mine, friend] if _seat == 0 else [friend, mine], r["game"], 1 - _seat)
	if _seat == 0 and not _late:
		main.flow.breaker = randi() % 2
		_deal()


# ---- what comes in -----------------------------------------------------------------
func _heard(m: Dictionary) -> void:
	var t := str(m.get("t", ""))
	if not t in ["room", "peer", "no", "table", "wait", "match", "rank"]:   # the friend's own words
		_quiet = 0.0
		_here = true
	match t:
		"wait":
			if phase == Phase.SEEK:
				_found = true
				main.menu.seeking(int(_num(m, "n")))
		"match":
			if phase == Phase.SEEK:
				open = true
				_code = str(m.get("code")).left(8)
				_enter("/join/" + _code, str(m.get("key")).left(64))
		"rank":
			if ranked and phase in [Phase.ROOM, Phase.PLAY]:
				_worth(m)
		"room":
			_seat = 1 if _num(m, "seat") == 1.0 else 0
			_code = str(m.get("code")).left(8)
			_key = str(m.get("key")).left(64)
			if ranked:
				_rules = m["rank"] if m.get("rank") is Dictionary else {}
				var p: Variant = _rules.get("points")
				points = [int(p[0]), int(p[1])] if p is Array and p.size() == 2 else [-1, -1]
				_told = []
			elif _seat == 1:
				open = m.get("open") == true
			_joined(m.get("peer") == true)
			if phase == Phase.ROOM and not _here and not ranked:
				main.menu.room(_code, _seat == 1, _hall if open else "")
				if open and _seat == 0:
					_advertise()
		"table":
			if open and _seat == 0 and m.get("hall") in TableHall.NAMES:
				_table = int(_num(m, "n"))
				_hall = m["hall"]
				if phase == Phase.ROOM and _table < 1:
					_stop(Lang.t("Sảnh này vừa hết bàn, thử lại sau ít phút"))
				elif phase == Phase.ROOM and not _here:
					main.menu.room(_code, false, _hall, _table, _told_rules())
		"peer":
			if open and _seat == 0 and phase == Phase.ROOM and m.get("on") != true and not ranked:   # came and went: nobody else can sit there now
				host(_hall, _table, true)
				return
			if phase == Phase.ROOM and m.get("on") != true and not _met.is_empty():      # (a friend, or my host: they may be back)
				_met = {}
				main.menu.room(_code, _seat == 1)
			_joined(m.get("on") == true)
		"no":
			if ranked:
				_stop(_refused(m) if phase == Phase.SEEK else Lang.t("Trận đó đã kết thúc rồi"))
				return
			if _key != "":   # I was in it
				_stop(Lang.t("Phòng đã đóng vì không còn ai trong đó"))
				return
			if str(m.get("why")) in ["barred", "shut"]:
				_stop(_refused(m))
				return
			_stop({"pack": Lang.t("Tạo phòng thì cần gói %s") % Packs.name_of("table"), "sign-in": Lang.t("Cần đăng nhập lại để chơi online"), "day": Lang.t("Hôm nay hết lượt Online miễn phí rồi, mai chơi tiếp nhé"),
				"no-room": Lang.t("Không có phòng này, xem lại mã"), "full": Lang.t("Phòng này đủ hai người rồi")}.get(str(m.get("why")), Lang.t("Không vào được phòng")))
		"hello":
			if phase == Phase.ROOM:
				_meet(m)
			elif m.get("again") != true:   # cut off before they heard mine: they are still at the door
				_hello(true)
				_owe = true
		"bye":
			if phase == Phase.PLAY and not ranked:   # (else the room stays open for the next one)
				_stop(_walked_out(Lang.t("%s đã rời phòng")))
			elif phase == Phase.ROOM and not ranked and not _met.is_empty() and not (open and _seat == 0):      # (there "peer" is next)
				_stop(Lang.t("%s đã rời phòng") % friend)
		"agree":
			if phase == Phase.ROOM and not _met.is_empty():
				_agreed[1 - _seat] = true
				_both()
		"out":
			if phase == Phase.ROOM and _seat == 1 and not ranked:
				if stranger != "":
					shunned.append(stranger)
				_stop(Lang.t("Chủ bàn muốn đánh với người khác, thử bàn khác nhé") if m.get("on_purpose") == true else Lang.t("Bạn không bấm Sẵn sàng nên đã rời bàn"))
		"with":
			friend_cue = _cue(m.get("cue"))
			if phase == Phase.PLAY:
				main.cue_changed()
		"aim":
			if phase == Phase.PLAY:
				_left = _num(m, "l")
				_see(m.get("d"))
		"ext":
			if playing() and main.flow.shooter() != _seat and _ext[1 - _seat] > 0:
				_extend(1 - _seat)
				_left = _num(m, "l")
		"shot":
			_wait(m)
		"got":
			_acked = maxi(_acked, int(_num(m, "n")))
		"state":
			if open:
				_say({"t": "got", "n": int(_num(m, "n"))})
			if phase == Phase.PLAY and m.get("ready") == true and _num(m, "n") >= _n:
				_ready[1 - _seat] = true
			_wait(m)
		"ready":
			if phase == Phase.PLAY and _num(m, "n") >= _n:
				_ready[1 - _seat] = true


func _wait(m: Dictionary) -> void:
	if phase == Phase.PLAY and _queue.size() < 64:
		_queue.append(m)


func _joined(here: bool) -> void:
	_here = here
	_quiet = 0.0
	if not here:
		return
	if phase == Phase.ROOM:
		_hello()
	else:
		_owe = true
		if main.state == main.State.PLAYBACK and _num(_struck, "n") == _n:   # they may have missed it
			_say(_struck.merged({"again": true}))


## Why I may not play online now.
func _refused(m: Dictionary) -> String:
	match str(m.get("why")):
		"sign-in": return Lang.t("Cần đăng nhập lại để chơi online")
		"name": return Lang.t("Cần chọn tên trước đã")
		"day": return Lang.t("Hôm nay hết lượt Online miễn phí rồi, mai chơi tiếp nhé")
		"locked":
			var wait := maxf(_num(m, "until") / 1000.0 - Time.get_unix_time_from_system(), 60.0)
			return Lang.t("Bạn bỏ trận nhiều quá, chờ %d phút nữa nhé") % ceili(wait / 60.0)
		"barred":
			var days := ceili((_num(m, "until") / 1000.0 - Time.get_unix_time_from_system()) / 86400.0)
			return Lang.t("Tài khoản này bị khóa chơi online, còn %d ngày") % clampi(days, 1, 3650)
		"old": return Lang.t("Có bản mới, cập nhật game rồi mới chơi online được")
		"shut": return Lang.t("Online đang bảo trì, lát nữa quay lại nhé")
		"closed" when Switches.shut(): return Lang.t("Online đang bảo trì, lát nữa quay lại nhé")
		"closed": return Lang.t("Rank đang đóng. %s, giờ Việt Nam") % Switches.rank_hours() if Switches.rank_hours() != "" else Lang.t("Rank chưa mở")
		"busy": return Lang.t("Tài khoản này đang tìm trận ở máy khác")
	return Lang.t("Không vào được phòng")


## The relay has spoken: what the match was worth, and why it ended.
func _worth(m: Dictionary) -> void:
	var r := Rank.clean(m)
	var old := main.menu.account.ranked() as Dictionary
	var won: Variant = m.get("won")
	if m.has("points"):
		r["games"] = maxi(old.get("games", 0), 0) + int(won is bool)
		r["wins"] = maxi(old.get("wins", 0), 0) + int(won is bool and won)
		r["limit"] = old.get("limit", 0)
		main.menu.account.heard_rank(r)
	var left: bool = won is bool and won and str(m.get("why")) == "left" and phase == Phase.PLAY and _n > 0
	if left:
		main.earnings.walk_over()
	_end()
	main.ranked_over({"why": str(m.get("why")), "won": won if won is bool else null, "before": int(_num(m, "before")), "rank": r if m.has("points") else old}, left)


# ---- the match -----------------------------------------------------------------
func _process(delta: float) -> void:
	for m in link.poll(delta):
		_heard(m)
	if phase == Phase.OFF:
		return
	if phase == Phase.SEEK:
		if link.state == NetLink.DOWN:
			_stop(Lang.t("Chưa vào được hàng chờ. Kiểm tra mạng, hoặc máy chủ đang nâng cấp, chờ chút rồi thử lại."))
		return
	_hold_the_line(minf(delta, 1.0))
	if phase == Phase.ROOM and _clearing > 0.0:
		_clearing -= delta
		if _clearing <= 0.0:
			host(_hall, _table, true)
			return
	if phase == Phase.ROOM and not _met.is_empty():
		_wait_ready(minf(delta, 1.0))
		return
	_listed += delta
	if open and (_seat == 0 or ranked) and link.state == NetLink.UP:
		if _listed > LIST_EVERY and not ranked:
			_advertise()
		elif phase == Phase.PLAY and main.flow.score != _told:
			_told = main.flow.score.duplicate()
			_say({"t": "score", "s": _told})
	if phase != Phase.PLAY:
		return
	if _dozes[_seat] >= DOZED:
		_say({"t": "bye"})
		_stop(Lang.t("Bạn để hết giờ %d cú liền nên bị xử thua") % DOZED)
		return
	_waited = _waited + delta if open and not ranked and _stage == "over" and main.flow.match_winner() >= 0 else 0.0
	if _waited > AGAIN:
		_say({"t": "bye"})
		_stop(Lang.t("Hết giờ chờ đấu lại"))
		return
	var state: int = main.state
	if state != main.State.PLAYBACK:
		if _owe and _queue.is_empty() and link.state == NetLink.UP and not _last.is_empty():
			_owe = false
			if not _struck.is_empty() and _num(_struck, "n") == _n - 1:   # let them see what led to it
				_say(_struck.merged({"again": true}))
			_say(_last.merged({"ready": _ready[_seat]}, true))
		elif not _queue.is_empty():
			var m: Dictionary = _queue.pop_front()
			var n := int(_num(m, "n"))
			if m["t"] == "state" and n > _n:
				if open and not _late and not _honest(m):
					if _disputed():
						return
					_stop(Lang.t("Hai máy tính ra kết quả khác nhau nên trận đấu dừng lại"))
					return
				_take(m)
				_late = false
			elif m["t"] == "shot" and n == _n and state == main.State.AI:
				if not m.has("table"):
					m["table"] = _last.get("table")
				if open:
					if not _fair_start(str(m["table"])):
						if _disputed():
							return
						_stop(Lang.t("Hai máy tính ra kết quả khác nhau nên trận đấu dừng lại"))
						return
					_checked = _n
					_shot = m
				main.friend_shoots(m)
			elif m["t"] == "shot" and m.get("again") != true:   # from another table than the one here
				_owe = true
	if phase == Phase.PLAY:
		if _seat == 0 and _stage == "over" and _ready[0] and _ready[1]:
			if main.flow.match_winner() >= 0:
				main.flow.score = [0, 0]
			_deal()
		_run_clock(delta)
		if my_turn():
			_show_aim(delta)
		elif main.state == main.State.AI:
			_follow_aim(delta)


## Ranked: the relay decides what becomes of it, and says so.
func _disputed() -> bool:
	if ranked:
		_say({"t": "dispute"})
		_queue.clear()
	return ranked


func _hold_the_line(delta: float) -> void:
	_said += delta
	if link.state == NetLink.UP and phase == Phase.PLAY:
		if _said > HERE_EVERY:
			_say({"t": "here"})
		_quiet += delta
		if _quiet > SILENT:
			_here = false
	if link.state == NetLink.UP and (_here or (phase == Phase.ROOM and _seat == 0)):
		_apart = 0.0
		return
	_apart += delta
	if link.state == NetLink.DOWN:
		if _key == "":
			_stop(Lang.t("Không nối được máy chủ, kiểm tra mạng rồi thử lại"))
			return
		_redial -= delta
		if _redial <= 0.0:
			_redial = REDIAL
			_here = false
			link.dial("%s/join/%s" % [relay(), _code], _key, main.menu.account.badge())
	if _apart > (GIVE_UP + 15.0 if ranked else GIVE_UP):      # (ranked: the relay is to say it first)
		if link.state != NetLink.UP:
			_stop(Lang.t("Mất mạng quá lâu, trận đấu dừng ở đây") if phase == Phase.PLAY else Lang.t("Mất mạng quá lâu"))
		else:
			_stop(_walked_out(Lang.t("%s mất mạng và không quay lại")) if phase == Phase.PLAY else Lang.t("Người tạo phòng không còn ở đó"))


## Leaving a match with a stranger before its end loses it.
func _walked_out(how: String) -> String:
	if not open or _n == 0 or main.flow.match_winner() >= 0:
		return how % friend
	var got: int = main.earnings.walk_over()
	return how % friend + Lang.t(".\nTrận này bạn thắng") + (Lang.t(", +%d xu") % got if got > 0 else "")


func my_turn() -> bool:
	return playing() and _stage == "turn" and main.flow.shooter() == _seat and main.state in [main.State.AIM, main.State.PLACE]


## A turn begins at this table, mine or the friend's.
func turn() -> void:
	_aim = {}
	_seen = false
	_aim_sent = []
	var flow: MatchFlow = main.flow
	_left = maxf(_secs, FIRST) if flow.is_break() or flow.can_push() or _taken_over else float(_secs)
	if _asleep[main.flow.shooter()]:
		_left = minf(_left, ASLEEP)


func _run_clock(delta: float) -> void:
	var shown := -1
	var choosing: bool = _stage == "push" and main.state == main.State.WAIT
	var resting := _next_by_itself()
	if _secs > 0 and (my_turn() or main.state == main.State.AI or choosing or resting):
		if link.state == NetLink.UP and _here:
			_left = maxf(_left - delta, 0.0)
		shown = ceili(_left)
		if my_turn() and _left <= 0.0 and may_strike():
			if _ext[_seat] > 0:
				_say({"t": "ext", "l": _left + MORE})
				_extend(_seat)
				return
			main.out_of_time()
			return
		if _left <= 0.0 and choosing and main.flow.shooter() != _seat:
			main.ui.close_dialog()
			main._answer_push(true)
			return
		if _left <= 0.0 and resting and not _ready[_seat]:
			main.ui.close_dialog()
			ready_for_next()
	if main.flow.clock != shown:
		main.flow.clock = shown
		if shown > 0 and shown <= 5 and my_turn():
			UiSound.play("tick")
		main.ui.board.queue_redraw()


func _extend(seat: int) -> void:
	_ext[seat] -= 1
	_left += MORE
	main.flow.extras = _ext
	main.ui.announce(Lang.t("%s thêm %d giây") % [main.flow.names[seat], int(MORE)], Lang.t("Còn %d lần trong ván này") % _ext[seat] if _ext[seat] > 0 else Lang.t("Hết lượt thêm giờ trong ván này"))
	main.ui.board.queue_redraw()


## Between two racks of a match with a clock. After the match both must want another.
func _next_by_itself() -> bool:
	return _secs > 0 and _stage == "over" and main.state == main.State.WAIT and main.flow.match_winner() < 0


## What a new state means for the clock.
func _judged(r: Dictionary, who: int) -> void:
	_taken_over = _stage == "push" and _pushed and main.flow.shooter() != _pusher
	_stage = "over" if r.get("winner", -1) >= 0 else ("push" if r.get("ask", false) else "turn")
	if _stage == "push":
		_pusher = main.flow.shooter()
		_pushed = main.flow.asked() == "pushout_response"
	if r.get("rack", false):
		_ext = [_exts, _exts]
		main.flow.extras = _ext if _secs > 0 and _exts > 0 else []
	_in_hand = r.get("hand", false) or r.get("rack", false) or main.flow.is_break()
	_left = NEXT if _stage == "over" else CHOOSE   # (a turn sets its own: turn())
	_asleep[who] = "time" in r.get("fouls", [])
	_dozes[who] = _dozes[who] + 1 if _asleep[who] else 0


## The clock of this match in words, "" if there is none.
func clock_rule() -> String:
	return Lang.t("mỗi cú %d giây") % _secs if playing() and _secs > 0 else ""


## What the host has chosen (an older version had other times).
static func wanted_secs() -> int:
	var secs := int(GameSettings.read("online/secs"))
	return secs if CLOCKS.any(func(c): return c[0] == secs) else 30


## In an open room not before the other side has all that went before.
func may_strike() -> bool:
	return not open or _acked >= _n


## What the other one says came of their shot, against my own reckoning of it. Leaves the rules and the
## table as that has them; _take() then goes by the word of the other.
func _honest(m: Dictionary) -> bool:
	var flow: MatchFlow = main.flow
	var n := int(_num(m, "n"))
	var r := _result(m.get("r"))
	if n != _n + 1:                          # (all of them come, may_strike)
		return false
	if r["rack"]:                            # set up by the host
		if _seat != 1 or not (_n == 0 or _stage == "over"):
			return false
		if _n == 0:
			flow.breaker = 1 if _num(m, "breaker") == 1.0 else 0
		elif flow.match_winner() >= 0:
			flow.score = [0, 0]
		flow.start_rack()
		return _agree(m)
	if _stage == "over":
		return false
	var mine := {}
	if _checked == _n:                       # a shot, which has just run here
		flow.push = _shot.get("push") == true and flow.can_push()
		flow.called = _call(_shot.get("call"))
		mine = flow.settle()
		if "bad-break" in mine["fouls"]:     # (the balls are racked again, any way they fall)
			return _same(mine, r) and _agree(m)
		var down: bool = main.sim.rest_samples()[7] == 4.0   # (a potted cue ball is put back where there is room)
		return _same(mine, r) and _agree(m) and _tables_agree(main.sim.table_state(), str(m.get("table")), down)
	if _stage == "push":                     # they were to choose who shoots
		if flow.shooter() != _seat:
			return false
		flow.answer_push(_shooter_in(m) == _seat)
		return _agree(m) and _tables_agree(str(_last.get("table")), str(m.get("table")), false)
	if r["fouls"] != ["time"] or flow.shooter() == _seat or _secs == 0:
		return false
	mine = flow.time_out()
	return _same(mine, r) and _agree(m) and _tables_agree(str(_last.get("table")), str(m.get("table")), _in_hand)


func _same(mine: Dictionary, theirs: Dictionary) -> bool:
	return _result(mine) == theirs


## The rules and the score.
func _agree(m: Dictionary) -> bool:
	var flow: MatchFlow = main.flow
	var s: Variant = m.get("score")
	return JSON.parse_string(str(m.get("rules"))) == flow.view and s is Array and s.size() == 2 \
		and s.all(func(x): return x is float or x is int) and int(s[0]) == flow.score[0] and int(s[1]) == flow.score[1] \
		and int(_num(m, "breaker")) == flow.breaker


static func _shooter_in(m: Dictionary) -> int:
	var v: Variant = JSON.parse_string(str(m.get("rules")))
	return int(_num(v, "shooter")) - 1 if v is Dictionary else -1


## Every ball within a millimetre of where it should be. `cue_free`: the cue ball may also lie anywhere
## else where there is room, `behind` the head string.
func _tables_agree(ours: String, theirs: String, cue_free: bool, behind := false) -> bool:
	var a := _balls(ours)
	var b := _balls(theirs)
	if a.size() != b.size() or b.is_empty():
		return false
	for i in range(0, a.size(), 4):
		if a[i] != b[i]:
			return false
		if a[i + 1] == 1.0 and b[i + 1] == 1.0:
			if a[i] == 0.0:                  # it has to be put back
				return false
			continue
		if a[i + 1] == b[i + 1] and Vector2(a[i + 2] - b[i + 2], a[i + 3] - b[i + 3]).length() <= 0.001:
			continue
		if not (cue_free and a[i] == 0.0 and b[i + 1] == 0.0 and main.sim.spot_free(0, b[i + 2], b[i + 3])
				and (not behind or b[i + 3] <= -main.table_len * 0.25 + 0.001)):
			return false
	return true


## May the shot begin from this table? Only the cue ball can have been moved, and only when it is in hand.
func _fair_start(theirs: String) -> bool:
	return _tables_agree(str(_last.get("table")), theirs, _in_hand, main.flow.is_break())


## PoolSim.table_state as numbers: id, down, x, y for each ball.
static func _balls(text: String) -> PackedFloat64Array:
	if text.length() % 64 != 0 or not text.is_valid_hex_number():
		return PackedFloat64Array()
	var bytes := text.hex_decode()
	var out := PackedFloat64Array()
	for i in range(0, bytes.size(), 8):
		var one := bytes.slice(i, i + 8)
		one.reverse()
		out.append(one.decode_double(0))
	return out


static func _call(v: Variant) -> Dictionary:
	return {"ball": int(_num(v, "ball")), "pocket": clampi(int(_num(v, "pocket")), 0, 5)} if v is Dictionary and v.has("ball") and v.has("pocket") else {}


## I have struck (before the balls run here).
func struck() -> void:
	_struck = {"t": "shot", "n": _n, "stroke": main.sim.stroke(), "cue": main.cue_id, "push": main.flow.push, "call": main.flow.called}
	var table: String = main.sim.table_state()
	if table != _last.get("table"):   # (ball in hand)
		_struck["table"] = table
	_say(_struck)


## How the table stands now, by my referee. `r`: what has just happened, `who`: whose doing.
func tell(r: Dictionary, who: int) -> void:
	_n += 1
	_judged(r, who)
	var flow: MatchFlow = main.flow
	_last = {"t": "state", "n": _n, "r": r, "who": who, "rules": flow.state, "score": flow.score.duplicate(),
		"breaker": flow.breaker, "table": main.sim.table_state(), "ready": false, "ext": _ext.duplicate()}
	_say(_last)


func _take(m: Dictionary) -> void:
	var flow: MatchFlow = main.flow
	var r := _result(m.get("r"))
	main.sim.commit_shot()   # (nothing after the last shot has been watched, and none before a state without one)
	if r["rack"] or main.sim.ball_count() != flow.balls() + 1:   # (the first rack may have passed me by)
		main.deal()
	if not flow.take_over(m) or not main.sim.lay_table(str(m.get("table"))):
		_stop(Lang.t("Hai máy không hiểu nhau, cập nhật game rồi thử lại"))
		return
	_n = int(_num(m, "n"))
	_acked = _n
	var who := clampi(int(_num(m, "who")), 0, 1)
	_judged(r, who)
	var e: Variant = m.get("ext")
	if e is Array and e.size() == 2:   # (one may have been taken while I was cut off)
		for s in 2:
			_ext[s] = clampi(int(e[s]), 0, _ext[s]) if e[s] is float or e[s] is int else _ext[s]
	_last = m
	if r["rack"]:
		_ready = [false, false]
	main.take_table(r, who)


func _deal() -> void:
	_ready = [false, false]
	main.flow.start_rack()
	main.deal()
	var r := _result({"rack": true})
	tell(r, main.flow.shooter())
	main.go_on(r, main.flow.shooter())


## The button after a rack.
func ready_for_next() -> void:
	_ready[_seat] = true
	_say({"t": "ready", "n": _n})


## What there is to say about it, "" if nothing.
func status() -> String:
	if not playing():
		return ""
	if link.state != NetLink.UP:
		return Lang.t("Mất mạng, đang nối lại (%d giây)") % ceili(GIVE_UP - _apart)
	if not _here:
		return Lang.t("%s mất mạng, chờ %d giây") % [friend, ceili(GIVE_UP - _apart)]
	if main.state == main.State.AI:
		var slow := Lang.t("\nMạng máy này đang chậm") if link.lag() > SLOW else ""
		return (Lang.t("%s đang đặt bi cái") if _aim.get("h") == true else Lang.t("Lượt của %s")) % friend + slow
	if main.state == main.State.WAIT:
		if _stage == "push":
			return Lang.t("Chờ %s chọn ai đánh tiếp") % friend if not main.ui.dialog_open() else ""
		if _next_by_itself():
			return Lang.t("Ván sau bắt đầu sau %d giây") % ceili(_left)
		if _stage == "over" and _ready[_seat]:
			return Lang.t("Chờ %s bấm tiếp") % friend
	return ""


# ---- the friend's cue ------------------------------------------------------------
## The player may have been to the shop.
func play_with(id: String) -> void:
	if id != _with:
		_with = id
		_say({"t": "with", "cue": id})


## Not before they have said how they hold it: a guess would lie through the rail.
func has_cue() -> bool:
	return _seen and _aim.get("h") != true


func _show_aim(delta: float) -> void:
	_aim_at -= delta
	if _aim_at > 0.0 or link.full():
		return
	var now := [snappedf(wrapf(main.phi, -PI, PI), 0.0005), snappedf(main.spin_a, 0.02), snappedf(main.tip_b, 0.02), snappedf(main._theta_deg(), 0.5),
		snappedf(main.pull, 0.005), main.CUE_NAMES.keys().find(main.cue_id)]
	if main.hand != main.Hand.NONE:
		var at: Vector2 = main._cue_pos()
		now.append_array([snappedf(at.x, 0.002), snappedf(at.y, 0.002), int(main.state == main.State.PLACE)])
	if now == _aim_sent:
		return
	_aim_sent = now
	_aim_at = AIM_SLOW if link.lag() > SLOW else AIM_EVERY
	_say({"t": "aim", "l": ceili(_left), "d": now})


func _see(d: Variant) -> void:
	if not d is Array or not d.size() in [6, 9] or not d.all(func(x): return (x is float or x is int) and is_finite(x)):
		return
	_aim = {"p": d[0], "a": d[1], "b": d[2], "e": d[3], "u": d[4], "c": main.CUE_NAMES.keys()[clampi(int(d[5]), 0, 2)]}
	if d.size() == 9:
		_aim.merge({"x": d[6], "y": d[7], "h": d[8] > 0.5})


func _follow_aim(delta: float) -> void:
	if _aim.is_empty():
		return
	var f := 1.0 - exp(-9.0 * delta)
	if _aim.has("c"):   # not looked at yet
		var id := str(_aim["c"])
		_aim.erase("c")
		if main.CUE_NAMES.has(id):
			main._take_cue(id)
		main.show_ai_aim(PackedFloat64Array([0, 0, 0, 0, 0, deg_to_rad(clampf(_num(_aim, "e"), 0.0, 85.0)), _num(_aim, "a"), _num(_aim, "b")]))
	main.phi = lerp_angle(main.phi, _num(_aim, "p"), f if _seen else 1.0)
	_seen = true
	main.pull = lerpf(main.pull, clampf(_num(_aim, "u"), 0.0, 0.4), f)
	if main.hand != main.Hand.NONE and _aim.has("x"):
		var p: Vector2 = main._cue_pos().lerp(Vector2(_num(_aim, "x"), _num(_aim, "y")), f)
		if main.sim.place_ball(0, p.x, p.y):
			main._apply_samples(main.sim.rest_samples())


# ---- another device's word is not taken blindly ------------------------------------
static func _num(m: Dictionary, key: String) -> float:
	var v: Variant = m.get(key)
	return float(v) if (v is float or v is int) and is_finite(v) else 0.0


static func _name(v: Variant) -> String:
	var who := Nick.told(v) if v is String else ""
	return who if who != "" else Lang.t("Người chơi")


static func _cue(v: Variant) -> String:
	return CueParts.cue(str(v))["id"]


## What MatchFlow.settle returns, whole numbers again. "rack": a new one has just been set up.
static func _result(v: Variant) -> Dictionary:
	var r: Dictionary = v if v is Dictionary else {}
	var balls := func(key: String) -> Array:
		return (r[key] as Array).filter(func(b): return b is float or b is int).map(func(b): return int(b)) if r.get(key) is Array else []
	return {
		"fouls": (r["fouls"] as Array).filter(func(c): return MatchFlow.FOULS.has(c)) if r.get("fouls") is Array else [],
		"potted": balls.call("potted"),
		"respot": balls.call("respot"),
		"lifted": balls.call("lifted"),
		"hand": r.get("hand") == true,
		"ask": r.get("ask") == true,
		"winner": clampi(int(_num(r, "winner")), -1, 1) if r.has("winner") else -1,
		"by": str(r.get("by", "")),
		"points": [clampi(int(balls.call("points")[0]), 0, 20), clampi(int(balls.call("points")[1]), 0, 20)] if balls.call("points").size() == 2 else [0, 0],
		"rack": r.get("rack") == true,
	}
