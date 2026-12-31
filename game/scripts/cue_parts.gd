# Copyright (c) 2026 Bida Sim fork authors.
#
# cue_parts.gd — what a playing cue is put together from in the workshop (workshop.gd):
# which parts there are, which of them the player has, and what they change about a shot.
# Only the shaft, the tip and the weight do; the rest is looks. All of those three are
# there from the start, so that a prize is never an advantage.
class_name CueParts
extends RefCounted

const STEEL := Color(0.75, 0.76, 0.78)
const BRASS := Color(0.86, 0.64, 0.28)

const SLOTS := [
	["cue", "Cả cây"], ["shaft", "Ngọn"], ["tip", "Tẩy"], ["fore", "Chuôi trên"],
	["wrap", "Tay cầm"], ["sleeve", "Chuôi dưới"], ["ring", "Khoen"], ["weight", "Nặng nhẹ"],
]
const LOOKS := ["fore", "wrap", "sleeve", "ring"]      # a whole cue brings these, and its shaft

# Whole cues, from the plainest up. id (saved), name, the shaft it comes with, its metal, and
# its stars, 1 to 10: how much work is in it. They say nothing about how it plays.
const CUES := [
	["ebony", "Gỗ mun", "maple", STEEL, 1],
	["mahogany", "Gụ đỏ", "maple", BRASS, 2],
	["azure", "Mũi lam", "curly", STEEL, 2],
	["emerald", "Mũi lục", "curly", BRASS, 3],
	["night", "Xanh đêm", "maple", STEEL, 3],
	["ash", "Tro bạc", "ash", STEEL, 4],
	["lagoon", "Lam ngọc", "maple", STEEL, 4],
	["lotus", "Sen vàng", "maple", BRASS, 5],
	["lava", "Dung nham", "forged", STEEL, 5],
	["amethyst", "Thạch anh tím", "forged", BRASS, 6],
	["brocade", "Thổ cẩm", "maple", STEEL, 6],
	["jade", "Ngọc lục", "carbon", STEEL, 7],
	["bronze_drum", "Trống đồng", "roasted", BRASS, 7],
	["royal", "Hoàng gia", "spliced", BRASS, 8],
	["abalone", "Lông vũ xà cừ", "carbon", STEEL, 8],
	["carved", "Rồng khắc", "curly", STEEL, 9],
	["gold", "Hắc kim", "carbon", BRASS, 9],
	["dragon", "Rồng lửa", "curly", BRASS, 10],
]
# end: what the front of it weighs on the ball [kg]; the lighter, the less the cue ball
# leaves the line of the cue on a shot with side spin (cues.rs, SHAFT_END)
const SHAFTS := [
	{"id": "maple", "name": "Gỗ phong", "end": 0.0070, "about": "Cân bằng, bạt vừa phải"},
	{"id": "curly", "name": "Phong vân sóng", "end": 0.0070, "about": "Đánh như gỗ phong, vân đẹp hơn"},
	{"id": "ash", "name": "Tần bì", "end": 0.0078, "about": "Thớ to, bạt nhiều hơn gỗ phong"},
	{"id": "roasted", "name": "Phong nung", "end": 0.0063, "about": "Khô và nhẹ, bạt ít hơn một chút"},
	{"id": "spliced", "name": "Phong ghép 8 mảnh", "end": 0.0056, "about": "Rỗng đầu, bạt ít"},
	{"id": "forged", "name": "Carbon vân đá", "end": 0.0050, "about": "Carbon, bạt rất ít", "gloss": 0.8},
	{"id": "carbon", "name": "Carbon dệt", "end": 0.0045, "about": "Bạt ít nhất khi đánh áp phê", "gloss": 0.8},
]
# curve: radius of its dome [m]; the rounder, the more spin. power: × ball speed
const TIPS := [
	{"id": "soft", "name": "Mềm", "curve": 0.0086, "power": 0.975, "color": Color(0.20, 0.30, 0.42), "about": "Mài tròn, áp phê nhiều nhất, lực nhẹ hơn"},
	{"id": "medium_soft", "name": "Mềm vừa", "curve": 0.0095, "power": 0.988, "color": Color(0.52, 0.36, 0.22), "about": "Thêm chút áp phê"},
	{"id": "medium", "name": "Vừa", "curve": 0.0106, "power": 1.0, "color": Color(0.40, 0.29, 0.21), "about": "Cân bằng"},
	{"id": "hard", "name": "Cứng", "curve": 0.0117, "power": 1.018, "color": Color(0.30, 0.13, 0.09), "about": "Bi đi nhanh hơn, áp phê ít hơn"},
	{"id": "extra_hard", "name": "Rất cứng", "curve": 0.0128, "power": 1.035, "color": Color(0.09, 0.08, 0.08), "about": "Lực mạnh nhất, áp phê ít nhất"},
]
const WEIGHTS := [
	{"id": "18", "name": "18 oz", "mass": 0.510, "about": "510 g, đẩy nhanh tay"},
	{"id": "19", "name": "19 oz", "mass": 0.539, "about": "539 g"},
	{"id": "20", "name": "20 oz", "mass": 0.567, "about": "567 g, nặng tiêu chuẩn"},
	{"id": "21", "name": "21 oz", "mass": 0.595, "about": "595 g, đầm tay, lực mạnh hơn"},
]
# Parts beside those of the whole cues
const WOODS := [["birds", "Phong mắt chim"], ["cocobolo", "Cẩm lai"], ["zebra", "Gỗ vằn"], ["snakewood", "Gỗ da rắn"], ["purpleheart", "Gỗ tím"]]
const WRAPS := [
	["ebony", "Chỉ đen trắng"], ["night", "Chỉ xanh đêm"], ["gold", "Chỉ kim tuyến"], ["linen_white", "Chỉ ngà"], ["linen_wine", "Chỉ rượu vang"],
	["mahogany", "Da xếp lớp"], ["ash", "Da vảy xám"], ["jade", "Da vảy lục"], ["croc_black", "Da vảy đen"], ["croc_brown", "Da vảy nâu"], ["lizard", "Da kỳ đà"],
	["bronze_drum", "Da nâu trơn"], ["brocade", "Da nâu đỏ"], ["lava", "Da than"], ["lotus", "Da rêu"], ["rubber", "Cao su"],
	["azure", "Gỗ óc chó"], ["emerald", "Gỗ đỏ thẫm"], ["amethyst", "Thạch anh tím"], ["lagoon", "Lam ngọc"], ["abalone", "Lông vũ xà cừ"],
	["royal", "Hoàng gia"], ["dragon", "Rồng lửa"], ["carved", "Rồng khắc"],
]

const POOL_BALL := 0.170097        # [kg]
const BALL_R := 0.028575


## The cue nothing was changed on, which is also the computer's.
static func standard() -> Dictionary:
	return {"shaft": "maple", "tip": "medium", "fore": "ebony", "wrap": "ebony", "sleeve": "ebony", "ring": "ebony", "weight": "20"}


## All there is for a slot: [{id, name, ...}].
static func options(slot: String) -> Array:
	match slot:
		"shaft": return SHAFTS
		"tip": return TIPS
		"weight": return WEIGHTS
		"wrap": return WRAPS.map(func(w): return {"id": w[0], "name": w[1]})
	var out := CUES.map(func(c): return {"id": c[0], "name": c[1], "metal": c[3], "stars": c[4]})
	if slot in ["fore", "sleeve"]:
		out.append_array(WOODS.map(func(w): return {"id": w[0], "name": w[1]}))
	return out


static func part(slot: String, id: String) -> Dictionary:
	var all := options(slot)
	for o in all:
		if o["id"] == id:
			return o
	return all[0]


static func name_of(cue: String) -> String:
	return Lang.t(part("cue", cue)["name"])


## 1 to 10, 0 for a cue of the player's own making.
static func stars_of(cue: String) -> int:
	return part("cue", cue)["stars"] if cue != "" else 0


static func picture(slot: String, id: String) -> String:
	return "res://assets/cues/%s_%s.webp" % [slot, id]


## Parts of a cue that is a prize come with the prize.
static func owned(slot: String, id: String) -> bool:
	return slot in ["shaft", "tip", "weight"] or Cup.owned("cue", id)


## What the player has put together. A part never chosen is that of the cue picked before
## there was a workshop; one that has become a prize not won yet, of the plain one.
static func chosen() -> Dictionary:
	var out := standard()
	var old: String = GameSettings.read("table/cue")
	for slot: String in out:
		var id: String = GameSettings.read("cue/" + slot)
		if id == "" and slot in LOOKS:
			id = old
		elif id == "" and slot == "shaft":
			id = whole(old)["shaft"]
		if options(slot).any(func(o): return o["id"] == id) and owned(slot, id):
			out[slot] = id
	return out


## The parts a whole cue brings.
static func whole(cue: String) -> Dictionary:
	var out := {}
	for c in CUES:
		if c[0] == cue or out.is_empty():
			out = {"shaft": c[2], "fore": c[0], "wrap": c[0], "sleeve": c[0], "ring": c[0]}
	return out


static func choose(slot: String, id: String) -> void:
	var parts := whole(id) if slot == "cue" else {slot: id}
	for s: String in parts:
		GameSettings.write("cue/" + s, parts[s])


## Which whole cue this is, "" for one of the player's own making.
static func cue_of(build: Dictionary) -> String:
	var id: String = build["fore"]
	return id if LOOKS.all(func(s): return build[s] == id) and CUES.any(func(c): return c[0] == id) else ""


## For PoolSim.fit_cue.
static func fit(sim: PoolSim, build: Dictionary) -> void:
	var tip := part("tip", build["tip"])
	sim.fit_cue(part("shaft", build["shaft"])["end"], tip["curve"], tip["power"], part("weight", build["weight"])["mass"])


## [name, how much 0..1, the same for the standard cue]: a bar each. Worked out as the
## kernel does it, for a tip put to the same place at the same hand speed.
static func strengths(build: Dictionary) -> Array:
	var out := []
	var rows := [_measure(build), _measure(standard())]
	for k in [[Lang.t("Lực"), 0, 0.94, 1.055], [Lang.t("Áp phê"), 1, 0.66, 0.80], [Lang.t("Ít bạt"), 2, -0.0092, -0.0036]]:
		out.append([k[0], inverse_lerp(k[2], k[3], rows[0][k[1]]), inverse_lerp(k[2], k[3], rows[1][k[1]])])
	return out


static func _measure(build: Dictionary) -> Array:
	var tip := part("tip", build["tip"])
	var mass: float = part("weight", build["weight"])["mass"]
	return [tip["power"] * (1.0 + POOL_BALL / 0.567) / (1.0 + POOL_BALL / mass),
		1.0 / (1.0 + tip["curve"] / BALL_R), -part("shaft", build["shaft"])["end"]]
