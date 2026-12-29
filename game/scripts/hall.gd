# Copyright (c) 2026 Bida Sim fork authors.
#
# hall.gd — what the halls made in Blender have in common: every piece gets its material, and
# what hangs over the table is not there for a camera that has gone up among it.
class_name Hall
extends Node3D

const OPEN := 3.3              # a camera this high above the floor looks through the ceiling [m]

var _over := {}                # what hangs there: from how high up it is gone


## `dress`: a material for each piece, by name. `over`: the pieces above the table, and the
## height of the camera at which each goes.
func wear(set_scene: Node3D, dress: Dictionary, over: Dictionary) -> void:
	add_child(set_scene)
	for id: String in dress:
		var mi := set_scene.find_child(id, true, false) as MeshInstance3D
		mi.material_override = dress[id]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if over.has(id):
			_over[mi] = over[id]


## `height` of the camera above the floor.
func seen_from(height: float) -> void:
	for mi: MeshInstance3D in _over:
		mi.visible = height < _over[mi]
