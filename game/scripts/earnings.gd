# Copyright (c) 2026 Bida Sim fork authors.
#
# earnings.gd — what a match brings in: coins for racks and for the match, against the computer and
# online, more for playing well, and the story of the cue (cue_log.gd). `lines` is what the box
# after a rack tells of it (purse_view.gd). How many a day there can be: wallet.gd.
class_name Earnings
extends RefCounted

const RACK := [12, 15, 19, 25, 32]     # won, by how good the computer is
const LOST := 5
const MATCH := [20, 28, 38, 52, 70]    # won with three racks; more racks, more of it
const RUN_OUT := 20                    # the rack cleared in one visit
const CLEAN := 5                       # a rack won without a foul
const BACK := 20                       # a match won after being two racks down
const ONLINE := 3                      # another person pays as this level of the computer does
const CUP := [150, 250, 400, 600, 1000]  # the first time each is won

var coins := 0                     # since the rack began
var lines := []                    # [what for, coins], in the order it came
var band := ""                     # the cue has come this far, see CueLog.NAMES
var full := false                  # the day has given all it gives
var _fouled := false
var _won := 0
var _lost := 0
var _behind := 0                   # the most racks I have been down


func start_rack() -> void:
	coins = 0
	lines = []
	band = ""
	full = false
	_fouled = false


func _pay(what: String, n: int) -> void:
	var got := Wallet.earn(n)
	full = full or got < n
	coins += got
	if got > 0:
		lines.append([what, got])


func _rack(won: bool, level: int) -> void:
	if won:
		_won += 1
		_pay(Lang.t("thắng ván"), RACK[level - 1])
	else:
		_lost += 1
		_behind = maxi(_behind, _lost - _won)
		_pay(Lang.t("thua ván"), LOST)


## One refereed shot, after `stats` has counted it. `level`: of the computer.
func shot(stats: Stats, mine: bool, breaking: bool, r: Dictionary, level: int) -> void:
	var cue := CueParts.chosen()
	if mine and not r["fouls"].is_empty():
		_fouled = true
	elif mine and not r["potted"].is_empty():
		CueLog.run(cue, stats.run())
	if r["winner"] < 0:
		return
	_rack(r["winner"] == 0, level)
	if r["winner"] != 0:
		return
	if not _fouled:
		_pay(Lang.t("không phạm lỗi"), CLEAN)
	if stats.ran_out:
		_pay(Lang.t("dọn bàn một lượt"), RUN_OUT)
	band = CueLog.rack_won(cue)


func match_over(won: bool, level: int) -> void:
	if won:
		_pay(Lang.t("thắng trận"), roundi(MATCH[level - 1] * clampf(_won / 3.0, 0.34, 3.0)))
		if _behind >= 2:
			_pay(Lang.t("thắng ngược"), BACK)
	_won = 0
	_lost = 0
	_behind = 0


## The cup is mine.
func title(cup: int) -> void:
	CueLog.title(CueParts.chosen(), cup)
	if Cup.wins(cup) == 1:
		coins += Wallet.earn_cup(cup, CUP[cup])
		lines.append([Lang.t("vô địch lần đầu"), CUP[cup]])


## Online: a rack is over, and with it the match where `done`.
func net_rack(won: bool, done: bool, champion: bool) -> void:
	start_rack()
	_rack(won, ONLINE)
	if won:
		band = CueLog.rack_won(CueParts.chosen())
	if done:
		match_over(champion, ONLINE)


## The other one has left before the end, and so lost. Returns what that came to.
func walk_over() -> int:
	start_rack()
	match_over(true, ONLINE)
	return coins
