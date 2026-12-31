# Copyright (c) 2026 Bida Sim fork authors.
#
# lobby.gd — playing with people one does not know: the list of open rooms (asked for as long
# as this node is in the tree), names that are not fit to be shown, players one has blocked,
# and reports to whoever runs the relay (relay/README.md).
# There are no accounts. A player is a random number their device has made up (me()), told to
# others only in open rooms.
class_name Lobby
extends Node

signal listed(rooms: Variant)      # an Array of {code, name, game, race, secs}; null: could not be had

const EVERY := 6.0                 # [s]
const REASONS := [["name", "Tên bậy bạ"], ["cheat", "Nghi gian lận"], ["spoil", "Cố tình phá trận"]]
const MOST := 200                  # blocked players kept, the latest

static var _bad := PackedStringArray()
var _http := HTTPRequest.new()


func _ready() -> void:
	_http.timeout = 8.0
	_http.body_size_limit = 1 << 16
	_http.request_completed.connect(_came)
	add_child(_http)
	_ask()


func _ask() -> void:
	if _http.request("%s/list/%d" % [_site(), Online.VERSION]) != OK:
		_came(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())


func _came(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var json := JSON.new()     # (parse_string would log an error for an old relay's plain text)
	var good := result == HTTPRequest.RESULT_SUCCESS and status == 200 and json.parse(body.get_string_from_utf8()) == OK and json.data is Array
	listed.emit(_rooms(json.data) if good else null)
	get_tree().create_timer(EVERY).timeout.connect(_ask)


static func _site() -> String:
	return Online.relay().replace("wss://", "https://").replace("ws://", "http://")


## Only what makes sense, and nobody who is blocked.
static func _rooms(list: Array) -> Array:
	var out := []
	for r: Variant in list.slice(0, 50):
		if not r is Dictionary or not MatchFlow.GAMES.has(r.get("game")):
			continue
		var code := str(r.get("code"))
		if code.length() != 5 or not code.is_valid_int() or blocked(str(r.get("id"))):
			continue
		out.append({"code": code, "name": shown(Online._name(r.get("name"))), "game": r["game"],
			"race": clampi(int(Online._num(r, "race")), 1, 100), "secs": clampi(int(Online._num(r, "secs")), 0, 600)})
	return out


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
	for c in who.to_lower():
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
