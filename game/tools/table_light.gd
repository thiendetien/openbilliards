# Copyright (c) 2026 Bida Sim fork authors.
#
# table_light.gd — takes the whole table to Blender to have its light worked out, and back
# as one mesh with a second set of UVs for the light map. After a change to the table:
#   godot --headless --path . --script res://tools/table_light.gd -- out <dir> arch
#   blender -b --python tools/blender/table_light.py -- <dir> arch [shades]      -> <dir>/light_arch*.npy, then table_light_pack.py
#   godot --headless --path . --script res://tools/table_light.gd -- in <dir> arch   -> assets/table/lit_arch.res
# For the other tables (build_table_modern.py) copy cloth_uv.bin, lip_uv.bin and cushions_uv.bin of "arch"
# into <dir> before the bake: their cloth is the same, so it keeps the light of light_arch_*_cloth.webp.
extends SceneTree

const BUILT := ["cloth", "lip", "walls", "cushions"]       # what TableBuilder.build adds, in its order

var parts := {}                # name: {"v", "n", "c", "uv"}, world space, three corners to a triangle


func _init() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	gather(a[2])
	if a[0] == "out":
		DirAccess.make_dir_recursive_absolute(a[1])
		for id: String in parts:
			for k in ["v", "n"]:
				var f := FileAccess.open("%s/%s_%s.bin" % [a[1], id, k], FileAccess.WRITE)
				f.store_buffer((parts[id][k] as PackedVector3Array).to_byte_array())
	else:
		back(a[1], a[2])
	quit()


func gather(model: String) -> void:
	var top := Node3D.new()
	root.add_child(top)
	var k := Node3D.new()
	k.rotation.x = -PI * 0.5
	top.add_child(k)
	var sim := PoolSim.new()
	sim.new_rack_on(load("res://scripts/main.gd").TABLE_ID, 1)
	TableBuilder.build(k, JSON.parse_string(sim.table_json()), Color.WHITE, false)
	for i in BUILT.size():
		take(BUILT[i], k.get_child(i))
	var shell: Node3D = (load("res://assets/table/table_%s.glb" % model) as PackedScene).instantiate()
	top.add_child(shell)
	for mi: MeshInstance3D in shell.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			take(mi.mesh.surface_get_material(s).resource_name, mi, s)


func take(id: String, mi: MeshInstance3D, s := 0) -> void:
	var g := mi.mesh.surface_get_arrays(s)
	var at := mi.global_transform
	var turn := at.basis.inverse().transposed()
	if not parts.has(id):
		parts[id] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "uv": PackedVector2Array()}
	var p: Dictionary = parts[id]
	var v: PackedVector3Array = g[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = g[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = g[Mesh.ARRAY_INDEX] if g[Mesh.ARRAY_INDEX] else PackedInt32Array(range(v.size()))
	for i in idx:
		p["v"].append(at * v[i])
		p["n"].append((turn * n[i]).normalized())
		p["c"].append(g[Mesh.ARRAY_COLOR][i] if g[Mesh.ARRAY_COLOR] else Color.WHITE)
		p["uv"].append(g[Mesh.ARRAY_TEX_UV][i] if g[Mesh.ARRAY_TEX_UV] else Vector2.ZERO)


func back(dir: String, model: String) -> void:
	var mesh := ArrayMesh.new()
	for id: String in parts:
		var p: Dictionary = parts[id]
		var uv2 := FileAccess.get_file_as_bytes("%s/%s_uv.bin" % [dir, id]).to_float32_array()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in p["v"].size():
			st.set_normal(p["n"][i])
			st.set_uv(p["uv"][i])
			st.set_uv2(Vector2(uv2[i * 2], uv2[i * 2 + 1]))
			st.add_vertex(p["v"][i])
		st.index()
		st.commit(mesh)
		mesh.surface_set_name(mesh.get_surface_count() - 1, id)
	ResourceSaver.save(mesh, "res://assets/table/lit_%s.res" % model, ResourceSaver.FLAG_COMPRESS)
	print("lit_%s: %d surfaces" % [model, mesh.get_surface_count()])
