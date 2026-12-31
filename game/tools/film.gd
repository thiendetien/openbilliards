# Copyright (c) 2026 Bida Sim fork authors.
#
# film.gd — from what `street.py -- film <dir>` wrote (seen.npy turned to seen.bin by film.py):
#   lut.png  -> assets/street/film.res   light in, what a surface has to write out: developed as
#                                        Blender does it, then the engine's own tonemapper undone
#   seen.bin -> assets/street/seen.res   the light of the hall all around, for what mirrors it
# godot --headless --path . --script res://tools/film.gd -- <dir>
extends SceneTree



func _init() -> void:      # as plain strips: textures made without a screen would be saved empty
	var dir: String = OS.get_cmdline_user_args()[0]
	for it: Array in [["lut", "film", 48, 48], ["seen", "seen", 256, 6]]:
		var img := Image.create_from_data(it[2], it[2] * it[3], false, Image.FORMAT_RGBAH, FileAccess.get_file_as_bytes("%s/%s.bin" % [dir, it[0]]))
		print(it[1], " ", error_string(ResourceSaver.save(img, "res://assets/street/%s.res" % it[1], ResourceSaver.FLAG_COMPRESS)))
	quit()
