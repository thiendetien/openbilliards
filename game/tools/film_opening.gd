# Copyright (c) 2026 Bida Sim fork authors.
#
# film_opening.gd — shoots the opening film once, at the Ultra level, for every device to play:
#   sh tools/film_opening.sh                                   -> assets/film/
# (or stills of it:  godot --path . --script res://tools/film_opening.gd -- still <folder> <hall> [take:share ...])
# The takes, the strokes and the clock are the game's own (intro.gd, film_shots.gd, main.gd _film_frame).
# Every picture is the mean of several moments, as on a real film: what is fast is drawn out, not torn.
# The bars, the name of the game, the song and the knocks of the balls are not on it: intro.gd adds them.
extends "res://tools/hall_pictures.gd"

const CLOTH := "light_grey"
const SIZE := Vector2i(2560, 1440)
const FINER := 1.5                 # drawn so much larger, then shrunk
const RATE := 60
const MOMENTS := 24                # a picture is made of the first SHUTTER of so many
const SHUTTER := 8
const LIE := 2                     # how the balls are turned
const SOFT := 0.15                 # what is out of focus
const GLOSS := 0.3                 # of the black wood: with all of it the lamp is a heap of scratches there

var intro := Intro.new()


func _init() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	var level: String = GameSettings.read("video/graphics")
	GameSettings.write("video/graphics", "ultra")
	root.borderless = true
	root.size = SIZE
	await build()
	_set_up(a[2])
	for i in 5:
		await process_frame
	root.size = SIZE
	root.position = Vector2i(9000, 0)            # out of the way
	GameSettings.apply_graphics(root, env, lamp)
	root.scaling_3d_scale = FINER
	RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_HIGH, true)
	enter(a[2])
	dress(CLOTH)
	TableBuilder.set_gloss(float(OS.get_environment("GLOSS")) if OS.has_environment("GLOSS") else GLOSS)
	GameSettings.write("video/graphics", "ultra")
	if a[0] == "still":
		for s in a.slice(3):
			var take := s.get_slice(":", 0)
			_at(take, float(s.get_slice(":", 1)) * Intro.TAKES[take]["t"])
			(await shot()).save_png("%s/%s_%s.png" % [a[1], a[2], s.replace(":", "_").replace(" ", "-")])
	else:
		await _shoot(a[1], a[3], float(a[4]), float(a[5]))
	GameSettings.write("video/graphics", level)
	main.free()
	quit()


func _set_up(hall_id: String) -> void:
	main.cam = cam
	main.env = env
	main.film = film
	main.cue = CueStick.new()
	main.kroot.add_child(main.cue)
	main.cloth_index = ClothPicker.index_of(CLOTH)
	main.table_half = main.TABLE_HALF
	main.sim.new_rack_on(main.TABLE_ID, FilmShots.RACK)
	seed(int(OS.get_environment("SEED")) if OS.has_environment("SEED") else LIE)
	main._reset_orientation()
	main._apply_samples(main.sim.rest_samples())
	film.lay(main.ball_nodes[main.ball_ids.find(1)].position, main.ball_nodes[main.ball_ids.find(2)].position)
	main._shots = FilmShots.new(main.TABLE_ID)
	main.ball_base[main.ball_ids.find(9)] = FilmShots.nine_up(main.kroot.quaternion)
	main.intro.free()
	main.intro = intro
	root.add_child(intro)
	intro.shoot("opening", main.HALL_DEPTH[hall_id])


## The table as it is `at` seconds into a take.
func _at(take: String, at: float) -> void:
	intro.turn_to(take, at)
	main._film_frame()
	var lens := cam.attributes as CameraAttributesPractical
	if lens:
		lens.dof_blur_amount = SOFT * root.scaling_3d_scale      # (it counts in pixels)
	main._mirror_balls()
	hall.seen_from(0.0)


## The pictures from `from` to `to` [s of the film] through a pipe into ffmpeg, which makes one of
## SHUTTER of them and keeps them as they are, in `out`.
func _shoot(out: String, ffmpeg: String, from: float, to: float) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var pipe := OS.execute_with_pipe(ffmpeg, ["-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "%dx%d" % [SIZE.x, SIZE.y],
		"-r", str(RATE * SHUTTER), "-i", "-", "-vf", "tmix=frames=%d,select=not(mod(n+1\\,%d))" % [SHUTTER, SHUTTER], "-r", str(RATE),
		"-c:v", "libx264", "-preset", "veryfast", "-crf", "6", "-pix_fmt", "yuv420p", out])
	var into: FileAccess = pipe["stdio"]
	for k in range(roundi(from * RATE), roundi(to * RATE)):
		var at := (k + 0.001) / RATE
		var i := 0
		var reel: Array = Intro.REELS["opening"]
		while at >= Intro.TAKES[reel[i]]["t"]:
			at -= Intro.TAKES[reel[i]]["t"]
			i += 1
		for m in SHUTTER:
			_at(reel[i], minf(at + float(m) / (MOMENTS * RATE), Intro.TAKES[reel[i]]["t"] - 0.0001))
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			into.store_buffer(img.get_data())
	into.close()
	while OS.is_process_running(pipe["pid"]):
		await create_timer(0.1).timeout
	print("shot ", out, ": ", pipe["stderr"].get_as_text())
