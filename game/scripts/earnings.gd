# Copyright (c) 2026 Bida Sim fork authors.
#
# earnings.gd — what a match against the computer brings in: coins for racks, for the match
# and for a rack run out, the goals (goals.gd) and the story of the cue (cue_log.gd). `lines`
# is what the box after a rack tells of it (purse_view.gd).
class_name Earnings
extends RefCounted

const RACK := [8, 10, 13, 18, 24]      # won, by how good the computer is
const LOST := 3
const MATCH := [15, 20, 28, 40, 55]    # won with three racks; more racks, more of it
const RUN_OUT := 15
const CUP := [150, 250, 400, 600, 1000]  # the first time each is won

var coins := 0                     # since the rack began, the goals apart
var lines := []                    # [what for, coins], in the order it came
var goals := []                    # reached: [text, coins]
var band := ""                     # the cue has come this far, see CueLog.NAMES
var full := false                  # the day has given all it gives
var _fouled := false
var _won := 0
var _lost := 0
var _behind := 0                   # the most racks I have been down


func start_rack() -> void:
	coins = 0
	lines = []
	goals = []
	band = ""
	full = false
	_fouled = false


func _pay(what: String, n: int) -> void:
	var got := Wallet.earn_playing(n)
	full = full or got < n
	coins += got
	if got > 0:
		lines.append([what, got])


## One refereed shot, after `stats` has counted it. `level`: of the computer.
func shot(stats: Stats, mine: bool, breaking: bool, r: Dictionary, level: int) -> void:
	var cue := CueParts.chosen()
	if mine and not r["fouls"].is_empty():
		_fouled = true
	elif mine and not r["potted"].is_empty():
		if breaking:
			goals += Goals.step("break")
		goals += Goals.step("pots", r["potted"].size())
		goals += Goals.step("run", stats.run(), true)
		CueLog.run(cue, stats.run())
	if r["winner"] < 0:
		return
	if r["winner"] != 0:
		_lost += 1
		_behind = maxi(_behind, _lost - _won)
		_pay(Lang.t("thua ván"), LOST)
		return
	_won += 1
	_pay(Lang.t("thắng ván"), RACK[level - 1])
	if stats.ran_out:
		_pay(Lang.t("dọn bàn một lượt"), RUN_OUT)
		goals += Goals.step("out")
	goals += Goals.step("racks")
	goals += Goals.step("cue", 1, false, cue)
	if not _fouled:
		goals += Goals.step("clean")
	band = CueLog.rack_won(cue)


func match_over(won: bool, level: int, in_cup: bool) -> void:
	if won:
		_pay(Lang.t("thắng trận"), roundi(MATCH[level - 1] * clampf(_won / 3.0, 0.34, 3.0)))
		goals += Goals.step("match")
		goals += Goals.step("level", 1, false, level)
		if _behind >= 2:
			goals += Goals.step("back")
		if in_cup:
			goals += Goals.step("cup")
	_won = 0
	_lost = 0
	_behind = 0


## The cup is mine.
func title(cup: int) -> void:
	CueLog.title(CueParts.chosen(), cup)
	if Cup.wins(cup) == 1:
		coins += Wallet.earn_cup(cup, CUP[cup])
		lines.append([Lang.t("vô địch lần đầu"), CUP[cup]])


## Online: a rack only counts for the cue, a match brings coins.
func net_rack(won: bool, whole_match: bool) -> void:
	start_rack()
	if won:
		band = CueLog.rack_won(CueParts.chosen())
		if whole_match:
			coins = Wallet.earn_online()
			full = coins == 0
			if coins > 0:
				lines.append([Lang.t("thắng trận"), coins])
