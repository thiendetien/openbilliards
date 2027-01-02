# Copyright (c) 2027 Bida Sim fork authors.
#
# packs.gd — the two packs one can buy, once and for good, and what is closed without them. The account
# has them (relay/account.mjs), so they are there on every device. Nothing is closed until they are on
# sale: whoever runs the relay says when (relay/switches.mjs, "shop").
class_name Packs
extends RefCounted

const NAMES := {"table": "Chủ bàn", "all": "Mở khóa tất cả"}
const PRICES := {"table": ["49.000 đ", "$2.99"], "all": ["99.000 đ", "$4.99"], "more": ["50.000 đ", "$1.99"]}     # "more": from the small one to the large one. Where there is a store it tells its own (store.gd)
const GIVES := {
	"table": ["10 bi, 8 bi và đánh đền 3-6-9", "Chơi ở cả 6 phòng", "Tạo phòng có mã, mở bàn ở Sảnh Câu lạc bộ", "Đánh online bao nhiêu trận cũng được", "Tặng 500 xu"],
	"all": ["Mọi thứ trong gói Chủ bàn", "Đủ 18 cây cơ, có 3 cây chỉ gói này mới có", "Đủ 11 màu nỉ", "Đấu máy mức Giỏi và Cao thủ", "Cả 5 giải đấu"],
}
const FREE_GAME := "nine"
const FREE_HALL := "studio"
const FREE_LEVEL := 3              # of the computer
const FREE_CUPS := 2

static var held := ""              # the one the account has; account.gd keeps it


static func on_sale() -> bool:
	return Switches.now()["shop"] and not Wallet.full


## It has been bought, by itself or as part of the large one.
static func bought(which: String) -> bool:
	return held == "all" or held == which


## What is in this pack is open to me.
static func open(which: String) -> bool:
	return not on_sale() or bought(which)


static func name_of(which: String) -> String:
	return Lang.t(NAMES[which])


static func price(which: String) -> String:
	return PRICES["more" if which == "all" and held == "table" else which][int(Lang.english)]


# ---- what is closed -----------------------------------------------------------------
## Each tells which pack it takes, "" for none.
static func for_game(game: String) -> String:
	return "" if game == FREE_GAME or open("table") else "table"


static func for_hall(hall: String) -> String:
	return "" if hall == FREE_HALL or open("table") else "table"


static func for_level(level: int) -> String:
	return "" if level <= FREE_LEVEL or open("all") else "all"


static func for_cup(cup: int) -> String:
	return "" if cup < FREE_CUPS or open("all") else "all"


## The larger of them.
static func most(all: Array) -> String:
	return "all" if "all" in all else "table" if "table" in all else ""
