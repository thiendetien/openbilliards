# Copyright (c) 2026 Bida Sim fork authors.
#
# main.gd — the table: kernel rack (PoolSim, Rust), sim-style cue control,
# and real-time playback of the kernel's shot record. Everything physical
# comes from PoolSim; this script only draws and handles input.
#
# Kernel space: metres, z-up, origin at the table centre, +y toward the rack.
# `kroot` is rotated -90 deg about X, so kernel positions/quaternions are used
# verbatim inside it.
#
# Controls — PC (first-person, mouse captured; Esc frees the cursor):
#   mouse X: aim (Shift = fine) · mouse Y: tilt the view
#   hold S + mouse back/forward: stroke — the cue follows the hand 1:1 and
#     strikes with the hand speed when it comes through the ball
#   hold right button (or E) + mouse: tip position on the cue ball (spin) — stays when
#     released; in the middle of a stroke the cue waits where it is meanwhile
#   hold R + mouse Y: cue elevation (floored by the kernel's rail/ball clearance)
#   hold V + mouse: look around the table from the cue ball; release to return
#   while the balls run: mouse X turns the head, mouse Y raises and lowers the view
#   ball in hand: mouse moves the ball, hold the right button (or V) to walk round it
#   wheel: zoom · Tab: overhead view and back, held: straight down until let go · H: help
# Controls — touch: one-finger drag aims (Y tilts the view), cue-ball face and
#   elevation slider bottom-left, stroke pad on the right edge.
#
# Command-line (after `--`): --autoshoot, --screenshot=PATH (--shot_at=S,
#   --noshoot: capture while aiming), --device=ipad|iphone (play it on the PC), --seed=N, --overview, --selftest, --spin=a,b,
#   --elev=DEG, --yaw/--pitch/--dist, --nomodel, --hide=Node,...
extends Node3D

# MENU: nobody plays, the camera drifts round the table · PLACE: ball in hand · WAIT: a question or a result is on screen · EDIT: laying out balls · REPLAY: the last shot again
enum State { AIM, PLAYBACK, PLACE, WAIT, MENU, AI, EDIT, REPLAY }
enum Hand { NONE, ANYWHERE, KITCHEN }

const V_MIN := 0.5
const CUE_NAMES := {"play": "Cơ đánh", "break": "Cơ phá", "jump": "Cơ nhảy"}
const JUMP_ELEV := 40.0
# With the butt up there is no room for a full swing: from the first angle [deg] on the hardest
# stroke gets softer, down to the last number [m/s] at the second angle.
const ARM := [15.0, 45.0, 4.5]
const V_MAX := 9.0
const PLAY_MAX := 6.0          # the playing cue: a hard shot; beyond it is for the break cue
const ELEV_MAX := 80.0
const AIM_UP := 0.20

var sim: PoolSim
var kroot: Node3D
var lamp: ArenaLamp
var hall: Node3D                # Studio | Hanoi | Emerald | Theatre | Club
var intro := Intro.new()
var _hall_id := ""
var table_model: Node3D
var cloth_index := 0           # into ClothPicker.COLORS
var env: Environment
var ball_nodes: Array[Node3D] = []
var ball_shadows: Array[Node3D] = []   # contact shadows on the cloth
var ball_ids: PackedInt32Array
var _all_balls: Array[Node3D] = []     # by number, 0..15; ball_nodes are those of this rack, in the order of ball_ids
var _all_shadows: Array[Node3D] = []
var picker: CallPicker
var call_btn: IconButton
var film := RackFilm.new()     # under a fresh rack until the break is over
var sound: SoundBank
var _last_samples := PackedFloat64Array()   # previous playback frame, for the rolling rumble
var ball_r := 0.028575
var table_len := 2.54
var table_half := Vector2(0.635, 1.27)
var state := State.AIM
var flow: MatchFlow            # the match being played; null: free practice
var ai: AiPlayer
var online: Online
var beside := Beside.new()     # where a friend online is watched from
var watching := false          # the computer is at the table, or a friend on another device
var practice: Practice
var marks: AimMarks
var editor: LayoutEditor
var replay: Replay
var in_cup := false   # this match belongs to the cup under way (cup.gd)
var rival_cue := CueParts.PLAIN   # what the opponent brings: to look at, it strikes as the plain one does
var stats: Stats   # null when the match does not count
var earnings := Earnings.new()
var shot_base: Array[Quaternion] = []   # ball_base when the last shot was struck
var _shot_theta := 0.0
var replay_btn: IconButton
var _past := []                # practice: how each shot of this rack was set up, for "Đánh lại"
var helped := false            # practice: a shot taken again, or an aid shown: no record
var _rush := 0.0               # "Tua": how many times faster the balls run
var ui: GameUi
var menu: GameMenu
var hud_layer: CanvasLayer
var _steady := Steady.new()
var _slow_for := 0.0           # seconds spent below a playable frame rate
var hand := Hand.NONE          # the shooter may still move the cue ball
var _place_want := Vector2.ZERO
var ball_base: Array[Quaternion] = []   # how each ball lay when the current shot began
var show_stats := false        # F3: fps and shot numbers
var push_btn: IconButton
var hand_btn: IconButton
var cue_btn: IconButton
var t := 0.0
var phi := PI * 0.5          # aim azimuth, kernel frame (+y = toward rack)
var power := 4.0             # cue speed m/s (slider mode)
var cue_id := "play"         # the cue in hand: play, break or jump (cues.rs)
var _shot_cue := "play"
var _racked := false         # practice: nobody has broken this rack yet
var _new_shot := true        # every new shot: the usual cue, the tip in the middle
var _play_elev := 0.0        # the elevation to go back to after the jump cue
var elev_deg := 0.0          # requested elevation
var min_elev := 0.0          # kernel clearance floor for the current aim
var spin_a := 0.0
var spin_b := 0.0            # the height asked for
var tip_b := 0.0             # and where the tip really is: higher near a rail (cues.rs)
var aim_view := true          # first-person cue view (false: overhead)
var _tab_at := -1             # when Tab went down [ms]; -1: it is up
var _top_yaw := PI * 0.5      # which way round the table lies, seen from the top
var aim_back := 0.98          # how far behind the cue ball the eye is [m]
var view_pitch := 0.15         # eye angle above the cloth [rad]
var look_yaw := 0.0           # hold-V look-around offsets
var look_pitch := 0.0
var _risen := 0.0             # 0: down over the cue .. 1: up, the whole table in sight
var _up_yaw := 0.0            # standing: from which side, and how steeply down
var _up_pitch := UP_PITCH
var up_zoom := 1.0            # standing: × the distance that just shows the whole table
var touch_ui := false
var help_label: KeyHelp
var _stroke_acc := 0.0
## turns a ball mesh so one of its number spots (mesh +X) faces up
var CUE_DOTS := Quaternion(Vector3.BACK, 0.6) * Quaternion(Vector3.RIGHT, 0.45) * Quaternion(Vector3.UP, -PI * 0.25)
var _through := 0.0             # follow-through: cue past the contact point [m]
var _room := 0.0                # and how much of that fits before the cloth or a rail
var _swing := 0.0               # let go: the cue still has to come forward, this long [s]
var _swing_from := 0.0          # from this far back [m]
var _shot_speed := 0.0
var _follow_until := 0.0        # follow-through tracks the hand until this time
var _shot_phi := 0.0            # the stroke as it actually struck
var _shot_a := 0.0
var _shot_b := 0.0
var last_shot_text := ""
# "stroke": pull back + push (sim) · "drag": pull back + release (easy) · "slider": power bar + button
var shoot_style := "stroke"
var aim_sens := 1.0
const HAND := 0.8              # (as it was in a window 900 high)
var aim_zoom := 1.0             # a longer lens behind the cue: a screen is smaller than what the eye sees at a table
var _hint := ""
var _hint_until := 0.0
var _stroking := false
var pull := 0.0
var follow_t := -1.0         # >= 0 while the strike follow-through animates
var cam: Camera3D
var cam_yaw := PI * 0.5      # overhead: the table lies across the screen, head end left
var cam_pitch := 0.72
var cam_dist := OVERVIEW
var cue: CueStick
var hud: Label
var spin_widget: SpinWidget
var elev_slider: VSlider
var elev_label: Label
var stroke_pad: StrokePad
var slider_box: PanelContainer
var _finger_at := 0.0
var _finger_speed := 0.0     # how fast the aiming finger moves, smoothed [px/s]
var _tilt_px := 0.0           # how far it has moved up and down and the view not yet [px]
var _tilt_now := 0.0          # and how far in this frame
var _tilt_speed := 0.0        # [px/s]
var _finger_way := Vector2.ZERO   # which way it has been moving, smoothed
var _fingers := {}           # touch: finger → where it is on the table
var _on_ball := false        # ball in hand: the finger came down on the cue ball and moves it
var _grip := Vector2.ZERO    # from that finger to the middle of the ball [px]
var _stand := Vector3.ZERO   # the view stays on this spot while a finger holds the ball
const GRAB := 80.0           # that near its middle counts as on it [px]
var place_pitch := PLACE_PITCH   # ball in hand: how steeply the player looks down on it
const PLACE_PITCH := 0.38
var _swiped := false         # it has moved: no tap any more
var _finger_from := Vector2.ZERO
const TAP_PX := 14.0         # a finger that moves less than this only taps
var _pinched := false        # there were two of them since the first came down
var _before := {}            # when that was, and the aim, view and ball in hand then
const PINCH_MS := 300        # a second finger this soon after the first makes both a pinch
var cam_at := Vector2.ZERO   # overhead: what the camera looks at (kernel frame), moved by two fingers
var undo_btn: IconButton
var skip_btn: IconButton
var view_btn: IconButton
var menu_btn: IconButton
var left_tools: ToolBlock     # they lie in these two
var right_tools: ToolBlock
var elev_btn: IconButton
var face_btn: IconButton
var elev_sheet: Control
var placed_btn: Button
var spot_btn: IconButton         # practice only (aim_marks.gd)
var laser_btn: IconButton
var args := {}
var shot_count := 0


# --device: window, and what the notch and the home bar take off the sides and the bottom
# (UiKit.safe_inset), both in units of the 1280 × 720 layout.
const DEVICES := {
	"ipad": [Vector2i(1280, 960), Vector2(0, 19)],
	"iphone": [Vector2i(1558, 720), Vector2(77, 37)],
}


## Play on the PC as on that device: its shape, its touch controls, the mouse for a finger.
func _pretend(device: String) -> void:
	if not DEVICES.has(device) or OS.has_feature("mobile"):
		push_warning("--device=" + "|".join(DEVICES.keys()))
		return
	args["touch"] = "1"
	Input.emulate_touch_from_mouse = true
	GameSettings.pretend = device
	UiKit.fake_inset = DEVICES[device][1]
	var room := Vector2(DisplayServer.screen_get_usable_rect(get_window().current_screen).size) - Vector2(16, 48)
	var full := Vector2(DEVICES[device][0])
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(full * minf(1.0, minf(room.x / full.x, room.y / full.y)))
	get_window().move_to_center()


var curtain: Curtain               # up while _ready is at work; frees itself


## A step of _ready is done. The curtain gets a frame to show it: the engine takes its
## splash down with the first frame drawn, so nothing may be drawn before the curtain is up.
func _reach(share: float) -> void:
	if curtain:
		await curtain.reach(share)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.has("device"):
		_pretend(args["device"])
	Lang.apply(args.get("lang", ""))
	if OS.has_feature("mobile"):
		UiKit.fit_phone(get_window(), DisplayServer.screen_get_size())
	elif GameSettings.pretend != "":
		UiKit.fit_phone(get_window(), DEVICES[GameSettings.pretend][0])

	if not (_tested or args.has("screenshot") or args.has("selftest") or args.has("autoshoot")):
		GameSettings.apply_screen(get_window())
		curtain = Curtain.new()
		add_child(curtain)
	await _reach(0.05)
	cam_yaw = float(args.get("yaw", str(cam_yaw)))
	cam_pitch = float(args.get("pitch", str(cam_pitch)))
	cam_dist = float(args.get("dist", str(cam_dist)))
	sim = PoolSim.new()
	_new_rack(int(args.get("seed", "1")))
	ball_r = sim.ball_radius()
	ball_ids = sim.ball_ids()

	kroot = Node3D.new()
	kroot.rotation = Vector3(-PI * 0.5, 0, 0)
	add_child(kroot)

	var table: Dictionary = JSON.parse_string(sim.table_json())
	table_len = table["length"]
	table_half = Vector2(table["width"], table["length"]) * 0.5
	get_tree().root.size_changed.connect(func(): GameSettings.apply_graphics(get_viewport(), env, lamp) if env else null)
	_hall_id = _hall_wanted()
	table_model = _load_table_model()
	await _reach(0.15)
	# --cloth=id (debug) wins over the remembered choice
	cloth_index = ClothPicker.index_of(args["cloth"]) if args.has("cloth") else ClothPicker.load_choice()
	if _films() and args.get("mode", "") == "" and not Intro.finished():
		_film_hall = FILM_HALL
		cloth_index = ClothPicker.index_of(FILM_CLOTH)
	TableBuilder.build(kroot, table, ClothPicker.COLORS[cloth_index][2], table_model == null)
	await _reach(0.3)
	_build_env()
	await _reach(0.45)
	var tex: Texture2DArray = await BallTextures.make(self, PackedInt32Array(range(16)))
	_build_balls(tex)
	await _reach(0.55)
	film.visible = false
	kroot.add_child(film)
	cue = CueStick.new()
	kroot.add_child(cue)
	sound = SoundBank.new()
	kroot.add_child(sound)
	_build_hud()
	_reset_orientation()
	_apply_samples(sim.rest_samples())
	if args.has("spin"):
		var sp := String(args["spin"]).split(",")
		spin_widget.set_spin(float(sp[0]), float(sp[1]))
	elev_deg = float(args.get("elev", "0"))
	elev_slider.value = elev_deg
	if args.has("overview"):
		_set_aim_view(false)
	_apply_settings()
	_aim_changed()
	cam.global_transform = _cam_goal()
	if curtain:
		await _reach(0.65)
		await _rehearse()

	if args.has("selftest"):
		_selftest()
		return
	if args.has("autoshoot") or (args.has("screenshot") and not args.has("noshoot")):
		power = 8.0
		phi = PI * 0.5
		_fire(power)
		return
	match args.get("mode", "practice" if args.has("screenshot") else ""):
		"":
			_open()
		"practice":
			_play({"mode": "practice", "drill": args.get("drill", "")})
			if args.has("edit"):
				_toggle_edit()
		"hotseat":
			_play({"mode": "hotseat", "race": 5, "names": [Lang.t("Người chơi 1"), Lang.t("Người chơi 2")]})
		"solo":
			_play({"mode": "solo", "game": args.get("game", "nine")})
		"ai":   # debug: --ai=1..5 plays itself from both seats with --both
			var lv := int(args.get("ai", "3"))
			_play({"mode": "ai", "race": 5, "names": [Lang.t("Người chơi 1"), Lang.t("Máy")], "ai": [lv if args.has("both") else 0, lv]})
		_:   # debug: --mode=home|setup|settings|pause shows that screen
			go_home()
			menu._tab = args.get("tab", "play")
			match args["mode"]:
				"setup": menu.hotseat()
				"versus": menu.versus()
				"settings": menu.settings(menu.home)
				"pause": menu.pause("free")
				"drills": menu.practice()
				"cups": menu.cups()
				"bracket": menu.bracket()
				"cues": menu.cues(menu.home)
				"friends": menu.friends()
				"rank": menu.rank()
				"room": menu.room("48213")
	if curtain:
		curtain.follow(intro.warmed)
	if args.has("screenshot"):
		await get_tree().create_timer(float(args.get("shot_at", "0.3"))).timeout
		_save_screenshot(args["screenshot"])


const TABLE_MODEL := "res://assets/table/table_modern.glb"
const OWN_LAMP := ["studio", "hanoi", "emerald", "street"]   # halls that bring their own lamp: two rows of panels, or shades
# halls with a table of their own: the same bed and size, another look (tools/blender/build_table_modern.py)
const TABLES := {"studio": "res://assets/table/table_arch.glb", "hanoi": "res://assets/table/table_taper.glb", "emerald": "res://assets/table/table_wedge.glb", "street": "res://assets/table/table_oak.glb", "red": "res://assets/table/table_column.glb", "club": "res://assets/table/table_prism.glb"}
# halls whose table has its light worked out (tools/table_light.gd): which table, which bake, the stain of its rails, the light on
# the cut edges of its legs, the stain of its body and legs
const LIT := {
	"studio": ["arch", "arch", Vector3.ONE, Vector3(0.040, 0.046, 0.058), Vector3.ONE],
	"hanoi": ["taper", "taper_banks", Vector3(1.5, 1.35, 1.3), Vector3(0.030, 0.014, 0.012), Vector3(1.3, 1.2, 1.2)],
	"emerald": ["wedge", "wedge_banks", Vector3(13.0, 13.0, 11.5), Vector3.ZERO, Vector3(8.5, 8.7, 7.9)],
	"red": ["column", "column_frame", Vector3(6.4, 2.1, 0.75), Vector3.ZERO, Vector3(6.4, 2.1, 0.75)],
	"club": ["prism", "prism_frame", Vector3(3.6, 3.4, 3.1), Vector3.ZERO, Vector3(1.3, 1.25, 1.15)],
	"street": ["oak", "oak_shades", Vector3(8.6, 6.6, 4.3), Vector3.ZERO, Vector3(8.0, 6.1, 4.0)],
}
const DARK := ["hanoi", "emerald", "studio", "red", "club"]      # halls whose lamps only reach the table
const PLATE := {"red": Vector3(1.10, 0.66, 0.24), "hanoi": Vector3(1.0, 0.86, 0.69), "emerald": Vector3(0.16, 0.165, 0.18)}      # castings that are not chrome
const SHADES := ["street"]              # halls with two round lamps over the table
const TABLE_HALF := Vector2(0.635, 1.27)                # of TABLE_ID, nose to nose
# about how far off the walls of each hall are, for what mirrors them
const HALF := {"studio": Vector2(4.7, 5.5), "hanoi": Vector2(7.0, 9.5), "emerald": Vector2(5.0, 6.5), "red": Vector2(6.5, 7.5), "club": Vector2(5.5, 5.0), "street": Vector2(3.4, 6.5)}
# A local third-party reference table (tools/blender/import_ref_table.py;
# git-ignored). With --ref the game plays on the kernel's matching 8-ft
# table and shows that model; by default our own 9-ft table.
const REF_MODEL := "res://assets/table/local/table_ref8.glb"
const REF_TABLE_ID := "pool_pro_8ft"


func _use_ref() -> bool:
	return args.has("ref") and not args.has("nomodel") and ResourceLoader.exists(REF_MODEL)


## The default table: a tournament 9-ft, 105 mm corner and 124 mm side pockets
## (tournament_table() in crates/pool-godot/src/lib.rs). The kernel's legacy default (wpa_generic_9ft) has
## oversized home-table pockets.
const TABLE_ID := "pool_pro_9ft"


func _new_rack(seed: int) -> void:
	sim.rack_balls(flow.balls() if flow else 9)
	if not _use_ref():
		var e: String = sim.new_rack_on(TABLE_ID, seed)
		if e == "":
			return
		push_warning(TABLE_ID + ": " + e)
	if _use_ref():
		var err: String = sim.new_rack_on(REF_TABLE_ID, seed)
		if err == "":
			return
		push_warning("8-ft table: " + err)
	sim.new_rack(seed)


## The decorative table shell built in Blender (tools/blender/build_table_modern.py)
## around the kernel geometry. glTF is Y-up, which already matches the world
## mapping of `kroot`, so it sits at the scene root untransformed.
func _load_table_model() -> Node3D:
	var path: String = REF_MODEL if _use_ref() else TABLES.get(_hall_id, TABLE_MODEL)
	if args.has("nomodel") or not ResourceLoader.exists(path):
		return null
	var one := _lit_table(_hall_id) if path != REF_MODEL and not args.has("oldlight") else null
	TableBuilder.use_lit(one != null)
	if one:
		add_child(one)
		return one
	var scene: PackedScene = load(path)
	var inst := scene.instantiate() as Node3D
	add_child(inst)
	_restyle(inst)
	if path == REF_MODEL:
		# the game draws the cloth and the cushions from the kernel geometry
		var cloth := inst.find_child("__DarkGreen_", true, false)
		if cloth:
			cloth.visible = false
	for n in String(args.get("hide", "")).split(",", false):   # debug: --hide=Body,Pockets
		var h := inst.find_child(n, true, false)
		if h:
			h.visible = false
	return inst


## The table of a hall whose light has been worked out, or null.
static func _lit_table(id: String) -> MeshInstance3D:
	if not LIT.has(id):
		return null
	return TableBuilder.lit(LIT[id][0], LIT[id][1], BallTextures.hall(id), Vector3(HALF[id].x, 3.0 if id in SHADES else 4.6, HALF[id].y), TABLE_HALF, id in SHADES, LIT[id][2], LIT[id][3], id in DARK, not id in OWN_LAMP, PLATE.get(id, Vector3.ONE), LIT[id][4])


## Replace the exported flat colours with richer Godot materials, by name.
func _restyle(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			var repl := _material_for(m.resource_name if m else "")
			if repl:
				mi.set_surface_override_material(i, repl)
	for c in node.get_children():
		_restyle(c)


func _material_for(name: String) -> Material:
	match name:
		"BS_Rail":
			return TableBuilder.shell(0)
		"BS_Casting":
			return TableBuilder.shell(1)
		"BS_Trim":
			return TableBuilder.shell(2)
		"BS_Body":
			return TableBuilder.shell(3)
		"BS_Pedestal":
			return TableBuilder.shell(4)
		"BS_Black", "BS_Side":
			return TableBuilder.shell(5)
		"BS_Chrome":
			return TableBuilder.shell(6)
		"BS_Pocket":
			return TableBuilder.liner_material()
		"BS_Collar":
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.035, 0.034, 0.034)
			m.roughness = 0.75
			m.metallic_specular = 0.3
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			return m
		"BS_Diamond":
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.92, 0.92, 0.95)
			m.roughness = 0.2
			m.metallic = 0.3
			return m
	return null


func _build_env() -> void:
	var world := WorldEnvironment.new()
	var e := Environment.new()
	env = e
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.035, 0.032, 0.03)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.84, 0.83, 0.81)
	e.ambient_light_energy = 0.42   # room bounce: rails, body and far end stay readable
	# polished surfaces (balls) reflect a lamp-lit room; the background stays flat
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = preload("res://shaders/room_sky.gdshader")
	e.sky = Sky.new()
	e.sky.sky_material = sky_mat
	e.sky.radiance_size = Sky.RADIANCE_SIZE_256
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.1
	e.glow_enabled = true
	e.glow_intensity = 0.25
	e.glow_hdr_threshold = 1.4
	world.environment = e
	add_child(world)

	# soft overhead fill (no shadows): lifts the whole table evenly
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(-PI * 0.5 + 0.25, 0.4, 0)
	fill.light_energy = 0.3
	fill.light_color = ArenaLamp.LIGHT_COLOR
	fill.shadow_enabled = false
	add_child(fill)

	lamp = ArenaLamp.new()
	kroot.add_child(lamp)

	add_child(Backdrop.new())
	_set_hall()
	intro.over.connect(func():
		sim.take_cue(cue_id)   # the film may have borrowed the break cue
		_after_film.call())
	add_child(intro)
	var lens := CanvasLayer.new()          # over the picture, under everything to press
	lens.layer = -1
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.material = ShaderMaterial.new()
	dim.material.shader = preload("res://shaders/vignette.gdshader")
	lens.add_child(dim)
	add_child(lens)

	cam = Camera3D.new()
	cam.near = 0.02   # the cue passes just under the eye
	cam.fov = TABLE_FOV
	add_child(cam)


func _hall_wanted() -> String:
	if args.has("hall"):
		return args["hall"]
	if _film_hall != "":
		return _film_hall
	if online and online.playing():
		return online.place
	return menu.hall if menu and menu.hall != "" else GameSettings.read("table/hall")


## The hall round the table, as chosen for the game, and the table that belongs in it.
func _set_hall() -> void:
	var id := _hall_wanted()
	if hall and id == _hall_id:
		return
	if hall:
		hall.queue_free()
		_hall_id = id
		if table_model:
			table_model.queue_free()
			table_model = _load_table_model()
	match id:
		"hanoi": hall = Hanoi.new()
		"emerald": hall = Emerald.new()
		"street": hall = Street.new()
		"red": hall = Theatre.new()
		"club": hall = Club.new()
		_: hall = Studio.new()
	env.background_color = hall.BACKDROP
	hall.position = kroot.to_global(Vector3(0, 0, -TableBuilder.BED_HEIGHT))
	add_child(hall)
	_mirror_hall(id)


## The balls show the hall they lie in, and its lamp.
func _mirror_hall(id: String) -> void:
	if not id in ClothPicker.HALLS:
		id = "studio"
	BallTextures.shadow().set_shader_parameter("shades", id in SHADES)
	for n in _all_balls:
		var m := n.material_override as ShaderMaterial
		m.set_shader_parameter("hall", BallTextures.hall(id))
		m.set_shader_parameter("hall_half", HALF[id])
		m.set_shader_parameter("ring_lamp", not id in OWN_LAMP)
		m.set_shader_parameter("shades", id in SHADES)
		var i := _all_balls.find(n)
		Look.ball(m, i, _all_shadows[i] if i < _all_shadows.size() else null)
	Look.cloth(id)
	if cue:
		cue.surround({"hall": BallTextures.hall(id), "hall_half": HALF[id], "ring_lamp": not id in OWN_LAMP, "shades": id in SHADES,
			"paints": (_all_balls[0].material_override as ShaderMaterial).get_shader_parameter("paints") if _all_balls else null})
	if hall is Hall:
		hall.fine(Look.bright())
	Backdrop.take(hall, env)


func _build_balls(tex: Texture2DArray) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = ball_r
	mesh.height = ball_r * 2.0
	mesh.radial_segments = 48
	mesh.rings = 24
	for id in 16:
		var n := MeshInstance3D.new()
		n.mesh = mesh
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/ball.gdshader")
		m.render_priority = Look.FIRST["ball"]
		m.set_shader_parameter("paints", tex)
		m.set_shader_parameter("layer", id)
		m.set_shader_parameter("lamp_y", kroot.to_global(lamp.position).y)
		m.set_shader_parameter("radius", ball_r)
		n.material_override = m
		kroot.add_child(n)
		_all_balls.append(n)
	# contact shadow: a soft dark place on the cloth under each ball. The renderer
	# has no ambient occlusion on mobile, and without this a ball reads as
	# floating however exact its height is.
	var sm := BallTextures.shadow()
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE * ball_r * 2.0 * BallTextures.SHADOW
	for i in 16:
		var sh := MeshInstance3D.new()
		sh.mesh = pm
		sh.material_override = sm
		sh.rotation = Vector3(PI * 0.5, 0, 0)   # plane normal Y → kernel Z
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		kroot.add_child(sh)
		_all_shadows.append(sh)
	_take_balls()
	_mirror_hall(_hall_id)


## The balls of the rack that is up; the others stay in their box.
func _take_balls() -> void:
	ball_ids = sim.ball_ids()
	ball_nodes.clear()
	ball_shadows.clear()
	for id in ball_ids:
		ball_nodes.append(_all_balls[id])
		ball_shadows.append(_all_shadows[id])
	for id in 16:
		if not id in ball_ids:
			_all_balls[id].visible = false
			_all_shadows[id].visible = false


# ---- HUD ------------------------------------------------------------------
func _build_hud() -> void:
	touch_ui = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") or args.has("touch")
	UiKit.touch = touch_ui
	if touch_ui and not GameSettings.mobile():   # a PC with a touch screen: its mouse counts as a finger
		Input.emulate_touch_from_mouse = true
	var layer := CanvasLayer.new()
	add_child(layer)
	hud_layer = layer
	hud = Label.new()
	hud.offset_left = 16 + UiKit.safe_inset().x
	hud.offset_top = 12
	hud.theme = UiKit.theme()
	hud.add_theme_stylebox_override("normal", UiKit.plate())
	hud.add_theme_font_size_override("font_size", 18)
	layer.add_child(hud)
	ui = GameUi.new()
	add_child(ui)
	ai = AiPlayer.new(self)
	add_child(ai)
	online = Online.new(self)
	add_child(online)
	add_child(UiSound.new())
	menu = GameMenu.new()
	menu.filmed = intro.screening
	add_child(menu)
	menu.play.connect(_play)
	menu.resume.connect(_resume)
	menu.quit_to_home.connect(go_home)
	menu.settings_changed.connect(_apply_settings)
	menu.cloth_picked.connect(_set_cloth)
	menu.scene.connect(func(reel: String):
		if reel == "table":       # the first page that shows the player's own table
			_strike_set()
		if state == State.MENU:
			intro.loop(reel))
	menu.online.connect(func(what: String, code: String):
		match what:
			"host": online.host()
			"table": online.host(code.get_slice("/", 0), int(code.get_slice("/", 1)))
			"join": online.join(code)
			"cancel": online.leave()
			"seek":
				if state != State.MENU:
					go_home()
				if menu.account.state == Account.IN:
					online.seek()
		)
	menu.command.connect(func(cb: String):
		_resume()
		call(cb))
	practice = Practice.new(self)
	add_child(practice)
	marks = AimMarks.new(self)
	kroot.add_child(marks)
	editor = LayoutEditor.new(self)
	editor.done.connect(func(): _toggle_edit())
	layer.add_child(editor)
	replay = Replay.new(self)
	add_child(replay)

	var inset := UiKit.safe_inset()   # clear of the notch and the home bar
	var frame := Control.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = inset.x
	frame.offset_right = -inset.x
	frame.offset_bottom = -inset.y
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(frame)

	# For fingers only: on a PC the mouse is busy aiming and every button has a key
	# (see _keys_now). Left thumb: the table. Right thumb: the shot. What is rarely
	# wanted (stacking balls, a new rack) is in the menu.
	menu_btn = IconButton.new("menu", "Menu", _pause)
	replay_btn = IconButton.new("replay", "Xem lại", func(): replay.open())
	skip_btn = IconButton.new("skip", "Tua", skip)
	undo_btn = IconButton.new("undo", "Đánh lại", func(): undo())
	cue_btn = IconButton.new("stick", "", _next_cue)
	elev_btn = IconButton.new("elev", "", func(): _open_sheet(elev_sheet))
	face_btn = IconButton.new("face", "Điểm đánh", func(): _open_sheet(spin_widget))

	# bottom-left: cue-ball face + elevation
	var spin_box := UiKit.hbox(14)
	spin_box.anchor_top = 1.0
	spin_box.anchor_bottom = 1.0
	spin_box.offset_left = 16
	spin_box.offset_top = -186
	spin_box.offset_bottom = -16
	spin_box.theme = UiKit.theme()
	frame.add_child(spin_box)
	spin_widget = SpinWidget.new()
	spin_widget.changed.connect(func(a, b):
		spin_a = a
		spin_b = b
		_aim_changed())
	spin_box.add_child(spin_widget)
	spin_widget.custom_minimum_size = Vector2(170, 170)   # (its _ready sets another)
	var tilt := PanelContainer.new()
	tilt.add_theme_stylebox_override("panel", UiKit.plate(10))
	spin_box.add_child(tilt)
	var tilt_col := UiKit.vbox(2)
	tilt.add_child(tilt_col)
	elev_slider = VSlider.new()
	elev_slider.min_value = 0
	elev_slider.max_value = ELEV_MAX
	elev_slider.step = 0.5
	elev_slider.custom_minimum_size = Vector2(44, 100)
	elev_slider.size_flags_vertical = Control.SIZE_EXPAND_FILL
	elev_slider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	elev_slider.focus_mode = Control.FOCUS_NONE
	elev_slider.value_changed.connect(func(v):
		elev_deg = v
		_aim_changed())
	tilt_col.add_child(elev_slider)
	elev_label = UiKit.label("0°", 22, UiKit.IVORY, UiKit.HEAD)
	elev_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tilt_col.add_child(elev_label)

	elev_sheet = tilt
	if touch_ui:   # a big sheet each, called up by its tool
		spin_box.anchor_left = 1.0
		spin_box.anchor_right = 1.0
		spin_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		spin_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
		spin_box.offset_left = -186
		spin_box.offset_right = -186
		spin_box.offset_top = -118
		spin_box.offset_bottom = -118
		spin_widget.custom_minimum_size = Vector2(300, 300)
		elev_slider.custom_minimum_size = Vector2(90, 265 if UiKit.phone() else 330)   # below the scoreboard
		_open_sheet(null)

	view_btn = IconButton.new("table", "Toàn bàn", func(): _set_aim_view(not aim_view))
	hand_btn = IconButton.new("place", "Đặt bi", func(): _toggle_place())
	push_btn = IconButton.new("push", "Đẩy bi", func(): _toggle_push())
	push_btn.toggle_mode = true
	picker = CallPicker.new(self)
	layer.add_child(picker)
	layer.move_child(picker, 0)      # under the buttons
	call_btn = IconButton.new("call", "Gọi lỗ", picker.toggle)
	call_btn.toggle_mode = true
	spot_btn = IconButton.new("spot", "Điểm chết", func(): marks.flip("spot"))
	laser_btn = IconButton.new("laser", "Laser", func(): marks.flip("laser"))
	for b: IconButton in [spot_btn, laser_btn]:
		b.toggle_mode = true
	if UiKit.phone():
		ToolBlock.cell = Vector2(72, 68)
	left_tools = ToolBlock.new(false)
	right_tools = ToolBlock.new(true)
	for block: ToolBlock in [left_tools, right_tools]:
		block.visible = touch_ui
		frame.add_child(block)
	for b: IconButton in [menu_btn, view_btn, replay_btn, skip_btn, undo_btn, hand_btn, push_btn, call_btn, spot_btn, laser_btn]:
		left_tools.take(b)
	for b: IconButton in [cue_btn, elev_btn, face_btn]:
		right_tools.take(b)
	placed_btn = UiKit.primary("Đặt xong", func(): _toggle_place(), 200 if UiKit.phone() else 240)
	placed_btn.theme = UiKit.theme()
	placed_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	placed_btn.grow_horizontal = Control.GROW_DIRECTION_BOTH
	placed_btn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	placed_btn.offset_bottom = -16
	frame.add_child(placed_btn)

	# right edge: stroke pad
	stroke_pad = StrokePad.new()
	stroke_pad.hardest = _hardest()
	stroke_pad.anchor_left = 1.0
	stroke_pad.anchor_right = 1.0
	stroke_pad.anchor_top = 1.0
	stroke_pad.anchor_bottom = 1.0
	stroke_pad.offset_left = -166
	stroke_pad.offset_right = -16
	stroke_pad.offset_bottom = -32.0 - ToolBlock.cell.y
	var fit := func():   # as tall as there is room for, within a thumb's reach
		stroke_pad.offset_top = stroke_pad.offset_bottom - clampf(frame.size.y + stroke_pad.offset_bottom - 24.0, 300.0, 700.0)
	fit.call()
	frame.resized.connect(fit)
	stroke_pad.taken.connect(func():
		if state == State.PLACE:   # drawing the cue back: the ball stays where it is
			_toggle_place())
	stroke_pad.pull_changed.connect(func(p):
		pull = p
		if p > 0.0:
			_open_sheet(null))
	stroke_pad.struck.connect(_fire)
	frame.add_child(stroke_pad)

	# bottom-centre: power slider + shoot (slider mode)
	slider_box = PanelContainer.new()
	slider_box.theme = UiKit.theme()
	slider_box.add_theme_stylebox_override("panel", UiKit.plate(20))
	slider_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	slider_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	slider_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	slider_box.offset_bottom = -110 if touch_ui else -16
	frame.add_child(slider_box)
	var power_row := UiKit.hbox(16)
	slider_box.add_child(power_row)
	power_row.add_child(UiKit.label("Lực", 23, UiKit.IVORY, UiKit.HEAD))
	var power_label := UiKit.label("%.1f m/s" % power, 23, UiKit.IVORY, UiKit.HEAD)
	power_label.custom_minimum_size.x = 76
	var ps := HSlider.new()
	ps.min_value = V_MIN
	ps.max_value = V_MAX
	ps.step = 0.1
	ps.value = power
	ps.custom_minimum_size = Vector2(280, 56)
	ps.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ps.focus_mode = Control.FOCUS_NONE
	ps.value_changed.connect(func(v):
		power = v
		power_label.text = "%.1f m/s" % v)
	power_row.add_child(ps)
	power_row.add_child(power_label)
	power_row.add_child(UiKit.primary("Đánh", func(): _fire(minf(power, _hardest())), 130))

	help_label = KeyHelp.new()
	help_label.visible = false   # H shows it
	help_label.z_index = 10   # over the scoreboard and the calls
	ui.add_child(help_label)
	# PC plays with the mouse alone: the touch widgets stay for phones/tablets
	if not touch_ui:
		spin_widget.mouse_filter = Control.MOUSE_FILTER_IGNORE
		elev_slider.mouse_filter = Control.MOUSE_FILTER_IGNORE


## Touch: show one of the two sheets, or none; the open one again closes it.
func _open_sheet(which: Control) -> void:
	if not touch_ui:
		return
	for s: Control in [spin_widget, elev_sheet]:
		s.visible = s == which and not s.visible


func _lay_cloth(index: int) -> void:
	cloth_index = index
	TableBuilder.set_cloth_color(ClothPicker.COLORS[index][2])


## Back from a match online, which may have been on the cloth of the other player.
func _own_cloth() -> void:
	if online and online.cloth != "" and not online.playing():
		online.cloth = ""
		_lay_cloth(ClothPicker.load_choice())


func _set_cloth(index: int) -> void:
	_lay_cloth(index)
	ClothPicker.save_choice(index)
	_flash(Lang.t("Màu nỉ: ") + Lang.t(ClothPicker.COLORS[index][1]))


## Bring everything in line with GameSettings.
func _apply_settings() -> void:
	GameSettings.apply_volume()
	if not _tested:
		GameSettings.apply_screen(get_window())
	GameSettings.apply_graphics(get_viewport(), env, lamp)
	aim_sens = GameSettings.read("control/aim") * GameSettings.aim_unit()
	aim_zoom = GameSettings.read("video/aim_zoom")
	marks.refresh()
	stroke_pad.sensitivity = GameSettings.read("control/stroke") * GameSettings.STROKE_UNIT
	shoot_style = GameSettings.read("control/style")
	stroke_pad.release_fires = shoot_style == "drag"
	show_stats = GameSettings.read("video/fps")
	_fit_cue()
	_own_cloth()
	_set_hall()
	_mirror_hall(_hall_id)
	slider_box.visible = shoot_style == "slider"


func _set_aim_view(on: bool) -> void:
	aim_view = on
	cam_at = Vector2.ZERO
	if view_btn:
		view_btn.caption = "Toàn bàn" if on else "Góc cơ"
		view_btn.icon_id = "table" if on else "cue"
	if touch_ui and not on:   # as large as it goes, steep enough to tap a ball
		cam_yaw = PI * 0.5
		cam_pitch = 1.12
		cam_dist = OVERVIEW * (0.86 if _narrow() > 1.1 else 0.94)   # (a phone has the tools beside it)


# ---- aim state --------------------------------------------------------------
func _theta_deg() -> float:
	return max(elev_deg, min_elev)


## The playing cue of whoever is at the table: the player's own, a friend's, or the computer's plain one.
func _fit_cue() -> void:
	var id := CueParts.chosen()
	if watching:
		id = online.friend_cue if online.playing() else CueParts.PLAIN
	cue.dress(rival_cue if watching and not online.playing() else id)
	CueParts.fit(sim, CueParts.EVEN if online.playing() and online.ranked else id)
	if online.playing() and flow:
		online.play_with(CueParts.chosen())
		flow.cues[1 - flow.remote] = CueParts.chosen()
		ui.board.queue_redraw()
	elif in_cup and flow:
		flow.cues[0] = CueParts.chosen()
		ui.board.queue_redraw()


## The friend has taken another of theirs.
func cue_changed() -> void:
	flow.cues[flow.remote] = online.friend_cue
	ui.board.queue_redraw()
	if watching:
		_fit_cue()


func _usual_cue() -> String:
	return "break" if (flow.is_break() if flow else _racked) else "play"


## The jump cue comes with the butt raised; the other cues get their angle back.
func _take_cue(id: String) -> void:
	if id == cue_id:
		return
	var was := cue_id
	cue_id = id
	stroke_pad.hardest = _hardest()
	sim.take_cue(id)
	if id == "jump":
		_play_elev = elev_slider.value
		elev_slider.value = JUMP_ELEV
	elif was == "jump":
		elev_slider.value = _play_elev
	_aim_changed()


func _hardest() -> float:
	var raised := clampf(inverse_lerp(ARM[0], ARM[1], _theta_deg()), 0.0, 1.0)
	return minf(PLAY_MAX if cue_id == "play" else StrokePad.V_MAX, lerpf(StrokePad.V_MAX, ARM[2], raised))


## Any cue for any shot.
func choose_cue(id: String) -> void:
	if watching or _stroking or not state in [State.AIM, State.PLACE]:
		return
	_take_cue(id)
	_flash({"play": Lang.t("Cơ đánh"), "break": Lang.t("Cơ phá: mạnh hơn, lệch nhiều hơn khi đánh xoáy"),
		"jump": Lang.t("Cơ nhảy: ngắn, nhẹ, đã nâng sẵn %.0f°") % JUMP_ELEV}[id])


## The button: round the three cues.
func _next_cue() -> void:
	var ids := CUE_NAMES.keys()
	choose_cue(ids[(ids.find(cue_id) + 1) % ids.size()])


func _pick_up_cue() -> void:
	if _new_shot:
		_new_shot = false
		_take_cue(_usual_cue())
		if not args.has("spin"):
			spin_widget.set_spin(0.0, 0.0)   # every shot starts from the middle of the ball
		if not args.has("elev"):             # and with the cue as level as it goes
			elev_slider.value = 0.0
			elev_deg = 0.0


## Work out where the rails and balls let the cue go. Left alone the tip goes up the ball
## there, with the cue level. Put anywhere by the player it stays there, and the butt rises as
## far as that takes; only what no cue can reach at all still moves the tip.
func _aim_changed() -> void:
	if (state != State.AIM and state != State.AI) or ball_nodes.is_empty():
		return
	var at: PackedFloat64Array = sim.address(phi, spin_a, spin_b, ELEV_MAX if tip_set() else elev_deg)
	tip_b = at[0]
	min_elev = at[1]
	var low := -sqrt(maxf(SpinWidget.MISCUE_R ** 2 - spin_a ** 2, 0.0))
	at = sim.address(phi, spin_a, low, ELEV_MAX)
	spin_widget.show_tip(tip_b, at[0] if at[0] > low else -1.0)
	stroke_pad.hardest = _hardest()


## The player has said where the tip goes (a double tap on the ball takes that back).
func tip_set() -> bool:
	return spin_a != 0.0 or spin_b != 0.0


func _rerack() -> void:
	if flow or state == State.PLAYBACK:
		return
	if not practice.drill.is_empty():
		practice.start(practice.drill["id"])
		return
	_fresh_rack()
	hand = Hand.ANYWHERE   # practice: the cue ball can always be moved
	_begin_aim()


func _fresh_rack(seed := -1) -> void:
	_new_rack(seed if seed >= 0 else randi())
	if sim.ball_ids() != ball_ids:
		_take_balls()
	_past.clear()
	_racked = true
	_new_shot = true
	_reset_orientation()
	_apply_samples(sim.rest_samples())
	_lay_film()
	phi = PI * 0.5


## The template goes under the rack as it stands now.
func _lay_film() -> void:
	film.under(ball_ids, ball_nodes)


## `stroke`: a friend's, to the last digit (PoolSim.stroke); the rest then only says how it looks.
func _fire(speed: float, stroke := "") -> void:
	if state != State.AIM:
		return
	if online.my_turn() and not online.may_strike():
		_say(Lang.t("Chờ %s nhận cú trước đã") % online.friend)
		return
	if not watching:   # the computer's shot is already worked out
		_aim_changed()
		if online.playing():   # start from exactly what the friend is sent
			sim.lay_table(sim.table_state())
	var theta := deg_to_rad(_theta_deg())
	var fphi := phi
	var fa := spin_a
	var fb := tip_b
	var err: String = sim.shoot(speed, fphi, theta, fa, fb) if stroke == "" else sim.play_stroke(stroke)
	if err != "":
		push_warning("shot rejected: " + err)
		_say(Lang.t("Cú đánh bị từ chối: ") + err)
		return
	ui.end_meeting()
	if online.my_turn():
		online.struck()
	if marks.allowed():
		_past.append({"base": ball_base.duplicate(), "phi": fphi, "a": fa, "b": spin_b, "elev": elev_deg, "cue": cue_id, "racked": _racked,
			"hand": hand, "score": flow.keep() if flow else practice.keep()})
	shot_base.assign(ball_base)
	_shot_center = ball_nodes[0].position
	_shot_theta = theta
	_shot_cue = cue_id
	_racked = false
	_new_shot = true
	_shot_phi = fphi
	_shot_a = fa
	_shot_b = fb
	_room = CueStick.room_ahead(_shot_center, ball_r, fphi, theta, fa, fb, table_half)
	# pulled back and let go, the cue swings forward first: the clock runs from below zero to
	# the hit. (Without it the cue was at the ball, and the ball gone, in a single frame.)
	_shot_speed = speed
	_swing_from = pull if shoot_style == "drag" and not watching else 0.0
	_swing = clampf(2.0 * _swing_from / speed, SWING_MIN, SWING_MAX) if _swing_from > 0.0 else 0.0
	t = -_swing
	_rush = 0.0
	_look_ahead()
	state = State.PLAYBACK
	hand = Hand.NONE
	sound.begin(sim.sound_cues())
	_last_samples = sim.sample(0.0)
	shot_count += 1
	follow_t = 0.0
	pull = 0.0
	_through = 0.0
	_follow_until = Time.get_ticks_msec() / 1000.0 + 0.3
	last_shot_text = Lang.t("Cú vừa đánh: %.2f m/s") % speed
	_flash(last_shot_text, 4.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:   # Alt+Tab: that Tab was not for us
		_tab_at = -1
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_fingers.clear()   # their lifting may never be told
		if stroke_pad:
			stroke_pad.cancel()


func _process(delta: float) -> void:
	if hud == null:
		return
	if _rehearsing > 0:
		_rehearse_picture(delta)
		return
	_let_go_of_tab()
	if state == State.PLAYBACK and menu.is_open() and not online.playing():
		sound.advance(t, 0.0)   # paused: the balls wait, the rumble fades
	elif state == State.PLAYBACK:
		var was := t
		t += minf(delta, 1.0 / 30.0) if t < 0.1 else delta   # a hitch must not swallow the hit
		if was < -0.004 and t > -0.004:
			t = 0.0   # one picture with the tip on the ball
		t += delta * _rush
		var s: PackedFloat64Array = sim.sample(maxf(t, 0.0))
		_apply_samples(s)
		sound.advance(t, _rolling_speed(s, delta))
		_last_samples = s
		if t >= sim.show_until() + 0.25:
			_settle()
		if args.has("screenshot") and t > float(args.get("shot_at", "1.2")):
			_save_screenshot(args["screenshot"])

	elif state == State.REPLAY:
		replay.advance(delta)
	if not intro.playing():        # loading is not slowness
		_watch_speed(delta)
	_mirror_balls()
	_pose_cue(delta)
	var ends := cue.ends()
	_show_cue(ends)
	_pace()
	# seen from above, the lamp would hide the table
	var cam_up := kroot.to_local(cam.global_position).z
	if intro.rolling():
		cam_up = 0.0
	lamp.set_shell_visible(cam_up < ArenaLamp.HEIGHT - 0.03 and not _hall_id in OWN_LAMP)
	if hall is Hall:
		hall.seen_from(cam_up + TableBuilder.BED_HEIGHT)
	_carry_ball(delta)
	_tilt_view(delta)
	_stand_up(delta)
	if _beside():
		beside.advance(delta, _shot_center if state == State.PLAYBACK else ball_nodes[0].position, _shot_phi if state == State.PLAYBACK else phi)
	var goal := _cam_goal()
	if intro.rolling():
		intro.advance(delta)
	if intro.rolling():
		marks.clear()
		_film_frame()
		return
	var haste := 3.5 if watching and online.playing() and not _from_top() else 10.0      # (to a friend and back again without a rush)
	cam.global_transform = cam.global_transform.interpolate_with(goal, 1.0 - exp(-haste * delta))
	Look.focus(cam, table_half)
	var lens := lerpf(_aim_fov(), TABLE_FOV, smoothstep(0.0, 1.0, _risen)) if _at_the_cue() else TABLE_FOV
	cam.fov = lerpf(cam.fov, lens, 1.0 - exp(-10.0 * delta))
	cam.h_offset = lerpf(cam.h_offset, 0.0, 1.0 - exp(-10.0 * delta))
	marks.advance(delta)

	# greyed rather than gone, so the tools never change places under the thumb
	undo_btn.disabled = not can_undo()
	skip_btn.disabled = not can_skip()
	replay_btn.disabled = not can_replay()
	view_btn.disabled = state == State.EDIT
	var may_place := state == State.AIM and hand != Hand.NONE and not watching
	var may_push := state == State.AIM and flow != null and flow.can_push()
	_lay_tools(may_place, may_push)
	call_btn.set_pressed_no_signal(picker.visible or (flow != null and not flow.called.is_empty()))
	spot_btn.set_pressed_no_signal(marks.spot_on)
	laser_btn.set_pressed_no_signal(marks.laser_on)
	placed_btn.visible = touch_ui and state == State.PLACE
	var mine := not watching and state in [State.AIM, State.PLACE]
	for b: IconButton in [cue_btn, elev_btn, face_btn]:
		b.disabled = not mine
	cue_btn.caption = CUE_NAMES[cue_id]
	elev_btn.caption = Lang.t("Nâng %.0f°") % _theta_deg()
	elev_btn.value = Vector2(_theta_deg(), 0.0)
	face_btn.value = Vector2(spin_a, tip_b)
	stroke_pad.ready_for = mine and shoot_style != "slider"
	stroke_pad.visible = touch_ui and shoot_style != "slider" and not watching
	elev_label.text = "%.0f°" % _theta_deg()
	if not show_stats:
		_say(("" if touch_ui or not can_skip() else Lang.t("Phím cách: tua")) if state == State.PLAYBACK else _mode_hint())
		return
	var floor_note := (Lang.t(" (tối thiểu %.0f°)") % min_elev) if min_elev > elev_deg + 0.05 else ""
	_say(("" if Steady.share > 0.999 else "3D %.0f%%, " % (Steady.share * 100.0)) + Lang.t("%d fps\nNâng cơ %.1f°%s\nÁp phê ngang %+.0f%%, dọc %+.0f%%%s\n%s") % [
		Engine.get_frames_per_second(), _theta_deg(), floor_note,
		spin_a / SpinWidget.MISCUE_R * 100.0, tip_b / SpinWidget.MISCUE_R * 100.0,
		("" if shoot_style != "slider" else Lang.t("\nLực %.1f m/s") % power),
		Lang.t("Bi đang chạy") if state == State.PLAYBACK else _mode_hint(),
	])


## Two full rows, whatever is on. In a match four tools; the ball in hand and the
## push-out take the place of "Tua", which nobody needs while aiming.
func _lay_tools(may_place: bool, may_push: bool) -> void:
	hand_btn.disabled = not may_place
	push_btn.disabled = not may_push
	for b: IconButton in [spot_btn, laser_btn]:
		b.disabled = state != State.AIM
	right_tools.visible = touch_ui
	right_tools.lay([[cue_btn], [elev_btn], [face_btn]])
	if marks.allowed():
		var may_call: bool = flow != null and flow.may_call() and state in [State.AIM, State.PLACE]   # 10-ball alone
		call_btn.disabled = state != State.AIM
		left_tools.lay([[view_btn, menu_btn], [replay_btn, call_btn if may_call else skip_btn], [hand_btn, undo_btn], [spot_btn, laser_btn]])
	elif online.playing():             # nothing to see again there, nothing to skip
		var may_name: bool = flow != null and flow.may_call() and state in [State.AIM, State.PLACE]
		call_btn.disabled = state != State.AIM
		left_tools.lay([[view_btn, menu_btn], [call_btn, push_btn if may_push else hand_btn] if may_name else [hand_btn, push_btn]])
	elif flow and flow.may_call() and state in [State.AIM, State.PLACE]:
		call_btn.disabled = state != State.AIM
		left_tools.lay([[view_btn, menu_btn], [replay_btn, skip_btn], [call_btn, push_btn if may_push else hand_btn]])
	elif may_place and may_push:
		left_tools.lay([[view_btn, menu_btn], [replay_btn, skip_btn], [hand_btn, push_btn]])
	else:
		left_tools.lay([[view_btn, menu_btn], [replay_btn, hand_btn if may_place else (push_btn if may_push else skip_btn)]])


## The status plate: as small as its text, away when there is none.
func _say(text: String) -> void:
	hud.offset_top = 78.0 if UiKit.phone() and (ui.board.visible or practice.scoring()) else 12.0   # a phone: under the scores
	hud.visible = text != ""
	hud.reset_size()   # every frame: a wrapped label knows its height one frame late
	if text == hud.text:
		return
	var wide := UiKit.BODY.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x > 264.0
	hud.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wide else TextServer.AUTOWRAP_OFF
	hud.text = text
	hud.custom_minimum_size.x = 296.0 if wide else 0.0


## A window can lie behind others. An app on a phone or tablet cannot, and there the focus
## may stay away after a screenshot or a notification: it ran on at 15 pictures a second.
func _looked_at() -> bool:
	return OS.has_feature("mobile") or get_window().has_focus()


## Do not make the graphics card work for nothing.
func _pace() -> void:
	if _tested:
		return
	var most := int(GameSettings.read("video/max_fps"))   # 0: as fast as the screen
	if not _looked_at() and not intro.playing():
		most = 15
	elif (state == State.MENU or menu.is_open()) and (GameSettings.mobile() or not intro.rolling()):
		most = 60 if most == 0 else mini(most, 60)     # (60 on a screen of 120 or 144 is uneven: a moving camera shows it)
	if Engine.max_fps != most:
		Engine.max_fps = most


## "Tự động" graphics: a device that cannot keep up drops one level.
func _watch_speed(delta: float) -> void:
	if not _looked_at():   # the system slows a window nobody looks at
		return
	delta /= Engine.time_scale         # the tests run speeded up
	if GameSettings.mobile() and not menu.is_open() and _steady.took(delta, 60.0, "%s %s" % [GameSettings.level(), _hall_id]):
		GameSettings.apply_graphics(get_viewport(), env, lamp)
	# (a hitch — a load, a dragged window — is not a slow device)
	if delta < 1.0 / 45.0 or delta > 0.25:
		_slow_for = maxf(_slow_for - delta, 0.0)
		return
	_slow_for += delta
	if _slow_for > 4.0:
		_slow_for = 0.0
		if GameSettings.step_down():
			_apply_settings()
			_flash(Lang.t("Tự giảm đồ họa cho mượt"))


## Summed speed of the balls moving on the cloth between two playback frames.
func _rolling_speed(s: PackedFloat64Array, delta: float) -> float:
	var sum := 0.0
	for o in range(0, s.size(), 8):
		if s[o + 7] < 4.0:   # not pocketed, not airborne
			sum += Vector2(s[o] - _last_samples[o], s[o + 1] - _last_samples[o + 1]).length()
	return sum / maxf(delta, 0.001)


func _pose_cue(delta: float) -> void:
	if ball_nodes.is_empty():
		return
	var center := ball_nodes[0].position
	var theta := deg_to_rad(_theta_deg())
	cue.take(cue_id if state == State.AIM or state == State.AI else _shot_cue)
	if state == State.AIM or (state == State.AI and (online.has_cue() if online.playing() else ai.has_cue())):
		cue.visible = true
		cue.pose(center, ball_r, phi, theta, spin_a, tip_b, pull)
	elif state == State.REPLAY:
		var back := replay.cue_pull()
		cue.visible = back != INF
		if cue.visible:
			cue.pose(_shot_center, ball_r, _shot_phi, _shot_theta, _shot_a, _shot_b, maxf(back, -_room))
	elif state == State.PLAYBACK and t <= 0.0 and _swing > 0.0:
		cue.pose(_shot_center, ball_r, _shot_phi, _shot_theta, _shot_a, _shot_b, _swing_from * (1.0 - _swung(1.0 + t / _swing)))
	elif follow_t >= 0.0:
		# follow-through: the cue keeps going where the hand pushes it (mouse),
		# then rests; on touch / release the hand is gone, so it coasts briefly
		follow_t += delta
		if _swing > 0.0:   # runs on through the ball and comes to rest
			_through = minf(0.02 + 0.012 * _shot_speed, 0.10) * (1.0 - exp(-14.0 * follow_t))
		elif Time.get_ticks_msec() / 1000.0 > _follow_until and _through < 0.02:
			_through = min(_through + delta * 0.3, 0.02)
		cue.pose(_shot_center, ball_r, _shot_phi, _shot_theta, _shot_a, _shot_b, -minf(_through, _room))
		if follow_t > 1.2:
			follow_t = -1.0
			cue.visible = false
	else:
		cue.visible = false


## How much of the way forward is done (0..1), `u` of the time gone: from rest, and at the
## ball as fast as the shot is.
func _swung(u: float) -> float:
	var s := minf(_shot_speed * _swing / _swing_from, 3.0)
	return u * u * ((3.0 - s) + (s - 2.0) * u)


const SWING_MIN := 0.06        # [s]
const SWING_MAX := 0.12        # a soft shot would take longer, but a delay is felt
var _shot_center := Vector3.ZERO
var _mirrored := PackedVector4Array()
var _tested := OS.get_cmdline_args().has("--script")   # tests run flat out
var _mirrored_cloth := Color.BLACK
var _lying := PackedVector4Array()

# Behind the cue a long lens from well back. Coming closer, the eye itself moves in, as
# a player bends down over the cue: the cue ball grows, the stands stay where they are.
const AIM_FOV := 30.0          # at EYE_BACK
const EYE_BACK := 0.98
const EYE_CLOSEST := 0.6
const EYE_FARTHEST := 2.6       # stepped back behind the cue, with the whole shot in sight
const LENS_GONE := 1.8          # from here on back the long lens of `aim_zoom` has eased off
const ALONG := 0.20            # how much the far end grows when all the way in (0.08 went unseen)
const STANDS := 7.5            # from the cue ball to the stands, about [m]
const OVER_CUE := 0.030        # the eye stays this far above the cue [m]: lower and it cuts into the butt
const CUE_BALL_LOW := 0.54      # how low the cue ball may sit in the picture: 0 the middle, 1 the edge
const CUE_BALL_STEEP := 0.75   # the same looking down on the table, where the far balls need the room
const TABLE_FOV := 42.0
const OVERVIEW := 3.45         # how far off the whole table is seen from [m]
const UP_AFTER := 0.35         # the hit itself is still seen from behind the cue [s]
const UP_WORTH := 1.5          # a shot shorter than this is not worth standing up for [s]
const UP_TIME := 0.9
const SKIP_TIME := 0.3         # "Tua": what is left of the shot goes by in this [s]
const DOWN_TIME := 0.5
const UP_PITCH := 0.48         # standing: looking down this steeply [rad]
const UP_LOWEST := 0.2
const UP_MARGIN := 1.05
const RAIL := 0.13             # from the cushion's nose to the outside of the table [m]
const TOP := 2.6               # and how high up, straight above it [m]
const TAP_MS := 250            # Tab let go sooner than this changes the view for good


func _save_screenshot(path: String) -> void:
	args.erase("screenshot")
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("screenshot saved: ", path)
	get_tree().quit()


## Tell every ball where the others are: they mirror each other.
## What the cue, from end to end, darkens and is mirrored in. Empty: there is none.
func _show_cue(ends: Array) -> void:
	var there := cue.visible and not ends.is_empty()
	TableBuilder.set_cue(ends[0] if there else Vector3.INF, ends[1] if there else Vector3.ZERO)
	if Look.bright():
		Look.cue(ball_nodes, ends if there else [Vector3(0, 100, 0), Vector3(0, 100, 1)], cue.front())


func _mirror_balls() -> void:
	var at := PackedVector4Array()
	var lies := PackedVector4Array()
	var turn := kroot.quaternion
	for n in ball_nodes:
		var p := n.global_position
		at.append(Vector4(p.x, p.y, p.z, 1.0 if n.visible else 0.0))
		var q := turn * n.quaternion
		lies.append(Vector4(q.x, q.y, q.z, q.w))
	var tint: Color = ClothPicker.COLORS[cloth_index][2]
	if at == _mirrored and lies == _lying and tint == _mirrored_cloth:
		return
	_mirrored = at
	_lying = lies
	_mirrored_cloth = tint
	cue.set_cloth(tint)
	if Look.bright():
		cue.follow({"balls": at, "lies": lies, "paint": ball_ids, "count": at.size()})
	TableBuilder.set_liner_balls(at)
	for n in ball_nodes:
		var m := n.material_override as ShaderMaterial
		m.set_shader_parameter("balls", at)
		m.set_shader_parameter("lies", lies)
		m.set_shader_parameter("paint", ball_ids)
		m.set_shader_parameter("count", at.size())
		m.set_shader_parameter("cloth_tint", tint)
	BallTextures.shadow().set_shader_parameter("cloth_tint", tint)


func _apply_samples(s: PackedFloat64Array) -> void:
	for i in ball_nodes.size():
		var o := i * 8
		var n := ball_nodes[i]
		var sh := ball_shadows[i] if i < ball_shadows.size() else null
		if s[o + 7] == 4.0:   # pocketed
			n.visible = false
			if sh:
				sh.visible = false
			continue
		n.visible = true
		n.position = Vector3(s[o], s[o + 1], s[o + 2])
		if s[o + 7] == 6.0:   # dropping down the pocket: no cloth under it
			sh.visible = false
		elif sh:
			# airborne balls: the shadow grows and fades with height (the shader tells it by the size)
			var lift: float = max(0.0, s[o + 2] - ball_r)
			sh.visible = lift < 0.25
			sh.position = Vector3(s[o], s[o + 1], 0.0006)
			sh.scale = Vector3.ONE * (1.0 + lift * 6.0)
		n.quaternion = _spun(s, i) * ball_base[i]


func _spun(s: PackedFloat64Array, i: int) -> Quaternion:
	var o := i * 8
	return Quaternion(s[o + 4], s[o + 5], s[o + 6], s[o + 3]).normalized()


## The kernel counts rotation from the start of each shot; carry it over so a ball
## stays as it came to rest instead of snapping back to how it was racked.
func _keep_orientation() -> void:
	var s: PackedFloat64Array = sim.sample(sim.duration())
	for i in ball_base.size():
		ball_base[i] = (_spun(s, i) * ball_base[i]).normalized()


func _reset_orientation() -> void:
	ball_base.clear()
	for i in ball_nodes.size():
		if i == 0:  # cue ball: dots showing to the player, not edge-on
			ball_base.append(CUE_DOTS)
		else:       # the others lie as they fell, any way up
			ball_base.append(_any_way_up())


## Every orientation equally likely.
func _any_way_up() -> Quaternion:
	var u := randf()
	var a := randf() * TAU
	var b := randf() * TAU
	return Quaternion(sqrt(1.0 - u) * sin(a), sqrt(1.0 - u) * cos(a), sqrt(u) * sin(b), sqrt(u) * cos(b))


func _cue_pos() -> Vector2:
	var p := ball_nodes[0].position
	return Vector2(p.x, p.y)


# ---- camera -----------------------------------------------------------------
func _mode_hint() -> String:
	if online.status() != "":
		return online.status()
	if picker.visible:
		return picker.hint()
	if Time.get_ticks_msec() / 1000.0 < _hint_until:
		return _hint
	if _from_top():
		return Lang.t("Thả Tab: về góc cũ")
	if _placing_tip():
		return Lang.t("Chọn áp phê")
	if _stroking:
		if shoot_style == "drag":
			return Lang.t("Lực %.1f m/s, thả chuột để đánh") % _drag_speed()
		return Lang.t("Lùi cơ %.0f cm, tay %.1f m/s") % [pull * 100.0, stroke_pad.live_speed()]
	if Input.is_key_pressed(KEY_R):
		return Lang.t("Nâng, hạ cơ")
	if Input.is_key_pressed(KEY_V):
		return Lang.t("Nhìn quanh bàn")
	if state == State.PLACE:
		var where := Lang.t("sau vạch đầu bàn") if hand == Hand.KITCHEN else Lang.t("chỗ nào cũng được")
		if touch_ui:
			return (Lang.t("Đặt bi cái sau vạch đầu bàn\n") if hand == Hand.KITCHEN else "") + Lang.t("Kéo bi để dời, vuốt chỗ khác để xoay")
		return Lang.t("Đặt bi cái (%s): rê chuột, bấm chuột trái để đặt. Giữ chuột phải: xoay góc nhìn. Tab: %s") % [where, Lang.t("toàn bàn") if aim_view else Lang.t("góc cơ")]
	if state == State.EDIT:
		return Lang.t("Kéo bi để xếp")
	if ai.step != AiPlayer.Step.IDLE:
		return ai.hint()
	if state == State.WAIT or state == State.MENU:
		return ""
	if not aim_view:
		return Lang.t("Chạm lên bàn để ngắm, vuốt để xoay") if touch_ui else Lang.t("Tab: về góc cơ")
	if touch_ui:
		return marks.why()
	return _keys_now()


## PC: the cue in hand and the keys that matter for this very shot.
func _keys_now() -> String:
	var lines := PackedStringArray()
	if state == State.AIM:
		lines.append(Lang.t(CUE_NAMES[cue_id]) + " (1 2 3)")
		if hand != Hand.NONE:
			lines.append(Lang.t("B: đặt lại bi cái"))
		if flow != null and flow.can_push():
			lines.append(Lang.t("P: thôi đẩy bi") if flow.push else Lang.t("P: gọi đẩy bi"))
		if flow != null and flow.may_call():
			lines.append(Lang.t("Nút giữa chuột hoặc K: gọi lỗ") if flow.called.is_empty() else Lang.t("K: bỏ gọi lỗ"))
		if marks.allowed():
			lines.append(Lang.t("D: điểm chết"))
			lines.append(Lang.t("G: tia laser"))
			if marks.spot_on or marks.laser_on:
				lines.append(Lang.t("N: đổi lỗ"))
			if marks.why() != "":
				lines.append(marks.why())
		if can_undo():
			lines.append(Lang.t("Z: đánh lại cú vừa rồi"))
	lines.append(Lang.t("H: phím điều khiển"))
	return "\n".join(lines)


## How much farther the camera stands on a screen squarer than 16:9 (a tablet), to
## keep the whole table in it.
func _narrow() -> float:
	var s := get_viewport().get_visible_rect().size
	return maxf(1.0, 16.0 / 9.0 * s.y / s.x)


## Seen from behind the cue ball (not from above, from the menu or in a replay).
func _at_the_cue() -> bool:
	return aim_view and (not watching or flow == null) and not _from_top() and not state in [State.REPLAY, State.EDIT, State.MENU] and not ball_nodes.is_empty()


## Seen from beside the friend who is about to shoot (beside.gd). The button for the whole table does that here too.
func _beside() -> bool:
	return online.playing() and watching and aim_view and not _from_top() and not ball_nodes.is_empty() \
		and ((state == State.AI and online.has_cue()) or (state == State.PLAYBACK and t < Beside.STAY))


## Tab is held: the table straight from above, only for as long as that.
func _from_top() -> bool:
	return (_tab_at >= 0 or (picker != null and picker.sweeping())) and not state in [State.REPLAY, State.EDIT, State.MENU]


## The table lies across the screen, the way round that is nearer to the view it is seen in now.
func _press_tab() -> void:
	if _stroking or state == State.EDIT:
		return
	lie_across()
	_tab_at = Time.get_ticks_msec()


func lie_across() -> void:
	if _at_the_cue():
		_top_yaw = -PI * 0.5 if cos(phi) > 0.2 else PI * 0.5
	else:
		_top_yaw = PI * 0.5 if sin(cam_yaw) >= 0.0 else -PI * 0.5


## After a tap the view changes over; after holding it goes back to what it was.
func _let_go_of_tab() -> void:
	if _tab_at < 0 or Input.is_key_pressed(KEY_TAB):
		return
	var tapped := Time.get_ticks_msec() - _tab_at < TAP_MS
	_tab_at = -1
	if tapped and state != State.EDIT and not menu.is_open():
		_set_aim_view(not aim_view)


## The lens makes up for the eye moving, as far as the stands go, all but a little: with
## the cue ball everything beyond it should come a touch nearer too.
func _wider(back: float) -> float:
	var near := maxf((EYE_BACK - back) / (EYE_BACK - EYE_CLOSEST), -0.58)
	return (EYE_BACK + STANDS) / (back + STANDS) / (1.0 + ALONG * near)


## The shot is away: the player straightens up to see the whole table, and bends down again
## for the next one. A shot that is over at once is watched from where it was played.
func _stand_up(delta: float) -> void:
	var up := false
	if state == State.PLAYBACK:
		up = _risen > 0.0 or (t > UP_AFTER and sim.show_until() > UP_WORTH)
	elif state == State.WAIT:
		up = _risen > 0.0
	_risen = clampf(_risen + (delta / UP_TIME if up else -delta / DOWN_TIME), 0.0, 1.0)
	if up:   # (bending down starts from where the player stood)
		_up_yaw = _shot_phi + look_yaw
		_up_pitch = clampf(UP_PITCH + look_pitch, UP_LOWEST, 1.45)


## Upright, looking the way the shot went: just far enough off for all four corners.
func _standing() -> Transform3D:
	var f := Vector3(cos(_up_yaw) * cos(_up_pitch), sin(_up_yaw) * cos(_up_pitch), -sin(_up_pitch))
	var right := Vector3(sin(_up_yaw), -cos(_up_yaw), 0.0)
	var over := right.cross(f)
	var screen := get_viewport().get_visible_rect().size
	var tall := tan(deg_to_rad(TABLE_FOV) * 0.5) / UP_MARGIN
	var wide := tall * screen.x / screen.y
	var off := 0.0
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			var q := Vector3((table_half.x + RAIL) * x, (table_half.y + RAIL) * y, 0.0)
			off = maxf(off, maxf(absf(q.dot(right)) / wide, absf(q.dot(over)) / tall) - q.dot(f))
	return Transform3D.IDENTITY.translated(kroot.to_global(-f * off * up_zoom)).looking_at(kroot.to_global(Vector3.ZERO), Vector3.UP)


## How much longer the lens is. With the ball in the hand on a touch screen a shorter one:
## room to see where it goes, and the ball clear of the button below. Stepping back it eases off.
func _lens() -> float:
	var long := minf(aim_zoom, 1.2) if touch_ui and state == State.PLACE else aim_zoom
	if UiKit.phone():
		# as long as a phone needs it, it would lose the balls out of the top of the picture when
		# looking down on them, and push the far ones under the scores when bent in close
		long = lerpf(long, minf(long, 1.4), smoothstep(0.18, 0.5, view_pitch))
		long *= lerpf(1.0, 0.9, clampf((EYE_BACK - aim_back) / (EYE_BACK - EYE_CLOSEST), 0.0, 1.0))
	return lerpf(long, minf(long, 1.0), smoothstep(EYE_BACK, LENS_GONE, aim_back))


func _aim_fov() -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(AIM_FOV) * 0.5) * _wider(aim_back) * sqrt(_narrow()) / _lens()))


func _cam_goal() -> Transform3D:
	if state == State.REPLAY:
		var v := replay.camera()
		if not v.is_empty():
			return Transform3D.IDENTITY.translated(kroot.to_global(v[0])).looking_at(kroot.to_global(v[1]), Vector3.UP)
	if _at_the_cue():
		# first person: the eye sits behind the cue ball along the aim line at
		# `view_pitch` above the cloth; V-look adds a temporary orbit. While the balls
		# run the view still rises and sinks there, but sideways the head turns, until the
		# player has stood up (_stand_up).
		var addressing := state in [State.AIM, State.PLACE, State.AI]
		var c := ball_nodes[0].position if addressing else _shot_center
		if _holds_ball():
			c = _stand
		var yaw := phi + (look_yaw if addressing else 0.0)
		var pitch: float = clamp(view_pitch + look_pitch, 0.04, 1.45)
		var back := aim_back
		if state == State.PLACE:   # stand back a little: room to see where the ball goes
			pitch = place_pitch
			back = maxf(back, EYE_BACK)
		var butt := deg_to_rad(_theta_deg())
		var lift := 0.0
		if butt < 0.3:                         # keep the eye above the butt of the cue
			pitch = maxf(pitch, butt + OVER_CUE / EYE_BACK)
			lift = maxf(0.0, OVER_CUE - back * (pitch - butt))
		var d := Vector3(cos(yaw), sin(yaw), 0)
		var eye_k := c - d * back * cos(pitch) + Vector3(0, 0, back * sin(pitch) + lift + ball_r)
		# towards just ahead of the cue ball, corrected for the lens and for the eye sinking
		# as it moves in: the stands keep their height in the picture as well
		var sunk := (EYE_BACK - back) * sin(pitch) - lift
		var ahead := d * (cos(pitch) + 0.06) + Vector3(0, 0, sunk * cos(pitch) / STANDS - (sin(pitch) + 0.0015) * _wider(back))
		# the longer lens cuts off below rather than at the top, where the balls are, as far
		# as the cue ball stays up in the picture with some of the cue under it
		var half := deg_to_rad(_aim_fov()) * 0.5
		var under := atan2(eye_k.z - c.z, Vector2(eye_k.x - c.x, eye_k.y - c.y).length()) - atan2(-ahead.z, Vector2(ahead.x, ahead.y).length())
		var lowest := atan(tan(half) * lerpf(CUE_BALL_LOW, CUE_BALL_STEEP, smoothstep(0.2, 0.5, pitch))) - under
		ahead = ahead.rotated(Vector3(sin(yaw), -cos(yaw), 0), clampf(lowest, 0.0, atan(tan(half) * _lens()) - half))
		if not addressing:
			ahead = ahead.rotated(Vector3(0, 0, 1), look_yaw)
		var low := Transform3D.IDENTITY.translated(kroot.to_global(eye_k)).looking_at(kroot.to_global(eye_k + ahead), Vector3.UP)
		return low if _risen <= 0.0 else low.interpolate_with(_standing(), smoothstep(0.0, 1.0, _risen))
	if _from_top():
		var up := -Vector3(sin(_top_yaw), 0, cos(_top_yaw))
		return Transform3D.IDENTITY.translated(Vector3.UP * TOP * _narrow()).looking_at(Vector3.ZERO, up)
	if _beside():
		var v := beside.view(_narrow())
		return Transform3D.IDENTITY.translated(kroot.to_global(v[0])).looking_at(kroot.to_global(v[1]), Vector3.UP)
	var target := Vector3.ZERO if state in [State.MENU, State.EDIT] else kroot.to_global(Vector3(cam_at.x, cam_at.y, 0.0))
	var pitch := cam_pitch
	if state == State.PLACE:
		pitch = maxf(cam_pitch, 1.1)
	elif state == State.EDIT:   # flat view: a ball lies where the pointer is
		pitch = 1.45
	if args.has("target"):   # debug: --target=x,y (kernel metres) for close-ups
		var tp := String(args["target"]).split(",")
		target = kroot.to_global(Vector3(float(tp[0]), float(tp[1]), 0.0))
	var off := Vector3(sin(cam_yaw) * cos(pitch), sin(pitch), cos(cam_yaw) * cos(pitch)) * cam_dist * _narrow()
	return Transform3D.IDENTITY.translated(target + off).looking_at(target, Vector3.UP)


# ---- input ------------------------------------------------------------------
func _unhandled_input(ev: InputEvent) -> void:
	if menu == null or _rehearsing > 0:
		return
	if menu.is_open():
		if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_ESCAPE:
			menu.back()
		return
	if state == State.REPLAY:
		if ev is InputEventKey:
			replay.key(ev)
		return
	if picker.sweeping():
		picker.sweep(ev)
		return
	if ev is InputEventKey:
		_on_key(ev)
		return
	if ev is InputEventScreenTouch:
		if ev.pressed and state != State.EDIT:
			_finger_down(ev.index, ev.position)
		return
	if state == State.EDIT:
		editor.input(ev)
		return
	if touch_ui and (ev is InputEventMouseMotion or (ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT)):
		return   # the same finger once more, as a mouse for the buttons
	if _from_top() and (ev is InputEventMouseMotion or (ev is InputEventMouseButton and ev.pressed)):
		return   # only looking: the aim stays as it was
	if state == State.PLACE and _place_input(ev):
		return
	if ev is InputEventMouseButton:
		if ev.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not touch_ui:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED   # click the table to play again
			return
		if ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(0.92)
		elif ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(1.08)
		elif ev.pressed and ev.button_index == MOUSE_BUTTON_MIDDLE:
			picker.toggle()
		elif ev.button_index == MOUSE_BUTTON_LEFT:
			if not aim_view:
				if ev.pressed and state == State.AIM:
					_aim_at(ev.position)
			elif ev.pressed:
				_begin_stroke()
			else:
				_end_stroke()
		return
	if ev is InputEventMouseMotion:
		_on_motion(ev)


## A finger that came down on the table belongs to it until it is lifted, whatever it
## slides over; buttons and sheets take theirs before this (_unhandled_input).
func _input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not GameSettings.mobile() and (ev.keycode == KEY_F11 or (ev.alt_pressed and ev.keycode in [KEY_ENTER, KEY_KP_ENTER])):
		get_viewport().set_input_as_handled()
		if not ev.echo:
			GameSettings.write("video/screen", "window" if GameSettings.full_screen(get_window()) else "full")
			GameSettings.apply_screen(get_window())
			if menu:
				menu.refresh()
		return
	if not touch_ui:
		return
	if ev is InputEventScreenTouch and not ev.pressed:
		_finger_up(ev.index, ev.canceled)
	elif ev is InputEventScreenDrag and _fingers.has(ev.index):
		_finger_drag(ev.index, ev.position)


func _finger_down(index: int, at: Vector2) -> void:
	var closing := spin_widget.visible or elev_sheet.visible
	_open_sheet(null)          # touching the table puts the sheets away, and does no more
	if closing or stroke_pad.is_active():   # (or a palm, with the cue in the other hand)
		return
	_fingers[index] = at
	if _fingers.size() == 2:
		_pinched = true
		if Time.get_ticks_msec() - int(_before["at"]) < PINCH_MS:   # the first one was part of it
			phi = _before["phi"]
			view_pitch = _before["pitch"]
			_tilt_px = 0.0
			place_pitch = _before["place"]
			if state == State.PLACE:
				_place_at(_before["ball"])
			_aim_changed()
		return
	if _fingers.size() > 2:
		return
	_pinched = false
	_swiped = false
	_finger_from = at
	_finger_at = Time.get_ticks_usec() / 1e6
	_finger_speed = 0.0
	_tilt_px = 0.0
	_tilt_speed = 0.0
	_finger_way = Vector2.ZERO
	_before = {"at": Time.get_ticks_msec(), "phi": phi, "pitch": view_pitch, "place": place_pitch, "ball": _cue_pos()}
	var ball: Vector3 = ball_nodes[0].global_position
	var rim := cam.unproject_position(ball + cam.global_basis.x * ball_r)
	var middle := cam.unproject_position(ball)
	_grip = middle - at
	_stand = ball_nodes[0].position
	_on_ball = at.distance_to(middle) < maxf(GRAB, middle.distance_to(rim) * 1.5)


func _finger_up(index: int, dropped := false) -> void:
	if not _fingers.has(index):
		return
	var at: Vector2 = _fingers[index]
	_fingers.erase(index)
	if _fingers.is_empty():
		if not (_pinched or _swiped or dropped or menu.is_open() or stroke_pad.is_active()) and state == State.AIM and marks.tap(at):
			pass
		elif not (_pinched or _swiped or dropped or aim_view or watching or menu.is_open() or stroke_pad.is_active()):
			if state == State.AIM:   # a tap on the whole table: aim there, or put the ball there
				_aim_at(at)
			elif state == State.PLACE:
				_place_at(_on_cloth(at))
		_pinched = false
		if state == State.AIM:
			_look_ahead()


func _finger_drag(index: int, at: Vector2) -> void:
	var was := _fingers.duplicate()
	_fingers[index] = at
	if menu.is_open() or state in [State.REPLAY, State.EDIT, State.MENU] or stroke_pad.is_active():
		return
	if _fingers.size() == 2:
		_two_fingers(was.values(), _fingers.values())
	elif _fingers.size() == 1 and not _pinched:   # what is left of a pinch does not aim
		_one_finger(at, at - was[index])


## One finger does everything but zoom. Behind the cue it aims along the table and tilts the
## view up and down; over the whole table it turns that. The ball in hand moves with a
## finger that came down on it.
func _one_finger(at: Vector2, by: Vector2) -> void:
	if not _swiped:
		_swiped = at.distance_to(_finger_from) > TAP_PX
	by *= UiKit.finger()
	if not _at_the_cue():
		if not _swiped:
			return
		if _holds_ball():
			return
		if _beside():
			beside.turn(-by.x * 0.004)
			return
		cam_yaw -= by.x * 0.004
		cam_pitch = clampf((maxf(cam_pitch, 1.1) if state == State.PLACE else cam_pitch) + by.y * 0.003, 0.15, 1.5)
		return
	if state == State.PLACE:
		if not _on_ball:   # beside the ball (_carry_ball): walk round it, look down on it or along the cloth
			phi -= by.x * 0.004
			_tilt_place(by.y * 0.003)
	elif state == State.PLAYBACK or state == State.WAIT:
		_turn_head(by)
	elif state == State.AIM:
		# no finger moves dead straight: tilting the view must not nudge the aim
		_finger_way = _finger_way * 0.8 + by.abs()
		var along := _finger_way.x / maxf(_finger_way.x + _finger_way.y, 0.001)
		phi -= by.x * 0.0025 * _finger_gain(by.length()) * aim_sens / _lens() * smoothstep(0.25, 0.5, along)
		_tilt_px += by.y * smoothstep(0.25, 0.5, 1.0 - along)
		_tilt_now += absf(by.y)
		_aim_changed()


## The up and down of the aiming finger, once a frame: a touch screen reports several times
## in one, and timed one by one those look like a very quick finger.
func _tilt_view(delta: float) -> void:
	if state != State.AIM or not _at_the_cue():
		_tilt_px = 0.0
		_tilt_speed = 0.0
		return
	_tilt_speed = lerpf(_tilt_speed, _tilt_now / maxf(delta, 0.001), 1.0 - exp(-12.0 * delta))
	_tilt_now = 0.0
	# paid out over a few frames, so that no single report is seen as a jerk
	var px := _tilt_px * (1.0 - exp(-20.0 * delta))
	_tilt_px -= px
	if absf(px) < 0.001:
		return
	# low over the cue a small angle changes the whole picture: gentler there, and with a
	# slow finger. No lower than the cue lets the eye go, or the way back up starts dead.
	var lowest := maxf(0.04, deg_to_rad(_theta_deg()) + OVER_CUE / EYE_BACK) if _theta_deg() < 17.0 else 0.04
	var near := clampf(view_pitch / 0.35, 0.3, 1.0)
	view_pitch = clampf(view_pitch + px * 0.003 * lerpf(0.3, 1.0, smoothstep(80.0, 900.0, _tilt_speed)) * near, lowest, 1.45)


func _holds_ball() -> bool:
	return state == State.PLACE and _on_ball and not watching and not _pinched and _fingers.size() == 1


## Keeps the ball in hand under the finger that holds it. The view stands still meanwhile,
## or the ball would run away from the finger; near the edge of the screen it moves on.
func _carry_ball(delta: float) -> void:
	if not _holds_ball() or not _swiped:
		return
	var at: Vector2 = _fingers.values()[0]
	if aim_view:
		var u := at / get_viewport().get_visible_rect().size * 2.0 - Vector2.ONE   # -1..1 across the screen
		var push := Vector2(signf(u.x) * smoothstep(0.76, 0.95, absf(u.x)), signf(u.y) * smoothstep(0.76, 0.95, absf(u.y)))
		var right := Vector2.from_angle(phi - PI * 0.5)
		var to := Vector2(_stand.x, _stand.y) + (right * push.x + right.orthogonal() * push.y) * 0.7 * delta
		var lim := Vector2(table_len * 0.25, table_len * 0.5)
		to = to.clamp(-lim, lim)
		_stand = Vector3(to.x, to.y, _stand.z)
	_place_at(_on_cloth(at + _grip))


## Behind the cue a pinch bends down over the ball or straightens up, straight along the
## cue line, and never leaves that view: the whole table has its button. From above it zooms to
## what is between the fingers. Two fingers do nothing else.
func _two_fingers(was: Array, now: Array) -> void:
	var from: Vector2 = (was[0] + was[1]) * 0.5
	var to: Vector2 = (now[0] + now[1]) * 0.5
	var apart: float = now[0].distance_to(now[1])
	var f := 1.0
	if apart > 40.0 and was[0].distance_to(was[1]) > 40.0:
		f = was[0].distance_to(was[1]) / apart
	if _at_the_cue() or _beside():
		_zoom(f)
		return
	var held := _under(from)
	cam_dist = clampf(cam_dist * f, 1.2, OVERVIEW)
	var here := _under(to)
	if held != Vector2.INF and here != Vector2.INF:
		cam_at += held - here
	var room := table_half * clampf((1.0 - cam_dist / OVERVIEW) * 1.6, 0.0, 1.0)   # all the way out: the middle
	cam_at = cam_at.clamp(-room, room)


## Where a screen point lies on the cloth once the camera has come to rest.
func _under(screen: Vector2) -> Vector2:
	var now := cam.global_transform
	var lens := cam.fov
	cam.global_transform = _cam_goal()
	cam.fov = TABLE_FOV
	var p := _on_cloth(screen)
	cam.global_transform = now
	cam.fov = lens
	return p


func _on_key(ev: InputEventKey) -> void:
	if ev.keycode == KEY_S and not touch_ui:
		if ev.pressed and not ev.echo and aim_view:
			_begin_stroke()
		elif not ev.pressed:
			_end_stroke()
		return
	if ev.keycode == KEY_V and not ev.pressed:
		if state == State.AIM:
			_look_ahead()   # releasing V eases the view back behind the cue
		return
	if not ev.pressed:
		return
	match ev.keycode:
		KEY_ESCAPE:
			if state == State.EDIT:
				_toggle_edit()
			else:
				_pause()
		KEY_TAB:
			if not ev.echo:   # (a held key keeps repeating)
				_press_tab()
		KEY_H:
			help_label.flip(shoot_style, flow != null and flow.game != "nine", marks.allowed(), online.playing())
		KEY_C when not online.playing():      # (there both play on the same)
			var next := (cloth_index + 1) % ClothPicker.COLORS.size()
			while not ClothPicker.unlocked(next):
				next = (next + 1) % ClothPicker.COLORS.size()
			_set_cloth(next)
		KEY_T:
			shoot_style = "drag" if shoot_style == "stroke" else "stroke"
			GameSettings.write("control/style", shoot_style)
			stroke_pad.release_fires = shoot_style == "drag"
			_apply_settings()
			_flash(Lang.t("Kiểu đánh: ") + (Lang.t("kéo-thả (kéo về rồi thả chuột)") if shoot_style == "drag" else Lang.t("đẩy cơ (kéo về rồi đẩy ra)")))
		KEY_BRACKETLEFT:
			_set_stroke(-0.1)
		KEY_BRACKETRIGHT:
			_set_stroke(0.1)
		KEY_LEFT:
			phi += deg_to_rad(0.05) * (10.0 if ev.shift_pressed else 1.0)
			_aim_changed()
		KEY_RIGHT:
			phi -= deg_to_rad(0.05) * (10.0 if ev.shift_pressed else 1.0)
			_aim_changed()
		KEY_UP:
			elev_slider.value = min(ELEV_MAX, elev_slider.value + 1.0)
		KEY_DOWN:
			elev_slider.value = max(0.0, elev_slider.value - 1.0)
		KEY_1, KEY_2, KEY_3:
			choose_cue(CUE_NAMES.keys()[ev.keycode - KEY_1])
		KEY_SPACE:
			if state == State.PLAYBACK:
				if not ev.echo:
					skip()
			elif shoot_style == "slider":
				_fire(minf(power, _hardest()))
		KEY_B:
			_toggle_place()
		KEY_P:
			if state == State.AIM:
				_toggle_push()
		KEY_K:
			if not ev.echo:
				picker.toggle()
		KEY_D:
			marks.flip("spot")
		KEY_G:
			marks.flip("laser")
		KEY_N:
			marks.next_pocket()
		KEY_X:
			replay.open()
		KEY_Z:
			undo()
		KEY_L:
			_toggle_edit()
		KEY_F:
			if state in [State.AIM, State.PLACE] and not _stroking:
				_rerack()
		KEY_F3:
			show_stats = not show_stats


func _set_stroke(by: float) -> void:
	var v := clampf(snappedf(GameSettings.read("control/stroke") + by, 0.1), 0.3, 2.0)
	GameSettings.write("control/stroke", v)
	stroke_pad.sensitivity = v * GameSettings.STROKE_UNIT
	_flash(Lang.t("Độ nhạy lực %.1f") % v)


func _look_ahead() -> void:
	look_yaw = 0.0
	look_pitch = 0.0


func _turn_head(r: Vector2) -> void:
	look_yaw -= r.x * 0.003   # (standing: round the table)
	var from := UP_PITCH if _risen > 0.0 else view_pitch
	look_pitch = clamp(look_pitch + r.y * 0.003, (UP_LOWEST if _risen > 0.0 else 0.04) - from, 1.45 - from)


## A slow finger aims finely, a quick one swings the cue round: no separate control.
func _finger_gain(px: float) -> float:
	var now := Time.get_ticks_usec() / 1e6
	var dt := clampf(now - _finger_at, 0.004, 0.05)
	_finger_at = now
	_finger_speed = lerpf(_finger_speed, absf(px) / dt, 0.35)
	return lerpf(0.12, 1.0, smoothstep(40.0, 600.0, _finger_speed))


## How far the hand has moved the mouse: what the mouse itself counts. Neither the pointer speed
## of the system (a captured mouse is read raw) nor the size of the window has a part in it.
static func hand_of(ev: InputEventMouseMotion) -> Vector2:
	return ev.screen_relative * HAND if ev.screen_relative != Vector2.ZERO else ev.relative      # (made up by a script)


func _on_motion(ev: InputEventMouseMotion) -> void:
	var r := hand_of(ev)
	var balls_run := aim_view and not watching and (state == State.PLAYBACK or state == State.WAIT)
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if follow_t >= 0.0 and Time.get_ticks_msec() / 1000.0 < _follow_until:
		# the hand keeps going after contact: the cue follows it through
		_through = clamp(_through - r.y * StrokePad.PX_TO_M * stroke_pad.sensitivity, 0.0, 0.25)
		return
	if balls_run:
		_turn_head(r)
		return
	if _placing_tip():   # also with the cue drawn back: it stays there meanwhile
		spin_widget.set_spin(spin_a + r.x * 0.004, tip_b - r.y * 0.004)   # from where the tip is seen
		return
	if _stroking:
		# mouse toward you (+y) draws the cue back
		# never bank travel beyond the full backswing: pushing forward must move
		# the cue at once, however far the mouse went back
		_stroke_acc = min(_stroke_acc + r.y, (StrokePad.PULL_MAX - StrokePad.ADDRESS) / StrokePad.PX_TO_M)
		if shoot_style == "drag":
			_stroke_acc = max(_stroke_acc, 0.0)
			pull = clamp(_stroke_acc * StrokePad.PX_TO_M, 0.0, StrokePad.PULL_MAX)
		else:
			stroke_pad.fine = 0.5 if Input.is_key_pressed(KEY_SHIFT) else 1.0
			stroke_pad.move_stroke(_stroke_acc)
			if not stroke_pad.is_active():
				_stroking = false   # struck
		if state != State.AIM:
			_stroking = false
		return
	if Input.is_key_pressed(KEY_R):
		if state == State.AIM:
			elev_slider.value = clamp(elev_slider.value - r.y * 0.15, 0.0, ELEV_MAX)
		return
	if Input.is_key_pressed(KEY_V):
		look_yaw -= r.x * 0.004
		look_pitch = clamp(look_pitch + r.y * 0.003, -0.3, 1.2)
		return
	if _beside():
		beside.turn(-r.x * 0.004)
		return
	if not aim_view or watching:
		cam_yaw -= r.x * 0.004
		cam_pitch = clamp(cam_pitch + r.y * 0.003, 0.15, 1.5)
		return
	if state == State.AIM:
		var k := 0.00025 if Input.is_key_pressed(KEY_SHIFT) else 0.0018
		phi -= r.x * k * aim_sens / _lens()   # (as fast across the screen as ever)
		_aim_changed()
	view_pitch = clamp(view_pitch + r.y * 0.003, 0.04, 1.45)


## PC: the mouse moves the tip over the cue ball.
func _placing_tip() -> bool:
	return state == State.AIM and not touch_ui \
		and (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_key_pressed(KEY_E))


func _begin_stroke() -> void:
	if stroke_pad == null or state != State.AIM or _stroking or _from_top() or shoot_style == "slider":   # (input can arrive before the HUD exists)
		return
	_stroking = true
	_stroke_acc = 0.0
	if shoot_style == "stroke":
		stroke_pad.begin_stroke(0.0)


func _end_stroke() -> void:
	if stroke_pad == null or not _stroking:
		return
	if shoot_style != "drag":
		# the pad may strike on release (hand still pushing), so clear the
		# flag only after it decides
		stroke_pad.end_stroke()
		_stroking = false
		pull = 0.0 if state == State.AIM else pull
		return
	_stroking = false
	if shoot_style == "drag":
		if pull > 0.01 and state == State.AIM:
			_fire(_drag_speed())
		pull = 0.0
	else:
		stroke_pad.end_stroke()


## Drag-and-release power, the same as on the touch pad (here the pull starts at the ball).
func _drag_speed() -> float:
	return minf(stroke_pad.pull_speed(pull + StrokePad.ADDRESS), StrokePad.V_MAX)


func _flash(text: String, secs := 2.5) -> void:
	_hint = text
	_hint_until = Time.get_ticks_msec() / 1000.0 + secs


func _zoom(f: float) -> void:
	if _at_the_cue() and _risen > 0.0 and state in [State.PLAYBACK, State.WAIT]:
		up_zoom = clampf(up_zoom * f, 0.5, 1.2)
	elif _at_the_cue():
		aim_back = clamp(aim_back * f, EYE_CLOSEST, EYE_FARTHEST)
	elif _beside():
		beside.closer(f)
	else:
		cam_dist = clamp(cam_dist * f, 1.0, 6.0)


## Where a screen point meets the ball-centre plane, in kernel metres (INF: nowhere).
func _on_cloth(screen: Vector2) -> Vector2:
	var hit = Plane(Vector3.UP, ball_r).intersects_ray(cam.project_ray_origin(screen), cam.project_ray_normal(screen))
	if hit == null:
		return Vector2.INF
	var k := kroot.to_local(hit)
	return Vector2(k.x, k.y)


func _aim_at(screen: Vector2) -> void:
	var k := _on_cloth(screen)
	var c := _cue_pos()
	if k == Vector2.INF or k.distance_to(c) < ball_r * 1.5:
		return
	phi = atan2(k.y - c.y, k.x - c.x)
	_aim_changed()


# ---- match ------------------------------------------------------------------
const EYES := [Vector3(0.05, 0.16, 1.55), Vector3(0.9, 1.1, 2.1), Vector3(0.0, 2.9, 0.1), Vector3(-1.6, 0.8, -1.9)]   # to the balls, across the table, from above, the other way
const REHEARSED := 1.5         # at most [s]
var _rehearsing := 0           # pictures of it so far, counted from 1; 0: none is going on
var _smooth := 0               # quick ones in a row


## What a game can need later is drawn once now, behind the picture that is held or the curtain: whatever is
## loaded, painted or compiled when it is first seen would be a hitch in the middle of a shot.
func _rehearse() -> void:
	for id in [online.friend_cue, CueParts.PLAIN, rival_cue, CueParts.chosen()]:
		cue.dress(id)
	var hud_was := hud_layer.visible
	hud_layer.visible = true
	ui.rehearse(true)
	film.visible = true
	_smooth = 0
	_rehearsing = 1
	var since := Time.get_ticks_msec()
	while _smooth < 4 and Time.get_ticks_msec() - since < REHEARSED * 1000.0:
		await get_tree().process_frame
	_rehearsing = 0
	ui.rehearse(false)
	hud_layer.visible = hud_was
	film.visible = false
	cue.take(cue_id)
	cue.visible = false
	marks.clear()
	_fit_cue()
	cam.global_transform = _cam_goal()


func _rehearse_picture(delta: float) -> void:
	cam.look_at_from_position(EYES[_rehearsing % EYES.size()], Vector3.ZERO)
	cam.fov = TABLE_FOV
	cam.h_offset = 0.0
	Look.focus(cam, table_half)
	_mirror_balls()
	cue.visible = true
	cue.pose(ball_nodes[0].position, ball_r, phi, 0.1, 0.0, 0.0, 0.05)
	cue.show_all()
	_show_cue(cue.ends())
	marks.show_all()
	_smooth = _smooth + 1 if _rehearsing > EYES.size() * 2 and delta < 0.022 else 0
	_rehearsing += 1


func _play(cfg: Dictionary) -> void:
	_strike_set()
	_own_cloth()
	intro.stop()
	var waits := menu.is_open() and not _tested
	if menu.is_open():
		intro.hold()
		if _hall_wanted() != _hall_id:       # this takes a moment: the button has been heard first
			await get_tree().process_frame
			await get_tree().process_frame
	_set_hall()
	rival_cue = cfg.get("cue", CueParts.PLAIN)
	menu.close()
	if waits:
		await _rehearse()
	hud_layer.visible = true
	ui.hush()
	cam_yaw = PI * 0.5
	flow = null
	_leave_practice()
	if cfg["mode"] == "practice":
		intro.let_go()
		ui.board.show_flow(null)
		_capture_mouse()
		state = State.AIM
		if cfg.get("drill", "") != "":
			practice.start(cfg["drill"])
		else:
			_rerack()
		return
	flow = MatchFlow.new(sim)
	in_cup = cfg["mode"] == "cup"
	flow.solo = cfg["mode"] == "solo"
	flow.play_as(cfg)
	flow.names = cfg.get("names", flow.names)
	flow.ai = cfg.get("ai", [0, 0])
	if in_cup:
		flow.cues = [CueParts.chosen(), rival_cue]
	stats = Stats.new() if flow.ai[0] == 0 and flow.ai[1] > 0 else null
	earnings = Earnings.new()
	if not _films():
		intro.let_go()
		_start_rack()
		return
	_fresh_rack()
	state = State.WAIT
	hud_layer.visible = false
	_capture_mouse()
	_after_film = func():
		hud_layer.visible = true
		_start_rack()
	var who := Lang.t("Chơi một mình") if flow.solo else "%s – %s" % [flow.names[0], flow.names[1]]
	intro.play("match", HALL_DEPTH[_hall_id], ClothPicker.HALLS[_hall_id] + ("" if flow.solo else ", " + flow.target().to_lower()), who)


const HALL_DEPTH := {"studio": 9.4, "hanoi": 7.6, "emerald": 6.6, "red": 6.0, "club": 4.8, "street": 4.5}   # how far back a film may start [m]
var _after_film := Callable()
# Drawn live, the opening is always the same: in this hall, on this cloth, with the plain cue, the balls
# turned the same way (as in tools/film_opening.gd). The menu hides the table, so the
# hall of the player, if it is another, is loaded only when it is to be seen: never two for one start.
const FILM_HALL := "studio"
const FILM_CLOTH := "light_grey"
const FILM_LIE := 2
var _film_hall := ""           # that, as long as it stands there for the film
var _shots: FilmShots          # of the opening film, while it runs; of a finished one only their sounds
var _heard := ""               # the one of them whose sounds are on


func _films() -> bool:
	return GameSettings.read("video/intro") and not _tested and not args.has("screenshot")


## The film is over: from now on the hall, the cloth and the cue are the player's own.
func _strike_set() -> void:
	if _film_hall == "":
		return
	_film_hall = ""
	_lay_cloth(ClothPicker.load_choice())
	_fit_cue()


## The game opens with a film; then the menu.
func _open() -> void:
	if not _films():
		go_home()
		return
	state = State.WAIT
	hud_layer.visible = false
	help_label.visible = false
	_fresh_rack(FilmShots.RACK)
	_shots = FilmShots.new(TABLE_ID)
	if _film_hall != "":
		seed(FILM_LIE)
		_reset_orientation()
		randomize()
		cue.dress(CueParts.PLAIN)
	_heard = ""
	if not Intro.finished():
		ball_base[ball_ids.find(9)] = FilmShots.nine_up(kroot.quaternion)
		TableBuilder.set_gloss(1.0)
	_after_film = func():
		TableBuilder.set_gloss(0.0)
		hall.dusk(1.0)
		_shots = null
		if intro.whole:
			GameSettings.write("game/film_seen", true)
		go_home()
	intro.play("opening", HALL_DEPTH[_hall_id])
	intro.whole = not GameSettings.read("game/film_seen")


## The camera of the film, its focus, and the balls when the film has the break in it.
func _film_frame() -> void:
	if intro.screening():
		_hear_film()
		return
	cam.global_transform = intro.view()
	cam.fov = intro.lens()
	cam.h_offset = -intro.side()
	var pane := menu.window() if menu else Rect2()
	if pane.has_area() and not intro.playing():
		var s := get_viewport().get_visible_rect().size
		intro.look_through(cam, pane, s.x / s.y)
	var sharp := intro.focus()
	if sharp > 0.0 and GameSettings.level() != "low" and (_shots != null or GameSettings.read("video/soft_hall")):
		var a := cam.attributes as CameraAttributesPractical
		if a == null:
			a = CameraAttributesPractical.new()
			a.dof_blur_far_enabled = true
			a.dof_blur_near_enabled = true
			a.dof_blur_amount = 0.09
			cam.attributes = a
		a.dof_blur_far_distance = sharp * 1.16
		a.dof_blur_far_transition = sharp * 1.3
		a.dof_blur_near_distance = sharp * 0.86
		a.dof_blur_near_transition = sharp * 0.4
	else:
		cam.attributes = null
	if intro.warming() and intro.warmed() >= 0.99:  # and once as it will be drawn in the game
		Look.focus(cam, table_half)
	if _shots == null or not intro.playing():       # nothing is played in the others
		_apply_samples(sim.rest_samples())
		cue.visible = false
		_show_cue([])
		return
	hall.dusk(intro.house())
	var shot := intro.shot()
	var clock := intro.break_clock()
	_apply_samples(_shots.balls(shot, clock))
	film.visible = shot == "break"
	var back := intro.pull()
	cue.visible = back != INF
	if cue.visible:
		_shots.pose(cue, shot, back, ball_r, table_half)
	var ends := cue.ends()
	_show_cue(ends)
	if not intro.warming():
		_hear_film()


## The balls of the opening film are heard as they meet.
func _hear_film() -> void:
	var shot := intro.shot()
	var clock := intro.break_clock()
	if clock == -INF:
		return
	if _heard != shot:
		_heard = shot
		sound.begin(_shots.sounds(shot))
	sound.advance(clock, 0.0)


## A friend has come into the room, or I into theirs. The first rack follows from online.gd.
func start_online(names: Array, game: Dictionary, remote: int) -> void:
	for id in [online.friend_cue, CueParts.chosen()]:      # (the rest was rehearsed at the start: nobody here can wait)
		cue.dress(id)
	menu.close()
	intro.stop()
	_strike_set()
	_set_hall()
	_lay_cloth(ClothPicker.index_of(online.cloth))
	hud_layer.visible = true
	ui.hush()
	ui.close_dialog()
	cam_yaw = PI * 0.5
	flow = null
	_leave_practice()
	in_cup = false
	rival_cue = CueParts.PLAIN
	stats = null
	earnings = Earnings.new()
	flow = MatchFlow.new(sim)
	flow.names = names
	flow.play_as(game)
	flow.remote = remote
	flow.cues[remote] = online.friend_cue
	flow.cues[1 - remote] = CueParts.chosen()
	ui.meet([[names[1 - remote], CueParts.chosen(), CueLog.of(CueParts.chosen()).get("racks", 0)], [names[remote], online.friend_cue, online.friend_racks]] \
		if not online.ranked else [[names[1 - remote], CueParts.chosen(), 0, online.points[1 - remote]], [names[remote], online.friend_cue, 0, online.points[remote]]])
	menu.ranked = online.ranked
	menu.stranger = {"id": online.stranger, "name": online.friend} if online.stranger != "" else {}
	state = State.WAIT
	_capture_mouse()


## A fresh rack for a match online; the guest then lays it out as the host has it.
func deal() -> void:
	helped = false
	ui.close_dialog()
	_fresh_rack()
	ui.board.show_flow(flow)


## The friend's stroke, played here from the table they had. Nothing happens if it is none.
func friend_shoots(m: Dictionary) -> void:
	var stroke := str(m.get("stroke"))
	var s: PackedFloat64Array = sim.read_stroke(stroke)
	if s.is_empty() or not sim.lay_table(str(m.get("table"))):
		return
	_apply_samples(sim.rest_samples())
	if CUE_NAMES.has(str(m.get("cue"))):
		_take_cue(str(m["cue"]))
	phi = s[1]
	show_ai_aim(PackedFloat64Array([0.0, 0.0, 0.0, s[0], s[1], s[2], s[3], s[4]]))
	spin_a = s[3]
	spin_b = s[4]
	if m.get("push") == true:
		ui.announce(Lang.t("%s đẩy bi") % flow.names[flow.shooter()])
	state = State.AIM
	_fire(s[0], stroke)
	if state == State.AIM:   # refused: their word on how it ended will do
		state = State.AI


## The table is as the friend says (online.gd has laid it): show it and go on from there.
func take_table(r: Dictionary, seat: int) -> void:
	sound.stop()
	follow_t = -1.0
	_let_go_of_cue()
	ui.close_dialog()
	_apply_samples(sim.rest_samples())
	_racked = flow.is_break()
	if _racked:
		_lay_film()
	else:
		film.visible = false
	go_on(r, seat)


func _let_go_of_cue() -> void:
	_stroking = false
	stroke_pad.cancel()
	pull = 0.0


## My clock has run out (online only).
func out_of_time() -> void:
	_let_go_of_cue()
	var seat := flow.shooter()
	var r := flow.time_out()
	online.tell(r, seat)
	go_on(r, seat)


## The other one has gone, or the line for good.
func online_over(why: String) -> void:
	menu.close()
	sound.stop()
	_let_go_of_cue()
	film.visible = false
	follow_t = -1.0
	state = State.WAIT
	var ways := [[Lang.t("Về menu"), go_home]]
	if not menu.stranger.is_empty():
		ways.append([Lang.t("Báo cáo, chặn"), menu.about_stranger.bind(online_over.bind(why))])
	ui.ask(Lang.t("Trận đấu dừng lại"), why, ways)


## A ranked match is over, and this is what it was worth. `gone`: the other one has left it.
func ranked_over(what: Dictionary, gone := false) -> void:
	if menu.awaits_rank():             # it ended at the table, and that has been said
		menu.rank_told(what)
		return
	_stop_play()
	var won: Variant = what["won"]
	var line: String = {
		"left": Lang.t("%s đã bỏ trận") % online.friend if won == true else Lang.t("Bạn đã bỏ trận"),
		"absent": Lang.t("Đối thủ không vào bàn") if won == true else Lang.t("Trận không bắt đầu được"),
		"argued": Lang.t("Hai máy tính ra kết quả khác nhau, trận này không tính điểm"),
		"cut": Lang.t("Cả hai cùng mất mạng, trận này không tính điểm"),
	}.get(what["why"], Lang.t("Trận này không tính điểm"))
	menu.rank_over(Lang.t("Thắng") if won == true else Lang.t("Thua") if won == false else Lang.t("Trận bị hủy"), line, PurseView.earned(earnings) if gone else null)
	menu.rank_told(what)


## Ranked, and the line is gone for good or there was never a match.
func ranked_off(why: String) -> void:
	if state == State.MENU:
		menu.rank(why)
		return
	if menu.awaits_rank():
		menu.rank_told({})
		return
	_stop_play()
	menu.rank_over(Lang.t("Trận đấu dừng lại"), why, null)
	menu.rank_told({})


func _stop_play() -> void:
	sound.stop()
	_let_go_of_cue()
	film.visible = false
	follow_t = -1.0
	state = State.WAIT if flow else State.MENU
	ui.close_dialog()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func go_home() -> void:
	online.leave()
	_own_cloth()
	sound.stop()
	intro.stop()
	ai.cancel()
	watching = false
	flow = null
	_leave_practice()
	state = State.MENU
	cam_pitch = 0.72
	cam_at = Vector2.ZERO
	cam_dist = OVERVIEW
	hud_layer.visible = false
	help_label.visible = false
	follow_t = -1.0
	ui.close_dialog()
	ui.board.show_flow(null)
	_fresh_rack()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu.home()
	intro.loop("home")


func _pause() -> void:
	if state == State.MENU or ui.dialog_open():
		return
	_stroking = false
	stroke_pad.cancel()
	pull = 0.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu.pause(("online" if online.playing() else ("solo" if flow.solo else "match")) if flow else ("free" if practice.drill.is_empty() else "drill"))


func _resume() -> void:
	menu.close()
	if not ui.dialog_open():   # (online a rack can end behind the menu)
		_capture_mouse()


func _start_rack() -> void:
	flow.start_rack()
	helped = false
	if stats:
		stats.start_rack()
	earnings.start_rack()
	_fresh_rack()
	ui.board.show_flow(flow)
	if flow.solo:
		ui.announce(Lang.t("Ván %d") % flow.rack, Lang.t("Phá bi, rồi đánh từ bi nhỏ tới bi %d") % flow.balls())
	else:
		ui.announce(Lang.t("%s phá bi") % flow.names[flow.shooter()], Lang.t("%s, tỉ số %d – %d") % [flow.target(), flow.score[0], flow.score[1]])
	_begin_turn(Hand.KITCHEN)


func _begin_turn(h: Hand) -> void:
	hand = h
	picker.close()
	push_btn.set_pressed_no_signal(false)
	_capture_mouse()
	var was := watching
	watching = flow.ai[flow.shooter()] > 0 or flow.shooter() == flow.remote
	online.turn()
	beside.leave()
	_fit_cue()
	if watching:
		state = State.AI
		_take_cue(_usual_cue())
		if online.playing():
			_aim_at_ball(flow.aim_ball())
			show_ai_aim(PackedFloat64Array([0, 0, 0, 0, 0, 0, 0, 0]))
			pull = 0.02
		else:
			ai.take_turn()
		return
	if was:   # back to the player's own cue
		spin_widget.set_spin(0.0, 0.0)
		elev_deg = elev_slider.value
		pull = 0.0
	_aim_at_ball(flow.aim_ball())
	if hand != Hand.NONE:
		_begin_place()
	else:
		_begin_aim()


## Between shots, on the player's own turn or once the rack is over.
func can_replay() -> bool:
	return not _stroking and state in [State.AIM, State.PLACE, State.WAIT] and sim.has_replay() and not online.playing()


## Once the cue ball is away. Not online: two see the same shot, for as long as it takes.
func can_skip() -> bool:
	return state == State.PLAYBACK and t > 0.0 and _rush == 0.0 and not online.playing()


## "Tua": no waiting for the balls. They run on to where they stop in a blink, unheard.
func skip() -> void:
	if can_skip():
		sound.stop()
		_rush = maxf(sim.show_until() + 0.25 - t, 0.0) / SKIP_TIME + 1.0


## The computer has settled on its shot: show the tip offset and the cue angle.
func show_ai_aim(shot: PackedFloat64Array) -> void:
	spin_widget.set_spin(shot[6], shot[7])
	tip_b = shot[7]
	spin_widget.show_tip(tip_b, -1.0)
	elev_deg = rad_to_deg(shot[5])
	min_elev = 0.0


func ai_strike(shot: PackedFloat64Array) -> void:
	phi = shot[4]
	show_ai_aim(shot)
	spin_a = shot[6]
	spin_b = shot[7]
	state = State.AIM
	_fire(shot[3])
	if state == State.AIM:   # refused by the kernel (never seen): think again
		state = State.AI
		ai.take_turn()


func _begin_aim() -> void:
	state = State.AIM
	_look_ahead()
	_pick_up_cue()
	_aim_changed()


## The shot has run out: referee it, tidy the table and pass the turn.
func _settle() -> void:
	sound.stop()
	film.visible = false
	follow_t = -1.0
	_keep_orientation()
	if flow == null and not practice.drill.is_empty():
		practice.judge(sim.first_hit())
		return
	if flow == null:
		sim.commit_shot()
		_return_cue_ball()
		_apply_samples(sim.rest_samples())
		hand = Hand.ANYWHERE
		_begin_aim()
		return
	if flow.shooter() == flow.remote:   # their device is the referee of their shot
		state = State.WAIT
		return
	var seat := flow.shooter()
	var mine := seat == 0
	var breaking := flow.is_break()
	var push := flow.push
	var r := flow.settle()
	if stats:
		stats.shot(mine, breaking, push, r)
		earnings.shot(stats, mine, breaking, r, flow.ai[1])
		if flow.match_winner() >= 0:
			stats.match_over(flow.match_winner() == 0, flow.ai[1])
			earnings.match_over(flow.match_winner() == 0, flow.ai[1])
	if in_cup and flow.match_winner() >= 0:
		if Cup.report(flow.score[0], flow.score[1]):
			earnings.title(Cup.current()["cup"])
	if "bad-break" in r["fouls"]:   # all over again
		_fresh_rack()
	_return_cue_ball()
	_apply_samples(sim.rest_samples())
	if online.playing():
		online.tell(r, seat)
	go_on(r, seat)


## What `seat` has just done is judged: say so, and on with the match.
func go_on(r: Dictionary, seat: int) -> void:
	var who: String = flow.names[seat]
	ui.board.queue_redraw()
	state = State.WAIT
	if flow.solo:
		_solo_next(r)
		return
	if r["winner"] >= 0:
		_rack_over(r)
		return
	if r["ask"]:
		_ask_push(who, r)
		return
	var next: String = flow.names[flow.shooter()]
	if r.get("rack", false):
		var rule := online.clock_rule()
		ui.announce(Lang.t("%s phá bi") % next, "%s, %s" % [flow.target(), rule] if rule != "" and flow.score == [0, 0] \
			else Lang.t("%s, tỉ số %d – %d") % [flow.target(), flow.score[0], flow.score[1]])
		_begin_turn(Hand.KITCHEN)
		return
	var paid := flow.paid(r)
	if not r["fouls"].is_empty():
		UiSound.play("foul")
		var why: Array = r["fouls"].map(func(c): return Lang.t(MatchFlow.FOULS.get(c, c)))
		var sub := ("" if paid == "" else Lang.t("Đền bi: %s. ") % paid) + (Lang.t("%s được phá") if "time" in r["fouls"] and flow.is_break() else Lang.t("%s được đặt bi tự do")) % next
		if "bad-break" in r["fouls"]:
			sub = Lang.t("%s phá lại") % next
		if flow.fouls_of(1 - flow.shooter()) == 2:
			sub += Lang.t(". %s đã 2 lỗi liên tiếp, thêm lỗi nữa là thua ván") % who
		ui.announce(Lang.t("Lỗi: ") + ", ".join(why), sub, true, 3.5)
	elif not (r["potted"].is_empty() and r.get("lifted", []).is_empty()):
		var ids: Array = r["potted"].map(func(b): return str(b))
		var back := ", ".join(r.get("lifted", []).map(func(b): return str(b)))       # 3-6-9: potted by luck
		var what := Lang.t("Ăn rùa bi %s, nhặt lên") % back
		if not ids.is_empty():
			what = Lang.t("Vào bi ") + ", ".join(ids) + ("" if paid == "" else ": " + paid) + ("" if back == "" else Lang.t(". Bi %s ăn rùa, nhặt lên") % back)
		ui.announce(what, Lang.t("%s đánh tiếp") % next if next == who else Lang.t("Lượt của %s") % next)
	else:
		ui.announce(Lang.t("Lượt của %s") % next)
	var share := flow.new_groups()
	if share != "" and r["fouls"].is_empty():
		ui.announce(share, Lang.t("%s đánh tiếp") % next if next == who else Lang.t("Lượt của %s") % next, false, 3.5)
	if flow.is_break():   # nobody has broken yet
		_begin_turn(Hand.KITCHEN)
		return
	_begin_turn(Hand.ANYWHERE if r["hand"] else Hand.NONE)


## Alone at the table, by the rules: a miss or a foul only costs a visit.
func _solo_next(r: Dictionary) -> void:
	if r["winner"] >= 0:
		_solo_over(r["winner"] == 0, _solo_record(r["winner"] == 0))
		return
	if not r["fouls"].is_empty():
		UiSound.play("foul")
		var why: Array = r["fouls"].map(func(c): return Lang.t(MatchFlow.FOULS.get(c, c)))
		var sub := Lang.t("Đặt bi cái tự do, lượt %d") % flow.visits
		if flow.fouls_of(0) == 2:
			sub += Lang.t(". Đã 2 lỗi liên tiếp, thêm lỗi nữa là thua ván")
		ui.announce(Lang.t("Lỗi: ") + ", ".join(why), sub, true, 3.5)
	elif r["uncalled"]:
		ui.announce(Lang.t("Vào bi %s mà không gọi") % ", ".join(r["potted"].map(func(b): return str(b))), Lang.t("Lượt %d") % flow.visits)
	elif not r["potted"].is_empty():
		ui.announce(Lang.t("Vào bi ") + ", ".join(r["potted"].map(func(b): return str(b))), Lang.t("Đánh tiếp"))
	else:
		ui.announce(Lang.t("Không vào bi"), Lang.t("Lượt %d") % flow.visits)
	_begin_turn(Hand.ANYWHERE if r["hand"] else Hand.NONE)


func _solo_record(cleared: bool) -> bool:
	var best: int = GameSettings.read(flow.record_key())
	if not cleared or helped or (best > 0 and flow.visits >= best):
		return false
	GameSettings.write(flow.record_key(), flow.visits)
	return true


func _solo_over(cleared: bool, record: bool) -> void:
	var title := Lang.t("Thua ván: 3 lỗi liên tiếp")
	if cleared:
		title = Lang.t("Dọn bàn ngay lượt đầu") if flow.visits == 1 else Lang.t("Hết ván sau %d lượt") % flow.visits
	var best: int = GameSettings.read(flow.record_key())
	var line := Lang.t("%d lỗi trong ván") % flow.fouls if flow.fouls > 0 else Lang.t("Không phạm lỗi nào")
	if record:
		line += Lang.t("\nKỷ lục mới")
	elif cleared and helped:
		line += "\n" + Lang.t(Practice.NO_RECORD)
	elif best > 0:
		line += Lang.t("\nKỷ lục: %d lượt") % best
	var choices := [[Lang.t("Ván tiếp theo"), _start_rack], [Lang.t("Xem cú cuối"), func(): replay.open(_solo_over.bind(cleared, record))], [Lang.t("Về menu"), go_home]]
	if not cleared:
		choices.insert(1, [Lang.t("Đánh lại cú vừa rồi"), undo])
	ui.ask(title, line, choices)


## From the pause menu: leave this rack as it is.
func new_solo_rack() -> void:
	sound.stop()
	follow_t = -1.0
	ui.close_dialog()
	_start_rack()


func _rack_over(r: Dictionary, seen := false) -> void:
	var champion := flow.match_winner()
	if not seen and in_cup and champion == 0 and Cup.finished():
		UiSound.play("cup")
	var w: String = flow.names[champion if champion >= 0 else r["winner"]]   # (for points they can differ)
	var how: String = Lang.t(MatchFlow.ENDS.get(r["by"], ""))
	if "%s" in how:
		how = how % flow.names[1 - r["winner"]]
	if flow.paid(r) != "":
		how += "\n" + flow.paid(r)
	var line := "%s\n%s  %d – %d  %s" % [how, flow.names[0], flow.score[0], flow.score[1], flow.names[1]]
	var mine: bool = flow.ai[r["winner"]] == 0 and flow.remote != r["winner"]
	if in_cup and champion < 0 and Rivals.known(flow.names[1]):
		line += "\n\n%s: \u201c%s\u201d" % [flow.names[1], Rivals.pick(Rivals.LOST if int(r["winner"]) == 0 else Rivals.WON, flow.score[0] * 3 + flow.score[1])]
	var again := [Lang.t("Xem cú cuối"), func(): replay.open(_rack_over.bind(r, true))]
	if online.playing():
		var done := flow.match_winner() >= 0
		if not seen:
			var me := 1 - flow.remote          # (the guest sits on the second chair)
			earnings.net_rack(int(r["winner"]) == me, done, champion == me)
		if done and online.ranked:
			_stop_play()
			menu.rank_over(Lang.t("Thắng") if mine else Lang.t("Thua"), "%s  %d – %d  %s" % [flow.names[0], flow.score[0], flow.score[1], flow.names[1]], PurseView.earned(earnings))
			return
		ui.ask(Lang.t("%s thắng %s") % [w, Lang.t("trận") if done else Lang.t("ván")], line, [[Lang.t("Đấu lại") if done else Lang.t("Ván tiếp theo"), online.ready_for_next], [Lang.t("Rời phòng"), go_home]] if not online.ranked else [[Lang.t("Ván tiếp theo"), online.ready_for_next]], PurseView.earned(earnings), mine)
		return
	if in_cup and flow.match_winner() >= 0:
		var run := Cup.current()
		var cup: String = Lang.t(Cup.CUPS[run["cup"]]["name"])
		var title := Lang.t("Vào %s") % Lang.t(Cup.ROUNDS[run["round"]]).to_lower()
		if run.get("out", false):
			title = Lang.t("Dừng bước ở %s") % Lang.t(Cup.ROUNDS[run["round"]]).to_lower()
		elif Cup.finished():
			title = Lang.t("Vô địch %s") % cup
			if Cup.wins(run["cup"]) == 1:
				line += Lang.t("\nPhần thưởng: %s. Cơ lấy ở Cửa hàng%s") % [Cup.prizes(run["cup"]), Lang.t(", nỉ chọn lúc vào bàn") if Cup.CUPS[run["cup"]].has("cloths") else ""]
		ui.ask(title, line, [[Lang.t("Đi tiếp"), _to_bracket], again], PurseView.earned(earnings), mine)
	elif flow.match_winner() >= 0:
		ui.ask(Lang.t("%s thắng trận") % w, line, [[Lang.t("Đấu lại"), _rematch], again, [Lang.t("Về menu"), go_home]], PurseView.earned(earnings), mine)
	else:
		ui.ask(Lang.t("%s thắng ván") % w, line, [[Lang.t("Ván tiếp theo"), _start_rack], again, [Lang.t("Về menu"), go_home]], PurseView.earned(earnings), mine)


func _to_bracket() -> void:
	go_home()
	menu.bracket()


func _rematch() -> void:
	flow.score = [0, 0]
	_start_rack()


func _ask_push(pusher: String, r: Dictionary) -> void:
	if online.playing() and flow.shooter() != flow.remote:   # I have pushed out: the friend decides
		return
	if flow.ai[1 - flow.shooter()] > 0:
		ai.judge_push()
		return
	var other: String = flow.names[1 - flow.shooter()]
	var what := Lang.t("%s đã đẩy bi") % pusher
	if flow.asked() == "wrongful_pot":
		what = Lang.t("%s vào bi %s không gọi") % [pusher, ", ".join(r["potted"].map(func(b): return str(b)))]
	ui.ask(what, Lang.t("%s chọn: tự đánh, hay bắt %s đánh tiếp?") % [other, pusher], [
		[Lang.t("%s đánh") % other, _answer_push.bind(false)],
		[Lang.t("%s đánh tiếp") % pusher, _answer_push.bind(true)],
	])


func _answer_push(pusher_shoots: bool) -> void:
	flow.answer_push(pusher_shoots)
	if online.playing():
		online.tell(Online._result({}), flow.shooter())
	ui.board.queue_redraw()
	ui.announce(Lang.t("Lượt của %s") % flow.names[flow.shooter()])
	_begin_turn(Hand.NONE)


func _toggle_push() -> void:
	if (state != State.AIM and state != State.AI) or flow == null or not flow.can_push():
		return
	flow.push = not flow.push
	flow.called = {}
	picker.close()
	push_btn.set_pressed_no_signal(flow.push)
	if flow.push:
		ui.announce(Lang.t("Đẩy bi"), Lang.t("Cú này không cần chạm bi hay băng, đối thủ chọn ai đánh tiếp"))


## A pocketed cue ball comes back near the head spot, wherever there is room.
func _return_cue_ball() -> void:
	if sim.rest_samples()[7] != 4.0:
		return
	var head := Vector2(0.0, -table_len * 0.25)
	for k in 400:   # a widening spiral
		var p := head + Vector2.from_angle(k * 2.4) * ball_r * 0.5 * sqrt(k)
		if sim.spot_free(0, p.x, p.y) and sim.place_ball(0, p.x, p.y):
			return


func _aim_at_ball(id: int) -> void:
	var i := ball_ids.find(id)
	if i <= 0 or not ball_nodes[i].visible:
		return
	var d := ball_nodes[i].position - ball_nodes[0].position
	phi = atan2(d.y, d.x)


func _capture_mouse() -> void:
	if not touch_ui and not args.has("screenshot") and not menu.is_open():   # (online the match goes on behind the menu)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ---- practice -------------------------------------------------------------------
func _leave_practice() -> void:
	practice.stop()
	editor.visible = false
	watching = false
	_fit_cue()


func pick_drill() -> void:
	go_home()
	menu.practice()


func can_undo() -> bool:
	return marks.allowed() and not _past.is_empty() and not _stroking and not ui.dialog_open() \
		and state in [State.AIM, State.PLACE, State.PLAYBACK, State.WAIT]


## Practice: the table, the aim, the tip and the score as they were before the last shot.
func undo() -> void:
	if not can_undo():
		return
	if state == State.PLAYBACK:   # no need to wait for the balls
		sound.stop()
		follow_t = -1.0
		sim.commit_shot()
	if not sim.undo_shot():
		return
	var was: Dictionary = _past.pop_back()
	ball_base.assign(was["base"])
	_apply_samples(sim.rest_samples())
	phi = was["phi"]
	_racked = was["racked"]
	film.visible = _racked
	_new_shot = false
	_take_cue(was["cue"])
	spin_widget.set_spin(was["a"], was["b"])
	elev_slider.value = was["elev"]
	hand = was["hand"]
	if flow:
		flow.put_back(was["score"])
		ui.board.queue_redraw()
	else:
		practice.put_back(was["score"])
	helped = true
	ui.hush()
	_begin_aim()
	_flash(Lang.t("Đánh lại cú vừa rồi"))


func _toggle_edit() -> void:
	if state == State.EDIT:
		editor.visible = false
		_capture_mouse()
		_racked = false
		film.visible = false
		_new_shot = true
		_begin_aim()
	elif flow == null and practice.drill.is_empty() and (state == State.AIM or state == State.PLACE) and not _stroking:
		state = State.EDIT
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		editor.open()


# ---- ball in hand -------------------------------------------------------------
func _begin_place() -> void:
	state = State.PLACE
	place_pitch = maxf(view_pitch, PLACE_PITCH)
	_look_ahead()
	_pick_up_cue()
	_place_want = _cue_pos()


func _toggle_place() -> void:
	if state == State.PLACE:
		UiSound.play("set")
		if flow:
			_aim_at_ball(flow.aim_ball())
		_begin_aim()
	elif state == State.AIM and hand != Hand.NONE and not _stroking:
		_begin_place()


## Ball in hand: look down on it (+) or along the cloth.
func _tilt_place(by: float) -> void:
	place_pitch = clampf(place_pitch + by, 0.1, 1.45)


## Input while placing; true when it was used.
func _place_input(ev: InputEvent) -> bool:
	if ev is InputEventMouseMotion:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return false
		if Input.is_key_pressed(KEY_V) or ev.button_mask & MOUSE_BUTTON_MASK_RIGHT:   # walk round the ball
			if aim_view:
				phi -= hand_of(ev).x * 0.004
				_tilt_place(hand_of(ev).y * 0.003)
			else:
				cam_yaw -= hand_of(ev).x * 0.004
			return true
		_push_ball(hand_of(ev))
		return true
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_toggle_place()
			return true
	return false


## Moves the ball as the screen shows it: right is right, up is away.
func _push_ball(by: Vector2) -> void:
	var right := Vector2.from_angle(phi - PI * 0.5 if aim_view else cam_yaw)
	_place_at(_place_want + (right * by.x + right.orthogonal() * by.y) * (0.0012 if aim_view else 0.0016))


## The ball follows the hand and stops at rails, other balls and the head string.
func _place_at(p: Vector2) -> void:
	if p == Vector2.INF:
		return
	var lim := Vector2(table_len * 0.25, table_len * 0.5) - Vector2.ONE * (ball_r + 0.0005)
	p = p.clamp(-lim, lim)
	if hand == Hand.KITCHEN:
		p.y = minf(p.y, -table_len * 0.25)
	_place_want = p
	if sim.spot_free(0, p.x, p.y) and sim.place_ball(0, p.x, p.y):
		_apply_samples(sim.rest_samples())


# ---- self-test: drive the PC stroke with synthetic input ----------------------
func _selftest() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	shoot_style = "drag" if args.has("drag") else "stroke"
	await get_tree().process_frame
	var phi0 := phi
	_inject_motion(Vector2(40, 0))          # aim moves with mouse X
	await get_tree().process_frame
	var aimed := phi != phi0
	var btn := InputEventMouseButton.new()   # hold the LEFT button
	btn.button_index = MOUSE_BUTTON_LEFT
	btn.pressed = true
	Input.parse_input_event(btn)
	await get_tree().process_frame
	var phi_aim := phi
	for i in 15:                            # draw back 300 px over 0.3 s
		_inject_motion(Vector2(3.0, 20))       # (sideways jitter must not turn the aim)
		await get_tree().create_timer(0.02).timeout
	var pulled := pull
	if shoot_style == "drag":                # drag-and-release: let go of the button
		var up := InputEventMouseButton.new()
		up.button_index = MOUSE_BUTTON_LEFT
		up.pressed = false
		Input.parse_input_event(up)
	else:
		for i in 4:                         # push through: 340 px in ~40 ms
			await get_tree().create_timer(0.01).timeout
			_inject_motion(Vector2(0, -85))
	await get_tree().process_frame
	var fired := state == State.PLAYBACK
	var dev := rad_to_deg(_shot_phi - phi_aim)
	var aim_ok: bool = abs(dev) < 1e-6
	print("SELFTEST %s aim=%s pull=%.3fm fired=%s aim change during stroke=%.3f deg" % [shoot_style, aimed, pulled, fired, dev])
	get_tree().quit(0 if (aimed and fired and pulled > 0.15 and aim_ok) else 1)


func _inject_motion(rel: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.relative = rel
	Input.parse_input_event(m)
