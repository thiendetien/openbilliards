# Copyright (c) 2026 Bida Sim fork authors.
#
# account.gd — signing in, and keeping what the player has the same on all their devices. One
# signs in at Google in the browser (login_door.gd) and the game only learns that it worked; the server
# (relay/account.mjs) counts the coins. Nobody plays without having signed in (GameMenu.door), but once
# in, no network is needed: what happens then is kept here and told later. The game menu owns the one there is.
class_name Account
extends Node

signal changed                     # signed in or out, saved, or could not be
signal arrived                     # what the player has is no longer what it was: another device's play, or nothing

enum { OUT, WAITING, IN }

const EVERY := 30.0                # looks whether there is something to tell [s]
const LISTEN := 2.0                # asks whether the browser is done
const PATIENCE := 600.0            # the server gives as long
const MOST := ["best_run", "best_streak"]      # of stats.gd: the best there has been, not a sum

static var path := "user://account.cfg"        # scripts that try things point this elsewhere

var state := OUT
var code := ""                     # the number the browser must show too, "" when it finds its own way back
var photo: Texture2D               # their picture at Google, null for none (yet)
var refused := ""                  # the name chosen on this device that somebody else has
var trouble := ""                  # what went wrong last, for the page
var store: Store
var free := func() -> bool: return true        # may what the player has change now? Not in a match
var _cfg := ConfigFile.new()
var _login := {}                   # {id, key, url} while signing in
var _door: LoginDoor
var _proof := ""                   # what the browser has brought back
var _since := 0.0
var _busy := false
var _told_at := -1e9


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	_cfg.load(path)
	state = IN if _token() != "" else OUT
	Packs.held = _cfg.get_value("me", "pack", "") if state == IN else ""
	if state == IN:
		_see_photo()
	store = Store.new(self)
	add_child(store)
	var t := Timer.new()
	t.wait_time = EVERY
	t.timeout.connect(func(): if _unsaid(): sync())
	add_child(t)
	t.start()
	sync.call_deferred()


func _notification(what: int) -> void:
	if state == WAITING and what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_WM_WINDOW_FOCUS_IN]:
		_listen()


func _token() -> String:
	return _cfg.get_value("me", "token", "")


func _keep(key: String, value: Variant) -> void:
	_cfg.set_value("me", key, value)
	_cfg.save(path)


## Signed in once, and the server no longer knows this device.
func lapsed() -> bool:
	return state != IN and _cfg.get_value("me", "who", "") != ""


## In, what the account holds has come, and there is no name for others to see in it yet.
func nameless() -> bool:
	return state == IN and saved_at() != "" and Nick.mine() == ""


## For the relay, which tells others whose name it is; "" for a guest.
func badge() -> String:
	return _token() if state == IN else ""


## Asks for `who` as the name of this account. `done` is called with "" when it is theirs, else with why not.
func call_me(who: String, done := Callable()) -> void:
	_ask_mine("name", {"name": who}, func(status: int, r: Dictionary):
		var why := ""
		if status == 200 or (status == 409 and r.get("why") == "has" and Nick.ok(r.get("name"))):
			GameSettings.write(Nick.KEY, who if status == 200 else r["name"])
			refused = ""
		elif status == 409:
			refused = who
			why = Lang.t("Tên %s có người dùng rồi, chọn tên khác nhé.") % who
			if Nick.mine() == who:     # chosen before they signed in
				GameSettings.write(Nick.KEY, GameSettings.DEFAULTS[Nick.KEY])
		else:
			why = Lang.t("Chưa kết nối được máy chủ, kiểm tra mạng rồi thử lại.")
		if done.is_valid():
			done.call(why)
		elif why == "" or refused != "":
			changed.emit())


## Their name at Google, "" when it has not been told. Shown on this device only.
func called() -> String:
	return _cfg.get_value("me", "name", "")


static func _photo_path() -> String:
	return path.get_basename() + "_photo.png"


## The picture from this device, or else from Google.
func _see_photo() -> void:
	photo = null
	var img := Image.new()
	if FileAccess.file_exists(_photo_path()) and img.load(_photo_path()) == OK:
		_hang(img)
		return
	var url: String = _cfg.get_value("me", "photo", "")
	if RegEx.create_from_string("^https://lh\\d\\.googleusercontent\\.com/[\\w\\-./=]+$").search(url) == null:
		return
	var who: String = _cfg.get_value("me", "who", "")
	var http := HTTPRequest.new()
	http.timeout = 12.0
	http.body_size_limit = 1 << 19
	http.max_redirects = 0
	http.request_completed.connect(func(result: int, status: int, _h: PackedStringArray, body: PackedByteArray):
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or status != 200 or state != IN or who != _cfg.get_value("me", "who", ""):
			return                     # (tried again when the game next starts)
		var got := picture(body)
		if got:
			got.save_png(_photo_path())
			_hang(got)
			changed.emit())
	add_child(http)
	if http.request(url) != OK:
		http.queue_free()


func _hang(img: Image) -> void:
	img.generate_mipmaps()
	photo = ImageTexture.create_from_image(img)


## A picture of one of the kinds Google sends, small and square; null when it is none.
static func picture(body: PackedByteArray) -> Image:
	var img := Image.new()
	var bad := ERR_FILE_UNRECOGNIZED
	match body.slice(0, 2).hex_encode():
		"ffd8": bad = img.load_jpg_from_buffer(body)
		"8950": bad = img.load_png_from_buffer(body)
		"5249": bad = img.load_webp_from_buffer(body)
	if bad != OK or img.is_empty():
		return null
	var side := mini(img.get_width(), img.get_height())
	img = img.get_region(Rect2i((img.get_width() - side) / 2, (img.get_height() - side) / 2, side, side))
	img.convert(Image.FORMAT_RGB8)
	img.resize(192, 192, Image.INTERPOLATE_LANCZOS)
	return img


## When it was last saved, "" for not yet.
func saved_at() -> String:
	return _cfg.get_value("me", "at", "")


## `done`: called with the status (0: no answer) and what came.
func _ask(where: String, what: Dictionary, headers: Array, done: Callable) -> void:
	var http := HTTPRequest.new()
	http.timeout = 12.0
	http.body_size_limit = 1 << 19
	http.max_redirects = 0         # (a token goes to nobody else)
	http.request_completed.connect(func(result: int, status: int, _h: PackedStringArray, body: PackedByteArray):
		http.queue_free()
		var json := JSON.new()
		var good := result == HTTPRequest.RESULT_SUCCESS and json.parse(body.get_string_from_utf8()) == OK and json.data is Dictionary
		done.call(status if good else 0, whole(json.data) if good else {}))
	add_child(http)
	if http.request(Lobby._site() + where, PackedStringArray(headers + ["Content-Type: application/json"]), HTTPClient.METHOD_POST, JSON.stringify(what)) != OK:
		http.queue_free()
		done.call_deferred(0, {})


func _ask_mine(how: String, what: Dictionary, done: Callable) -> void:
	_ask("/me/" + how, what, ["Authorization: Bearer " + _token()], done)


# ---- signing in --------------------------------------------------------------------
func sign_in() -> void:
	if state != OUT or _busy:
		return
	_busy = true
	trouble = ""
	changed.emit.call_deferred()      # (the page shows that something is on its way at once)
	_door = LoginDoor.new()
	add_child(_door)
	_door.came.connect(func(proof: String):
		_proof = proof
		_listen())
	_door.closed.connect(give_up)
	var where := _door.address()
	_ask("/login/new", where.merged({"lang": "en" if Lang.english else "vi"}), [], func(status: int, r: Dictionary):
		_busy = false
		var url := str(r.get("url", ""))
		if status != 200 or not url.begins_with(Lobby._site() + "/login/"):      # (nothing else is opened)
			_shut_door()
			trouble = Lang.t("Chưa kết nối được máy chủ, kiểm tra mạng rồi thử lại.")
		else:
			_login = r
			code = str(r.get("code", "")) if where.is_empty() else ""
			state = WAITING
			_since = Time.get_unix_time_from_system()
			_door.open(url)
			_wait()
		changed.emit())


## The server has been asked for a sign-in and has not answered yet.
func busy() -> bool:
	return _busy


## How they stand in ranked play, as last heard; {} for never.
func ranked() -> Dictionary:
	return _cfg.get_value("me", "rank", {}) if state == IN else {}


func heard_rank(r: Dictionary) -> void:
	_keep("rank", r)


## Asks anew. `done` is called with whether there was an answer.
func ask_rank(done: Callable) -> void:
	_ask_mine("rank", {}, func(status: int, r: Dictionary):
		if status == 200 and state == IN:
			heard_rank(Rank.clean(r))
		done.call(status == 200))


## The best of the season. `done` gets {} when there was no answer.
func ask_top(done: Callable) -> void:
	_ask_mine("top", {}, func(status: int, r: Dictionary): done.call(Rank.clean_top(r) if status == 200 else {}))


## Something has been paid for (store.gd): `done` gets what the relay says to it.
func bought(number: String, done: Callable) -> void:
	_ask_mine("bought", {"transaction": number}, func(status: int, r: Dictionary):
		if status == 200 and r.get("pack") in ["", "table", "all"]:
			_keep("pack", r["pack"])
			Packs.held = r["pack"]
			sync()                     # (the coins that come with it)
		done.call(status, r))


func open_again() -> void:
	_door.open(_login["url"])


func _shut_door() -> void:
	_login = {}
	_proof = ""
	code = ""
	if _door:
		_door.queue_free()
		_door = null


func give_up(why := "") -> void:
	_shut_door()
	state = OUT
	trouble = why
	changed.emit()


func _wait() -> void:
	get_tree().create_timer(LISTEN).timeout.connect(_listen)


func _listen() -> void:
	if state != WAITING or _busy:
		return
	if code == "" and _proof == "" and Time.get_unix_time_from_system() - _since <= PATIENCE:
		_wait()                    # nothing to ask before the browser is back
		return
	_busy = true
	var id := str(_login["id"])
	_ask("/login/%s/take" % id, {}, ["X-Bida-Key: " + str(_login["key"]), "X-Bida-Proof: " + _proof], func(status: int, r: Dictionary):
		_busy = false
		if state != WAITING or str(_login["id"]) != id:
			return
		if status == 200 and r.get("t") == "in":
			_come_in(str(r["token"]), r)
		elif status == 404 or Time.get_unix_time_from_system() - _since > PATIENCE:
			give_up(Lang.t("Lần đăng nhập này đã hết hạn, thử lại nhé."))
		else:
			_wait())


func _come_in(token: String, r: Dictionary) -> void:
	var who := token.get_slice(".", 0)
	var before: String = _cfg.get_value("me", "who", "")
	if before != "" and before != who:         # what lies here is somebody else's
		_wipe()
	_shut_door()
	state = IN
	_keep("who", who)
	for what in ["how", "name", "photo"]:
		_keep(what, str(r.get(what, "")))
	_keep("token", token)
	DirAccess.remove_absolute(_photo_path())      # (it may be another one now)
	_see_photo()
	get_window().grab_focus()
	get_window().request_attention()
	changed.emit()
	sync()


# ---- telling and hearing ---------------------------------------------------------------
func _unsaid() -> bool:
	return state == IN and free.call() and (Wallet.untold() or gather() != _cfg.get_value("me", "base", {}))


## From the home screen: other devices may have something new.
func look() -> void:
	if state == IN and (_unsaid() or Time.get_ticks_msec() / 1000.0 - _told_at > 60.0):
		sync()


## Tells the server what has happened and takes what it holds. `done` is called with whether it did.
func sync(done := Callable(), tries := 3) -> void:
	if state != IN or _busy:
		if done.is_valid():
			done.call(false)
		return
	_busy = true
	_told_at = Time.get_ticks_msec() / 1000.0
	var mine := gather()
	var what := Wallet.telling()
	what["rev"] = _cfg.get_value("me", "rev", 0)
	what["save"] = mine
	_ask_mine("sync", what, func(status: int, r: Dictionary):
		_busy = false
		var good := status == 200
		if status == 401:
			_lapse()
		elif good:
			Wallet.told(r["coins"], r["bought"], r["days"] if r.get("days") is Dictionary else {})
			if r.get("pack") in ["", "table", "all"]:
				_keep("pack", r["pack"])
				Packs.held = r["pack"]
			if Nick.ok(r.get("name")):
				GameSettings.write(Nick.KEY, r["name"])
			elif Nick.mine() != "":
				call_me(Nick.mine())
			if not r.has("save"):
				_keep("base", mine)
				_keep("rev", r["rev"])
			elif free.call():
				var anew: bool = r["rev"] < _cfg.get_value("me", "rev", 0)      # the account was deleted and begun again
				var both := merge({} if anew else _cfg.get_value("me", "base", {}), gather(), r["save"])
				put(both)
				_keep("base", r["save"])
				_keep("rev", r["rev"])
				arrived.emit()
				if both != r["save"]:
					if tries > 0:
						sync(done, tries - 1)
						return
					good = false
			else:
				good = false
		trouble = "" if good or status == 401 else Lang.t("Chưa lưu được, có mạng game sẽ tự lưu lại.")
		if good:
			var t := Time.get_time_dict_from_system()
			_keep("at", "%02d:%02d" % [t["hour"], t["minute"]])
		changed.emit()
		if done.is_valid():
			done.call(good))


func _lapse() -> void:
	state = OUT
	_keep("token", "")


## Out: only once everything is on the server, for it leaves this device.
func sign_out() -> void:
	sync(func(good: bool):
		if not good:
			if state == IN:
				trouble = Lang.t("Chưa lưu xong nên chưa đăng xuất được. Kiểm tra mạng rồi thử lại.")
				changed.emit()
			return
		_ask_mine("out", {}, func(_s, _r): pass)
		_leave())


## The account and all it holds.
func delete() -> void:
	if _busy:
		return
	_busy = true
	_ask_mine("delete", {}, func(status: int, _r: Dictionary):
		_busy = false
		if status == 200:
			_leave()
		elif status == 401:
			_lapse()
			changed.emit()
		else:
			trouble = Lang.t("Chưa xóa được. Kiểm tra mạng rồi thử lại.")
			changed.emit())


func _leave() -> void:
	_wipe()
	state = OUT
	refused = ""
	trouble = ""
	arrived.emit()
	changed.emit()


## This device is as new, but for its settings.
func _wipe() -> void:
	_cfg.clear()
	_cfg.save(path)
	Packs.held = ""
	photo = null
	DirAccess.remove_absolute(_photo_path())
	Wallet.wipe()
	Stats.reset()
	Cup.wipe()
	for key in _records():
		GameSettings.write(key, 0)
	GameSettings.write(Nick.KEY, GameSettings.DEFAULTS[Nick.KEY])
	CueParts.choose(CueParts.PLAIN)


# ---- what is kept ----------------------------------------------------------------------
static func _records() -> Array:
	return ["solo/best", "solo/best_ten"] + Practice.DRILLS.map(func(d): return "drill/" + d["id"])


static func _section(f: ConfigFile, name_: String) -> Dictionary:
	var out := {}
	if f.has_section(name_):
		for key in f.get_section_keys(name_):
			out[key] = f.get_value(name_, key)
	return out


## All of it but the coins and what they bought, as it would come back from the server.
static func gather() -> Dictionary:
	var best := {}
	for key in _records():
		best[key] = GameSettings.read(key, 0)
	var out := {
		"stats": _section(Stats._file(), "stats"),
		"won": _section(Cup._file(), "won"),
		"runs": _section(Cup._file(), "runs"),
		"cues": _section(Wallet.file(), "cues"),
		"me": {"cue": CueParts.chosen()},
		"best": best,
	}
	return whole(JSON.parse_string(JSON.stringify(out)))


static func put(all: Dictionary) -> void:
	for part: Array in [[Stats._file(), "stats"], [Cup._file(), "won"], [Cup._file(), "runs"], [Wallet.file(), "cues"]]:
		var f: ConfigFile = part[0]
		if f.has_section(part[1]):
			f.erase_section(part[1])
		for key: String in all[part[1]]:
			f.set_value(part[1], key, all[part[1]][key])
	Stats._file().save(Stats.path)
	Cup._file().save(Cup.path)
	Wallet.save()
	CueParts.choose(all["me"]["cue"])
	for key in _records():
		GameSettings.write(key, all["best"].get(key, 0))


## JSON knows no whole numbers; the game does.
static func whole(v: Variant) -> Variant:
	if v is float and v == floorf(v) and absf(v) < 1e15:
		return int(v)
	if v is Array:
		return v.map(whole)
	if v is Dictionary:
		var out := {}
		for key in v:
			out[key] = whole(v[key])
		return out
	return v


# ---- two devices --------------------------------------------------------------------------
## What both have done since `base`, the last they agreed on (empty at the first meeting).
static func merge(base: Dictionary, mine: Dictionary, theirs: Dictionary) -> Dictionary:
	var by := func(part: String, how: Callable) -> Dictionary: return _each(_dict(base, part), _dict(mine, part), _dict(theirs, part), how)
	return {
		"stats": by.call("stats", func(key, b, m, t): return _best(b, m, t) if key in MOST else (_changed(b, m, t) if key == "streak" else _sum(b, m, t))),
		"won": by.call("won", func(_k, b, m, t): return _sum(b, m, t)),
		"runs": by.call("runs", func(_k, b, m, t): return _changed(b, m, t)),
		"cues": by.call("cues", func(_k, b, m, t): return _each(b if b is Dictionary else {}, m if m is Dictionary else {}, t if t is Dictionary else {}, _cue)),
		"me": by.call("me", func(_k, b, m, t): return _changed(b, m, t)),
		"best": by.call("best", func(key, b, m, t): return _least(m, t) if key.begins_with("solo/") else _best(b, m, t)),
	}


static func _dict(of: Dictionary, part: String) -> Dictionary:
	return of[part] if of.get(part) is Dictionary else {}


static func _each(b: Dictionary, m: Dictionary, t: Dictionary, how: Callable) -> Dictionary:
	var out := {}
	for key: String in m.keys() + t.keys():
		if not out.has(key):
			out[key] = how.call(key, b.get(key), m.get(key), t.get(key))
	return out


static func _cue(key: String, b: Variant, m: Variant, t: Variant) -> Variant:
	if key != "cups":
		return _best(b, m, t) if key == "run" else _sum(b, m, t)
	var all: Array = (m if m is Array else []).duplicate()
	for c in (t if t is Array else []):
		if not c in all:
			all.append(c)
	all.sort()
	return all


static func _n(v: Variant) -> int:
	return v if v is int else 0


static func _sum(b: Variant, m: Variant, t: Variant) -> int:
	return maxi(0, _n(t) + _n(m) - _n(b))


## (less than it was: the player has cleared it)
static func _best(b: Variant, m: Variant, t: Variant) -> int:
	return _n(m) if _n(m) < _n(b) else maxi(_n(m), _n(t))


## The fewest, 0 for none yet.
static func _least(m: Variant, t: Variant) -> int:
	return maxi(_n(m), _n(t)) if mini(_n(m), _n(t)) == 0 else mini(_n(m), _n(t))


static func _changed(b: Variant, m: Variant, t: Variant) -> Variant:
	return t if t != null and (b == null or m == b or m == null) else m
