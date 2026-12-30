# Copyright (c) 2026 Bida Sim fork authors.
#
# app_icon.gd — the app's icon: the game's own 9 ball on its own cloth, with the corners
# taken into the dark. Nothing painted, no outside picture:
#   godot --path . --script res://tools/app_icon.gd      -> assets/icon.png
extends "res://tools/hall_pictures.gd"

const EYE := Vector3(0.045, 0.135, 0.29)
const FINE := 4                    # the paint of the ball, larger than in play


func _init() -> void:
	await process_frame
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(2048, 2048)
	await build()
	film.visible = false
	enter("hanoi")
	dress("tournament_blue")
	await _nine()
	# no lamp on it: small on a home screen its white bars are all one sees
	(main.ball_nodes[main.ball_ids.find(9)].material_override as ShaderMaterial).set_shader_parameter("lamps", 0.0)
	await _take("res://assets/icon.png", 13.2, Vector3(0, 0.0265, 0), Vector2i(1024, 1024), 0.34, 0.74, 0.72)
	main.free()
	quit()


## Only the 9 on the table, its number to the camera, a little askew.
func _nine() -> void:
	for i in main.ball_nodes.size():
		main.ball_nodes[i].visible = main.ball_ids[i] == 9
		main.ball_shadows[i].visible = false
	var n: MeshInstance3D = main.ball_nodes[main.ball_ids.find(9)]
	n.position = Vector3(0, 0, main.ball_r)
	_face(9, EYE + Vector3(-0.045, -0.045, 0), -12)
	var sh: Node3D = main.ball_shadows[main.ball_ids.find(9)]
	sh.position = Vector3(0, 0, 0.0004)
	sh.visible = true
	await _fine()
	var m: ShaderMaterial = n.material_override
	m.set_shader_parameter("count", 0)

	# the hall in it only as colour and light: no words the wrong way round in the number
	var sides: Array[Image] = []
	var hall_map := BallTextures.hall("hanoi")
	for i in 6:
		var img := hall_map.get_layer_data(i)
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()
		var size := img.get_size()
		img.resize(10, 10, Image.INTERPOLATE_LANCZOS)
		img.resize(size.x, size.y, Image.INTERPOLATE_CUBIC)
		img.generate_mipmaps()
		sides.append(img)
	var soft := Cubemap.new()
	soft.create_from_images(sides)
	m.set_shader_parameter("hall", soft)


## A picture, darker from `from` to `to` (distance from the middle, in heights) by `much`.
func _take(path: String, fov: float, at: Vector3, size: Vector2i, from: float, to: float, much: float) -> void:
	cam.look_at_from_position(EYE, at)
	cam.fov = fov
	var img := await shot()
	# the window may not have become as large as asked: what is too wide or too high goes
	var s := img.get_size()
	var part := Vector2i(mini(s.x, s.y * size.x / size.y), mini(s.y, s.x * size.y / size.x))
	img = img.get_region(Rect2i((s - part) / 2, part))
	img.convert(Image.FORMAT_RGB8)             # the App Store takes no icon with transparency
	img.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	for y in size.y:
		for x in size.x:
			var d := Vector2(x + 0.5 - size.x * 0.5, y + 0.5 - size.y * 0.48).length() / size.y
			if d > from:
				img.set_pixel(x, y, img.get_pixel(x, y) * (1.0 - much * smoothstep(from, to, d)))
	img.save_png(path)
	print(path, " ", img.get_size(), " from ", part)


## Rounder balls with sharper paint than in play, for a close look.
func _fine() -> void:
	var layers: Array[Image] = []
	for id in 16:
		var vp := SubViewport.new()
		vp.size = Vector2i(BallTextures.W, BallTextures.H) * FINE
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		vp.msaa_2d = Viewport.MSAA_4X
		var c := Control.new()
		c.scale = Vector2.ONE * FINE
		vp.add_child(c)
		BallTextures._paint(c, id)
		top.add_child(vp)
		for i in 2:
			await RenderingServer.frame_post_draw
		var paint := vp.get_texture().get_image()
		paint.generate_mipmaps()
		layers.append(paint)
		vp.queue_free()
	var paints := Texture2DArray.new()
	paints.create_from_images(layers)
	var mesh := SphereMesh.new()
	mesh.radius = main.ball_r
	mesh.height = main.ball_r * 2.0
	mesh.radial_segments = 192
	mesh.rings = 96
	for n in main.ball_nodes:
		n.mesh = mesh
		(n.material_override as ShaderMaterial).set_shader_parameter("paints", paints)


## The number of a ball towards a place, turned by `tilt` degrees about that line.
func _face(id: int, to: Vector3, tilt: float) -> void:
	var n: Node3D = main.ball_nodes[main.ball_ids.find(id)]
	var x := (to - n.global_position).normalized()
	var z := x.cross(Vector3.UP).normalized()
	n.global_basis = Basis(x, deg_to_rad(tilt)) * Basis(x, z.cross(x), z)
