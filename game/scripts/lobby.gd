# Copyright (c) 2026 Bida Sim fork authors.
#
# lobby.gd — playing with people one does not know: the tables of the halls as they fill and
# empty (the relay tells, for as long as this node is in the tree), names that are not fit to be
# shown, players one has blocked, and reports to whoever runs the relay (relay/README.md).
# There are no accounts here. A player is a random number their device has made up (me()), told to
# others only in open rooms.
class_name Lobby
extends Node

signal changed

const AGAIN := [2.0, 5.0, 15.0]    # dialled again after so long, the last one for ever [s]
const MOST_TABLES := 1000
const REASONS := [["name", "Tên bậy bạ"], ["cheat", "Nghi gian lận"], ["spoil", "Cố tình phá trận"]]
const MOST := 200                  # blocked players kept, the latest

static var _bad := PackedStringArray()
var there := false                 # I know what goes on in the halls
var lost := false                  # ... and cannot be told at the moment
var size := {"plain": 0, "club": 0}
var _tables := {"plain": {}, "club": {}}   # number → {game, race, secs, id, name}, and `code` or {id2, name2, s}
var _link := NetLink.new()
var _wait := 0.0
var _tries := 0


func _exit_tree() -> void:
	_link.hang_up()


## What is at a table: empty, {name, ...}; only {name, id} if I have blocked who waits there.
func at(hall: String, n: int) -> Dictionary:
	return _tables[hall].get(n, {})


func _process(delta: float) -> void:
	if _link.state == NetLink.DOWN:
		_wait -= delta
		if _wait <= 0.0:
			_wait = AGAIN[mini(_tries, AGAIN.size() - 1)]
			_tries += 1
			_link.dial("%s/hall/%d" % [Online.relay(), Online.VERSION])
	var news := false
	for m in _link.poll(delta):
		news = _heard(m) or news
	if _link.state == NetLink.DOWN and not lost and _tries > 0:
		lost = true
		news = true
	if news:
		changed.emit()


func _heard(m: Dictionary) -> bool:
	if m.get("t") != "hall" or not m.get("tables") is Array or not m.get("size") is Dictionary:
		return false
	if m.get("first") == true:
		_tables = {"plain": {}, "club": {}}
	there = true
	lost = false
	_tries = 0
	for hall: String in size:
		size[hall] = clampi(int(Online._num(m["size"], hall)), 0, MOST_TABLES)
	for t: Variant in m["tables"]:
		if t is Dictionary and _tables.has(t.get("hall")):
			var n := int(Online._num(t, "n"))
			var what := _table(t)
			if n < 1 or n > MOST_TABLES or what.is_empty():
				_tables[t["hall"]].erase(n)
			else:
				_tables[t["hall"]][n] = what
	return true


## Only what makes sense; empty: nobody is there.
static func _table(t: Dictionary) -> Dictionary:
	if not t.get("name") is String or not MatchFlow.GAMES.has(t.get("game")):
		return {}
	var id := str(t.get("id")).left(32)
	var out := {"id": id, "name": shown(Online._name(t["name"])), "game": t["game"],
		"race": clampi(int(Online._num(t, "race")), 1, 100), "secs": clampi(int(Online._num(t, "secs")), 1, 600),
		"place": t["place"] if t.get("place") is String and ClothPicker.HALLS.has(t["place"]) else ""}
	if t.get("name2") is String:
		var s: Array = t["s"] if t.get("s") is Array and t["s"].size() == 2 else [0, 0]
		out.merge({"id2": str(t.get("id2")).left(32), "name2": shown(Online._name(t["name2"])), "s": s.map(func(x): return clampi(int(x), 0, 999) if x is float or x is int else 0)})
		return out
	var code := str(t.get("code"))
	if blocked(id):
		return {"id": id, "name": Lang.t("Đã chặn")}
	if code.length() != 5 or not code.is_valid_int():
		return {}
	out["code"] = code
	return out


static func _site() -> String:
	return Online.relay().replace("wss://", "https://").replace("ws://", "http://")


# ---- who is who --------------------------------------------------------------------
static func me() -> String:
	var id: String = GameSettings.read("online/id")
	if id == "":
		id = Crypto.new().generate_random_bytes(16).hex_encode()
		GameSettings.write("online/id", id)
	return id


static func blocked(id: String) -> bool:
	return id != "" and id in GameSettings.read("online/blocked")


static func block(id: String) -> void:
	if id != "" and not blocked(id):
		var all: Array = GameSettings.read("online/blocked").duplicate()
		all.append(id)
		GameSettings.write("online/blocked", all.slice(-MOST))


## A stranger's name, or a plain one in its place.
static func shown(who: String) -> String:
	if _bad.is_empty():
		for line in FileAccess.get_file_as_string("res://assets/legal/bad_names.txt").split("\n", false):
			if not line.begins_with("#"):
				_bad.append(line.strip_edges())
	var plain := ""
	for c in who.get_slice("#", 0).to_lower():
		var i := "013457@$".find(c)
		c = c if i < 0 else "oieastas"[i]
		plain += c if c.to_upper() != c else " "       # (a letter, of any alphabet that has two cases)
	var words := plain.split(" ", false)
	var joined := "".join(words)
	for bad in _bad:
		if joined.contains(bad.substr(1)) if bad.begins_with("*") else (bad in words or joined == bad):
			return Lang.t("Người chơi")
	return who


## `on`: any node in the tree. Nobody waits for the answer.
static func report(on: Node, id: String, who: String, why: String) -> void:
	var http := HTTPRequest.new()
	http.timeout = 10.0
	http.request_completed.connect(func(_r, _s, _h, _b): http.queue_free())
	on.add_child(http)
	if http.request(_site() + "/report", ["Content-Type: application/json"], HTTPClient.METHOD_POST,
			JSON.stringify({"who": id, "name": who, "why": why, "by": me()})) != OK:
		http.queue_free()
