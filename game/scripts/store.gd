# Copyright (c) 2027 Bida Sim fork authors.
#
# store.gd — buying a pack (packs.gd) at the App Store (crates/pool-godot/src/app_store.rs). Apple takes
# the money and gives a number; the relay asks Apple about that number and puts the pack into the account
# (relay/store.mjs). Until it has, the purchase stays open and is told again: nobody pays for nothing
# because the network went away. The account owns the one there is.
class_name Store
extends Node

signal changed                     # prices have come, something is on its way, or it is over

const IDS := {"table": "vn.thien.bidasim.table", "all": "vn.thien.bidasim.all", "more": "vn.thien.bidasim.upgrade"}      # at App Store Connect
const AGAIN := 20.0                # a purchase the relay could not look at is told again [s]

var prices := {}                   # id: as Apple writes it
var busy := false
var trouble := ""                  # what went wrong last, or what else there is to say
var account: Account
var _shop: RefCounted              # AppStore; null where there is none
var _able := false
var _open := []                    # purchases the relay has not put into the account yet
var _asking := false
var _restoring := false
var _wait := 0.0
var _look := 0.0


func _init(p_account: Account) -> void:
	account = p_account
	process_mode = PROCESS_MODE_ALWAYS
	if ClassDB.class_exists("AppStore"):      # (only in the library for iOS)
		_shop = ClassDB.instantiate("AppStore")


func _ready() -> void:
	set_process(_shop != null)
	if _shop:
		_able = _shop.start()


## There is a store here at all.
func here() -> bool:
	return _shop != null


## Which of IDS one pays for to get this pack.
static func item(which: String) -> String:
	return "more" if which == "all" and Packs.held == "table" else which


## What it costs, as the store says, or else about.
func price(which: String) -> String:
	return prices.get(IDS[item(which)], Packs.price(which))


func can_buy(which: String) -> bool:
	return _able and not busy and _open.is_empty() and prices.has(IDS[item(which)])


## The page with the packs has been opened.
func look() -> void:
	trouble = ""
	if _able and prices.size() < IDS.size():
		_shop.ask(PackedStringArray(IDS.values()))


func buy(which: String) -> void:
	if not can_buy(which):
		return
	trouble = ""
	busy = _shop.buy(IDS[item(which)])
	changed.emit()


## For who has bought on another device, or before they had this account.
func restore() -> void:
	if not _able or busy:
		return
	trouble = ""
	busy = true
	_restoring = true
	_shop.restore()
	changed.emit()


func _process(delta: float) -> void:
	_wait -= delta
	_look -= delta
	if _look > 0.0:
		return
	_look = 0.25
	for what: String in _shop.news():
		hear(what)
	if not _open.is_empty() and not _asking and _wait <= 0.0 and account.state == Account.IN:
		_tell(_open[0])


func hear(what: String) -> void:
	var parts := what.split(" ", true, 2)
	match parts[0]:
		"price":
			prices[parts[1]] = parts[2]
		"bought":
			if not parts[1] in _open:
				_open.append(parts[1])
			_wait = 0.0
			return
		"waiting":
			busy = false
			trouble = Lang.t("Đang chờ người lớn đồng ý. Xong là gói tự mở.")
		"closed":
			_over()
		"failed":
			_over(Lang.t("Chưa mua được, chưa mất tiền. Thử lại sau nhé."))
		"restored":
			if _open.is_empty() and not _asking:
				_over("" if Packs.held != "" else Lang.t("Tài khoản Apple này chưa mua gói nào."))
			_restoring = false
	changed.emit()


func _over(why := "") -> void:
	busy = false
	_restoring = false
	trouble = why


## Has the relay look at a purchase.
func _tell(number: String) -> void:
	_asking = true
	account.bought(number, func(status: int, r: Dictionary):
		_asking = false
		if status == 200 or status == 409:
			_open.erase(number)
			_shop.finish(number)
			if _open.is_empty():
				_over(Lang.t("Gói này đang ở một tài khoản Bida Sim khác.") if r.get("why") == "other" and Packs.held == "" else "")
		else:
			_wait = AGAIN
			busy = false
			trouble = Lang.t("Đã trả tiền nhưng chưa báo được cho máy chủ. Có mạng là gói tự mở, không cần mua lại.")
		changed.emit())
