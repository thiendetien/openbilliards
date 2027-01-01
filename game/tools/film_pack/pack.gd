# Copyright (c) 2026 Bida Sim fork authors.
#
# pack.gd — shows a band of a film, all its width from <top> down, picture by picture to the movie writer of the engine (film_opening.sh):
#   godot --path tools/film_pack --write-movie out.ogv --fixed-fps 60 -- <ffmpeg> <film> <width> <height> <top>
extends TextureRect

var pipe: Dictionary
var n := 0
var big := Vector2i.ZERO          # of the film packed: that of the project (override.cfg)

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	big = Vector2i(ProjectSettings.get_setting("display/window/size/viewport_width"), ProjectSettings.get_setting("display/window/size/viewport_height"))
	size = big
	pipe = OS.execute_with_pipe(a[0], ["-v", "error"] + Array(a).slice(5) + ["-i", a[1], "-vf", "scale=in_range=tv:out_range=pc:in_color_matrix=bt601:w=%s:h=%s:flags=lanczos,crop=%d:%d:0:%s" % [a[2], a[3], big.x, big.y, a[4]], "-f", "rawvideo", "-pix_fmt", "rgb24", "-"])


func _process(_d: float) -> void:
	var b := PackedByteArray()
	while b.size() < big.x * big.y * 3:          # (a pipe gives what is in it, not what was asked for)
		var more: PackedByteArray = pipe["stdio"].get_buffer(big.x * big.y * 3 - b.size())
		b.append_array(more)
		if more.is_empty() and not OS.is_process_running(pipe["pid"]):
			break
	if b.size() < big.x * big.y * 3:
		print("C packed ", n, " ", pipe["stderr"].get_as_text())
		get_tree().quit()
		return
	n += 1
	texture = ImageTexture.create_from_image(Image.create_from_data(big.x, big.y, false, Image.FORMAT_RGB8, b))
