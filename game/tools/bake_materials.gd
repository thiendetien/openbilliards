# Copyright (c) 2026 Bida Sim fork authors.
#
# bake_materials.gd — writes assets/bake/. The export option "Shader Baker" compiles only the
# shaders of materials it finds as files; this game makes nearly all of its materials in code.
# So here is one of each kind, never loaded by the game, only there to be found.
#   godot --headless --path . --script res://tools/bake_materials.gd
# Run it again after adding a shader, or a StandardMaterial3D with other switches than these.
extends SceneTree

const TO := "res://assets/bake/"


func _init() -> void:
	for f in DirAccess.get_files_at(TO):
		DirAccess.remove_absolute(TO + f)
	var n := 0
	for f in DirAccess.get_files_at("res://shaders"):
		if f.ends_with(".gdshader"):
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/" + f)
			n += _save(m, f.get_basename())
	const OPEN := {"cull_mode": BaseMaterial3D.CULL_DISABLED}
	const FLAT := {"shading_mode": BaseMaterial3D.SHADING_MODE_UNSHADED}
	const INK := {"transparency": BaseMaterial3D.TRANSPARENCY_ALPHA, "vertex_color_use_as_albedo": true}
	var kinds := {
		"plain": {},                                   # table: diamonds and wood parts
		"open": OPEN,                                  # pocket collars, the shell of the lamp
		"glow": FLAT.merged(OPEN),                     # lamps (arena_lamp.gd, studio.gd)
		"ink": FLAT.merged(OPEN).merged(INK),          # shadow under the rails, the ring of practice
		"dot": FLAT.merged({"no_depth_test": true}),   # coach.gd
	}
	for k: String in kinds:
		var m := StandardMaterial3D.new()
		for p: String in kinds[k]:
			m.set(p, kinds[k][p])
		n += _save(m, "std_" + k)
	# the words printed in 3D: their materials are made by the engine, so it wants the nodes
	var top := Node3D.new()
	top.name = "Words"
	for filter in [BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC]:
		var l := Label3D.new()
		l.texture_filter = filter
		top.add_child(l)
		l.owner = top
	var scene := PackedScene.new()
	scene.pack(top)
	assert(ResourceSaver.save(scene, TO + "words.tscn") == OK)
	top.free()
	print(n, " materials")
	quit()


func _save(m: Material, id: String) -> int:
	assert(ResourceSaver.save(m, TO + id + ".tres") == OK)
	return 1
