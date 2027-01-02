# Copyright (c) 2026 Bida Sim fork authors.
#
# stats.gd — the player's record against the computer (seat 0 of an "ai" match),
# kept in user://stats.cfg. Two people on one device and practice are not counted.
class_name Stats
extends RefCounted

static var path := "user://stats.cfg"   # the tests point this elsewhere
static var _cfg: ConfigFile

var ran_out := false    # the last shot ended a rack that I cleared in one visit
var _visits := 0        # times I came to the table in this rack
var _mine_last := false # the last shot was mine
var _broke := false
var _run := 0           # balls potted in this visit


static func _file() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(path)
	return _cfg


static func n(key: String) -> int:
	return _file().get_value("stats", key, 0)


static func _add(key: String, by := 1) -> void:
	_file().set_value("stats", key, n(key) + by)


static func _most(key: String, value: int) -> void:
	_file().set_value("stats", key, maxi(n(key), value))


static func reset() -> void:
	_file().clear()
	_file().save(path)


## "37%", or "–" before the first try.
static func rate(part: String, whole: String) -> String:
	return "%d%%" % roundi(100.0 * n(part) / n(whole)) if n(whole) > 0 else "–"


func start_rack() -> void:
	_visits = 0
	_mine_last = false
	_broke = false
	_run = 0


## Balls potted in this visit.
func run() -> int:
	return _run


## One refereed shot; `r` is what MatchFlow.settle returned.
func shot(mine: bool, breaking: bool, push: bool, r: Dictionary) -> void:
	if mine:
		if not _mine_last:
			_visits += 1
			_run = 0
		var clean: bool = r["fouls"].is_empty()
		var potted: int = r["potted"].size() if clean else 0
		_run += potted
		_most("best_run", _run)
		if breaking:
			_broke = true
			_add("breaks")
			_add("break_pots", 1 if potted > 0 else 0)
		elif not push:
			_add("shots")
			_add("pots", 1 if potted > 0 else 0)
		if not clean:
			_add("fouls")
	_mine_last = mine
	ran_out = mine and r["winner"] == 0 and _visits == 1
	if r["winner"] >= 0:
		_add("racks")
		if r["winner"] == 0:
			_add("racks_won")
			if ran_out:
				_add("run_outs")
				_add("break_runs", 1 if _broke else 0)
	_file().save(path)


func match_over(won: bool, level: int) -> void:
	_add("matches")
	_add("matches_%d" % level)
	if won:
		_add("won")
		_add("won_%d" % level)
		_add("streak")
		_most("best_streak", n("streak"))
	else:
		_file().set_value("stats", "streak", 0)
	_file().save(path)
