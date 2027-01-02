# Copyright (c) 2026 Bida Sim fork authors.
#
# game_settings.gd — what the player chose, kept in user://settings.cfg, and the
# graphics levels. Keys are "section/name".
class_name GameSettings
extends RefCounted

const PATH := "user://settings.cfg"
const DEFAULTS := {
	"sound/volume": 0.8,
	"sound/sfx": 0.5,              # balls, cue and buttons, not the music; 1: as mixed
	"sound/ui": true,              # buttons (ui_sound.gd)
	"control/aim": 1.0,            # × mouse / finger aiming speed
	"control/stroke": 1.0,         # × hand speed → cue speed
	"control/style": "stroke",     # stroke | drag | slider (drag on phones/tablets, see read)
	"video/screen": "window",      # window | full (PC only)
	"video/graphics": "auto",      # auto | low | medium | high | ultra
	"video/auto_level": "",        # what "auto" settled on for this device
	"video/soft_hall": true,       # the hall behind the table out of focus (backdrop.gd): as quick as a sharp one
	"video/aim_zoom": 1.4,         # × the size of the balls behind the cue (more on phones/tablets, see read)
	"video/intro": true,           # the camera comes in from the stands before a match
	"video/fps": false,
	"video/max_fps": 0,            # 0 = the screen's own rate
	"table/cloth": "light_grey",
	"table/cue": "ebony",          # the playing cue (cue_parts.gd)
	"table/hall": "studio",        # studio: studio.gd | street: street.gd | hanoi: hanoi.gd | emerald: emerald.gd | red: theatre.gd | club: club.gd
	"game/lang": "vi",             # vi | en (lang.gd)
	"game/legal": 0,               # which version of the terms was agreed to (legal.gd)
	"game/film_seen": false,       # the opening film has run to its end once: from then on it can be skipped
	"game/prepared": false,        # has been started once: the shaders are compiled (curtain.gd)
	"practice/spot": false,        # practice only (aim_marks.gd): the dead spot on the ball
	"practice/laser": false,       # and the line that cuts it towards the pocket
	"solo/best": 0,                # fewest visits to clear a rack alone; 0: none cleared yet
	"solo/best_ten": 0,            # the same at 10-ball
	"match/race": 5,
	"match/game": "nine",          # MatchFlow.game
	"match/points": 20,            # den_369.gd: how far a match goes, what the 9 is worth, the 9 on a foul
	"match/nine": 3,
	"match/strict": false,
	"match/lift": true,            # a 3, 6 or 9 potted by luck comes back up
	"match/ai_level": 2,
	"match/name1": "Người chơi 1",
	"match/name2": "Người chơi 2",
	"online/secs": 30,             # for each shot online (online.gd CLOCKS)
	"online/place": "club",        # where I play at a table of my own in the plain hall (online.gd PLAIN_PLACES)
	"online/switches": "{}",       # what is open at the moment, as last heard (switches.gd)
	"online/exts": 1,              # how often each may have more time in a rack (online.gd)
	"online/id": "",               # what I am to players who do not know me: a random number
	"online/blocked": [],          # theirs, if I do not want to meet them again
}
const LEVELS := ["low", "medium", "high", "ultra"]      # ultra: made for graphics cards; on phones and tablets a trial, never picked by itself

const ULTRA_LINES := 1800.0        # drawn, then shrunk to the screen: 2160 looked no better on one of 1440 and cost a third more

# What 1.0 on the two sliders comes to. (Until 2027-01-01 they showed the bare factors: _rescale.)
const AIM_UNIT := 0.6              # with a mouse; a finger: 1
const STROKE_UNIT := 1.0 / 0.7

static var _cfg: ConfigFile
static var _was := []             # the window before it filled the screen: size, place, mode
static var pretend := ""          # a PC playing the part of this device (main.gd, --device)


static func _file() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(_path())   # a missing file just leaves the defaults
		_rescale()
	return _cfg


## A file from before the sliders were renumbered: the hand must not notice.
static func _rescale() -> void:
	if _cfg.get_value("control", "scale", 0) == 1:
		return
	for k: Array in [["aim", aim_unit()], ["stroke", STROKE_UNIT]]:
		if _cfg.has_section_key("control", k[0]):
			_cfg.set_value("control", k[0], clampf(snappedf(_cfg.get_value("control", k[0]) / k[1], 0.1), 0.1, 2.0))
	_cfg.set_value("control", "scale", 1)


static func aim_unit() -> float:
	return 1.0 if mobile() else AIM_UNIT


## As far as "video/aim_zoom" goes. At a real table nobody sees the balls larger than that; a small
## screen needs the longer lens only to show them as large as a big one does.
static func aim_zoom_most() -> float:
	return 1.5 if not mobile() else 2.6 if UiKit.phone() else 1.7


static func read(key: String, missing: Variant = null) -> Variant:
	var k := key.split("/")
	var d: Variant = DEFAULTS.get(key, missing)
	if key == "control/style" and mobile():
		d = "drag"   # on a touch screen letting go is the natural strike
	if key == "video/aim_zoom" and mobile():
		# a ball on a tablet then looks as large as on a real table, at 1.0 not two thirds of it. A
		# phone is less than half as high, and so wide that this still shows as much of the table.
		d = 2.4 if UiKit.phone() else 1.6
	var v: Variant = _file().get_value(k[0], k[1], d)
	if key == "table/hall" and v == "blue":      # a hall there was before the club
		v = "club"
	if key == "video/aim_zoom":                  # (it once went farther)
		v = clampf(v, 1.0, aim_zoom_most())
	return Lang.t(v) if key.begins_with("match/name") and v == d else v      # a name nobody has chosen


## A device played on the PC keeps its own choices.
static func _path() -> String:
	return PATH if pretend == "" else "user://settings-%s.cfg" % pretend


static func write(key: String, value: Variant) -> void:
	var k := key.split("/")
	_file().set_value(k[0], k[1], value)
	if key == "video/graphics":   # picking "auto" again measures this device afresh
		_file().set_value("video", "auto_level", "")
	_file().save(_path())


static func full_screen(w: Window) -> bool:
	return w.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]


## The whole screen or a window, as chosen.
static func apply_screen(w: Window) -> void:
	var full: bool = read("video/screen") == "full"
	if mobile() or DisplayServer.get_name() == "headless" or full == full_screen(w):
		return
	if full:
		_was = [w.size, w.position, w.mode]
		w.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		return
	w.mode = Window.MODE_WINDOWED
	if _was.is_empty():                # it has been full from the start: most of the screen, in its middle
		var room := DisplayServer.screen_get_usable_rect(w.current_screen)
		var large := Vector2i(Vector2(16, 9) * minf(room.size.x / 16.0, room.size.y / 9.0) * 0.8)
		_was = [large, room.position + (room.size - large) / 2, Window.MODE_WINDOWED]
	w.size = _was[0]
	w.position = _was[1]
	if _was[2] == Window.MODE_MAXIMIZED:
		w.mode = Window.MODE_MAXIMIZED


static func apply_volume() -> void:
	var v: float = read("sound/volume")
	AudioServer.set_bus_mute(0, v < 0.01)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v * v / 0.64, 0.0001)))   # 0.8 = as mixed
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(sfx()), linear_to_db(maxf(read("sound/sfx") * (2.0 if mobile() else 1.0), 0.0001)))


## The bus of every sound but the music.
static func sfx() -> StringName:
	if AudioServer.get_bus_index(&"SFX") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, &"SFX")
		if mobile():                # half is as mixed there, above it is louder: nothing may crackle
			var limit := AudioEffectHardLimiter.new()
			limit.ceiling_db = -0.5
			AudioServer.add_bus_effect(0, limit)
	return &"SFX"


static func mobile() -> bool:
	return pretend != "" or OS.has_feature("mobile")


## The level in force: the player's choice, or what suits this device.
static func level() -> String:
	var g: String = read("video/graphics")
	if g != "auto":
		return g
	var a: String = read("video/auto_level")
	return a if a in LEVELS else "medium"


static func apply_graphics(view: Viewport, env: Environment, lamp: ArenaLamp) -> void:
	var n := LEVELS.find(level())
	# a phone's pixels are tiny: it can render below native
	view.scaling_3d_scale = ([0.6, 0.8, 1.0] if OS.has_feature("mobile") else [0.75, 1.0, 1.25, 1.0])[mini(n, 2 if OS.has_feature("mobile") else 3)]
	if mobile():
		view.scaling_3d_scale *= Steady.share
	view.msaa_3d = Viewport.MSAA_2X if n == 0 else Viewport.MSAA_4X
	var ultra := level() == "ultra"
	if ultra and not OS.has_feature("mobile"):      # finer than the screen
		view.scaling_3d_scale = clampf(ULTRA_LINES / maxf(view.get_visible_rect().size.y if view is SubViewport else float(view.size.y), 1.0), 1.0, 2.0)
	# (16 cost a tablet a tenth of the picture, and nobody could tell)
	view.anisotropic_filtering_level = Viewport.ANISOTROPY_16X if ultra and not mobile() else Viewport.ANISOTROPY_4X
	# The blur behind the table was more than half the work of a picture. A circle of few samples, shaken,
	# cannot be told from one of many here, and costs half of it; the hexagon costs the most.
	RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_LOW, true)
	RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(RenderingServer.DOF_BOKEH_CIRCLE)
	env.glow_enabled = n > 0
	BallTextures.shadow().set_shader_parameter("cast", 0.80 if n > 0 else 0.0)


## "auto" is too heavy here: one level down, remembered. False at the bottom.
static func step_down() -> bool:
	var n := LEVELS.find(level())
	if read("video/graphics") != "auto" or n == 0:
		return false
	write("video/auto_level", LEVELS[n - 1])
	return true
