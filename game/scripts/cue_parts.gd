# Copyright (c) 2026 Bida Sim fork authors.
#
# cue_parts.gd — the playing cues there are, which of them the player has and which one is
# in use, and how they play. A cue is one thing, taken as it is (cue_shop.gd). The more stars,
# the lighter its front end, and the less the cue ball leaves the line of the cue on a shot
# with side spin (cues.rs, SHAFT_END). Power and spin are the same for all.
class_name CueParts
extends RefCounted

const STEEL := Color(0.75, 0.76, 0.78)
const BRASS := Color(0.86, 0.64, 0.28)
const PLAIN := "ebony"             # everybody has it; also the computer's
const EVEN := "lotus"              # in ranked play every cue plays like this one, whatever it looks like

# From the plainest up. id (saved, and its pictures: tools/cues.py), name, shaft, metal, stars 1 to 10.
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
const WOUND := ["ebony", "night", "gold"]      # with linen round the handle, the others have leather or none
const SHAFTS := {                  # to look at only
	"maple": "Ngọn gỗ phong", "curly": "Ngọn phong vân sóng", "ash": "Ngọn tần bì", "roasted": "Ngọn phong nung",
	"spliced": "Ngọn phong ghép 8 mảnh", "forged": "Ngọn carbon vân đá", "carbon": "Ngọn carbon dệt",
}
# what the front of it weighs on the ball [kg], with one star and with ten
const END_1 := 0.0070
const END_10 := 0.0045
const TIP_CURVE := 0.0106          # [m]
const MASS := 0.567                # 20 oz [kg]


## {id, name, shaft, metal, stars}; the plain one if there is no such cue.
static func cue(id: String) -> Dictionary:
	for c in CUES:
		if c[0] == id:
			return {"id": c[0], "name": c[1], "shaft": c[2], "metal": c[3], "stars": c[4]}
	return cue(PLAIN)


static func name_of(id: String) -> String:
	return Lang.t(cue(id)["name"])


static func stars_of(id: String) -> int:
	return cue(id)["stars"]


static func picture(part: String, id: String) -> String:
	return "res://assets/cues/%s_%s.webp" % [part, id]


static func owned(id: String) -> bool:
	return Wallet.owned("cue", id)


## The one in use. Somebody who had put one together from parts gets the cue most of it came from.
static func chosen() -> String:
	var id: String = GameSettings.read("cue/fore", "")
	if not CUES.any(func(c): return c[0] == id):
		id = GameSettings.read("table/cue")
	id = cue(id)["id"]
	return id if owned(id) else PLAIN


static func choose(id: String) -> void:
	GameSettings.write("cue/fore", "")
	GameSettings.write("table/cue", id)


## For PoolSim.fit_cue.
static func fit(sim: PoolSim, id: String) -> void:
	sim.fit_cue(lerpf(END_1, END_10, (stars_of(id) - 1) / 9.0), TIP_CURVE, 1.0, MASS)
