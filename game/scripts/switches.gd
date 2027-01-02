# Copyright (c) 2027 Bida Sim fork authors.
#
# switches.gd — what is open at the moment, for everybody: whoever runs the relay turns it there
# (relay/switches.mjs), and no game has to be updated for it. Asked for when somebody comes to the first
# page or back to the game while it shows, never by the clock. Without a network it stays as it was last heard; never heard: ranked is closed.
class_name Switches

const EVERY := 15.0            # not asked again sooner [s]
const KEY := "online/switches"

static var _now := {}
static var _asked := -INF


static func now() -> Dictionary:
	if _now.is_empty():
		_now = clean(JSON.parse_string(GameSettings.read(KEY)))
	return _now


## Only what makes sense.
static func clean(said: Variant) -> Dictionary:
	var d: Dictionary = said if said is Dictionary else {}
	var out := {"rank": "off", "places": [], "news": {}, "online": d.get("online") != false, "shop": d.get("shop") == true, "oldest": int(Online._num(d, "oldest"))}
	if d.get("rank") is String and (d["rank"] == "on" or not _hours(d["rank"]).is_empty()):
		out["rank"] = d["rank"]
	for id: Variant in d["places"] if d.get("places") is Array else []:
		if id is String and ClothPicker.HALLS.has(id) and not id in out["places"]:
			out["places"].append(id)
	if out["places"].is_empty():
		out["places"] = Online.PLAIN_PLACES.duplicate()
	var news: Variant = d.get("news")
	if news is Dictionary and news.get("vi") is String and news.get("en") is String:
		out["news"] = {"vi": news["vi"].left(120), "en": news["en"].left(120)}
	return out


## `on`: any node in the tree. `done` is called only if something is not as it was.
static func ask(on: Node, done: Callable) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	if t - _asked < EVERY:
		return
	_asked = t
	var http := HTTPRequest.new()
	http.timeout = 10.0
	http.body_size_limit = 1 << 14
	http.max_redirects = 0
	http.request_completed.connect(func(result: int, status: int, _h: PackedStringArray, body: PackedByteArray):
		http.queue_free()
		var json := JSON.new()
		if result != HTTPRequest.RESULT_SUCCESS or status != 200 or json.parse(body.get_string_from_utf8()) != OK or not json.data is Dictionary:
			return
		var new := clean(json.data)
		if new != now():
			_now = new
			GameSettings.write(KEY, JSON.stringify(new))
			done.call())
	on.add_child(http)
	if http.request(Lobby._site() + "/switches") != OK:
		http.queue_free()


# ---- ranked --------------------------------------------------------------------------
## [from, to] in hours of the day in Vietnam, or nothing.
static func _hours(rank: String) -> Array:
	var p := rank.split("-")
	if p.size() != 2 or not p[0].is_valid_int() or not p[1].is_valid_int():
		return []
	var h := [int(p[0]), int(p[1])]
	return h if h[0] >= 0 and h[0] < 24 and h[1] >= 0 and h[1] <= 24 and h[0] != h[1] % 24 else []


## Nobody gets to play online for the moment: the relay is being looked after.
static func shut() -> bool:
	return not now()["online"]


## There is ranked play, now or at some hours.
static func has_rank() -> bool:
	return now()["rank"] != "off"


static func rank_open(at := Time.get_unix_time_from_system()) -> bool:
	if shut():
		return false
	var h := _hours(now()["rank"])
	if h.is_empty():
		return now()["rank"] == "on"
	var is_now := int(at / 3600.0 + 7.0) % 24
	return is_now >= h[0] and is_now < h[1] if h[0] < h[1] else is_now >= h[0] or is_now < h[1]


## When, in words; "" if it is always open or never.
static func rank_hours() -> String:
	var h := _hours(now()["rank"])
	return "" if h.is_empty() else Lang.t("Mở từ %d giờ tới %d giờ") % h


# ---- the rest --------------------------------------------------------------------------
static func places() -> Array:
	return now()["places"]


static func news() -> String:
	return now()["news"].get("en" if Lang.english else "vi", "")


## This game is too old to play online.
static func too_old() -> bool:
	return Online.VERSION < now()["oldest"]
