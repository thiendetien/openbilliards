# Copyright (c) 2026 Bida Sim fork authors.
#
# rivals.gd — the people one meets in the cups: their face, the cue they bring and what they say. Pool
# players are never solemn: they make out that they are rusty, and tease once it is over. They
# speak before a match and between racks, never while somebody is aiming.
class_name Rivals
extends RefCounted

# name: [picture, cue (CueParts.CUES), the words they come with]
const ALL := {
	"Tư Râu": ["tu_rau", "brocade", "Anh lâu rồi không chơi."],
	"Út Lì": ["ut_li", "mahogany", "Thua là em đòi gỡ đấy nhé."],
	"Hải Đêm": ["hai_dem", "night", "Nhanh nhé, chị còn về ngủ."],
	"Minh Kính": ["minh_kinh", "azure", "Hôm nay anh quên kính xịn ở nhà."],
	"Tám Thợ": ["tam_tho", "ash", "Anh mới tan làm, tay còn run."],
	"Khoa Lặng": ["khoa_lang", "ebony", "Ừ."],
	"Bình Gió": ["binh_gio", "lagoon", "Anh tiện đường ghé chơi thôi."],
	"Dũng Chậm": ["dung_cham", "emerald", "Cứ từ từ, anh không vội."],
	"Long Xoáy": ["long_xoay", "lava", "Đánh chơi thôi, đừng căng."],
	"Phúc Băng": ["phuc_bang", "lotus", "Chị toàn đánh ăn may ấy mà."],
	"Quân Cắt": ["quan_cat", "amethyst", "Đúng bàn nhà anh rồi."],
	"Sáu Phấn": ["sau_phan", "bronze_drum", "Chị toàn ngồi xem thôi, nhẹ tay nhé."],
	"Trí Tính": ["tri_tinh", "royal", "Anh tính rồi, chắc anh thua."],
	"Vinh Kéo": ["vinh_keo", "jade", "Cả tháng nay anh có cầm cơ đâu."],
	"Nam Đẩy": ["nam_day", "carved", "Hay là chấp anh một ván?"],
}
# when they have met before: the last time they beat the player, or the player them
const AHEAD := ["Lại gặp em à?", "Lần này cố lên nhé.", "Chưa tài đâu!"]
const BEHIND := ["Lần trước đau tay thôi.", "Hôm nay khác đấy nhé.", "Lần trước rùa thế!"]
# after a rack
const WON := ["Được chưa, được chưa?", "Chưa tài đâu!", "Đúng bàn nhà!", "Khạc chưa?"]
const LOST := ["Rùa thế!", "Ông giời có mắt cả đấy!", "Đánh thế mà bảo lâu không đánh.", "Đỏ thôi!"]
# after the match
const THROUGH := ["Về tập thêm đi em ơi.", "Bi em ơi!", "Cố lên, suýt nữa thôi."]
const OUT := ["Lạy bố!", "Chịu chết bi-a.", "Đánh hay. Khen đấy!", "Đánh thế này phải chấp anh thôi."]


static func known(who: String) -> bool:
	return who in ALL


static func face(who: String) -> Texture2D:
	return load("res://assets/rivals/%s.webp" % ALL[who][0])


static func head(who: String) -> Texture2D:
	return load("res://assets/rivals/%s_head.webp" % ALL[who][0])


## What they play with. Whoever stands in the final holds the best cue the cup gives.
static func cue_of(who: String, cup: int, round_no: int) -> String:
	if round_no == Cup.ROUNDS.size() - 1:
		return Cup.CUPS[cup]["cues"][-1]
	return ALL[who][1] if known(who) else CueParts.PLAIN


static func pick(from: Array, n: int) -> String:
	return Lang.t(from[posmod(n, from.size())])


## Before a match. `met`: [matches the player won against them, lost, who won the last: 0 the player].
static func greeting(who: String, met: Array) -> String:
	if met[0] + met[1] == 0:
		return Lang.t(ALL[who][2])
	return pick(BEHIND if met[2] == 0 else AHEAD, met[0] + met[1])
