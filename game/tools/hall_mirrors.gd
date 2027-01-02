# Copyright (c) 2026 Bida Sim fork authors.
#
# hall_mirrors.gd — what the balls mirror of each hall: six pictures taken from the middle
# of the bed with the table, the balls and the lamp away (ball.gdshader draws the lamp).
# Again after a change to a hall:
#   godot --path . --script res://tools/hall_mirrors.gd [-- hall ...]      -> assets/halls/around_*.webp
extends "res://tools/hall_pictures.gd"

const SIZE := 256
# in the order of a cube map: +x, -x, +y, -y, +z, -z; where to look, what is up
const FACES := [[Vector3.RIGHT, Vector3.UP], [Vector3.LEFT, Vector3.UP], [Vector3.UP, Vector3.FORWARD],
	[Vector3.DOWN, Vector3.BACK], [Vector3.BACK, Vector3.UP], [Vector3.FORWARD, Vector3.UP]]


func _init() -> void:
	await process_frame
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(SIZE * 2, SIZE * 2)
	await build()
	main.kroot.visible = false
	cam.fov = 90.0
	for id: String in wanted():
		enter(id)
		model.visible = false
		if hall is Hall:
			hall.seen_from(2.0)        # without a lamp that hangs low
		var strip := Image.create(SIZE * 6, SIZE, false, Image.FORMAT_RGB8)
		for i in 6:
			cam.look_at_from_position(Vector3(0, 0.05, 0), Vector3(0, 0.05, 0) + FACES[i][0], FACES[i][1])
			var img := await shot()
			img.convert(Image.FORMAT_RGB8)
			img.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
			img.flip_x()               # a cube map is looked at from outside
			strip.blit_rect(img, Rect2i(0, 0, SIZE, SIZE), Vector2i(i * SIZE, 0))
		strip.save_webp("res://assets/halls/around_%s.webp" % id, true, 0.92)
	main.free()
	quit()
