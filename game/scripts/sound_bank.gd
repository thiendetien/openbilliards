# Copyright (c) 2026 Bida Sim fork authors.
#
# sound_bank.gd — plays a shot's sounds. PoolSim.sound_cues() says what is heard,
# when and how strongly; this picks a clip (dull → bright as the hit gets harder),
# sets its level and position, and keeps a cloth-rolling rumble going under it.
class_name SoundBank
extends Node3D

const POCKET := 3
const CLICK := 1
# what ball on ball sounds like, the player's choice: folder in assets/sfx, name shown
const BALLS := [["clack", "Bi thật"], ["real", "Thu ở bàn"], ["dry", "Khô"], ["clear", "Trong"], ["full", "Dày"]]
# prefix, clip count, tier starts (clip indices), tier limits (strength), level, exponent
const KINDS := [
	["cue", 8, [0, 4], [0.55], 1.08, 1.25],
	# eight speeds, four takes each (tools/condition_sfx.py CLICK_SPEEDS / 7 m/s, limits between them)
	["click", 32, [0, 4, 8, 12, 16, 20, 24, 28], [0.027, 0.061, 0.116, 0.206, 0.341, 0.531, 0.81], 6.0, 1.1],
	["cushion", 12, [0, 4, 8], [0.35, 0.7], 2.05, 1.3],
	["pocket", 4, [0], [], 1.08, 1.2],
	["thud", 1, [0], [], 1.4, 1.2],
	["break", 4, [0], [], 6.5, 1.1],
]
const ROLL_LEVEL := 0.033      # the cloth stays well under the hits
const VOICES := 20
const BUS := "Table"

var _clips := []
var _gully: Array[AudioStream] = []
var _voices: Array[AudioStreamPlayer3D] = []
var _next := 0
var _roll: AudioStreamPlayer
var _balls := ""                # the set in use
var _demo := 0
var _cues := PackedFloat64Array()
var _at := 0
var played := 0


func _ready() -> void:
	_room()
	for k in KINDS:
		var list: Array[AudioStream] = []
		if not k[0] in ["click", "break"]:   # those come with use()
			for i in k[1]:
				list.append(load("res://assets/sfx/%s.wav" % ("thud" if k[0] == "thud" else "%s-%02d" % [k[0], i])))
		_clips.append(list)
	use(GameSettings.read("sound/balls"))
	for i in range(4, 7):
		_gully.append(load("res://assets/sfx/pocket-%02d.wav" % i))
	for i in VOICES:
		var p := AudioStreamPlayer3D.new()
		# a table is small: the direction is what matters, not the distance
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		p.attenuation_filter_cutoff_hz = 20500
		p.panning_strength = 0.6
		p.max_db = 24.0   # clips peak at 0.5 and panning halves that again: room to be loud
		p.bus = BUS
		add_child(p)
		_voices.append(p)
	_roll = AudioStreamPlayer.new()
	var loop: AudioStreamWAV = load("res://assets/sfx/roll.wav").duplicate()
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = int(loop.get_length() * loop.mix_rate)
	_roll.stream = loop
	_roll.volume_db = -80
	add_child(_roll)


## Which of BALLS is heard.
func use(id: String) -> void:
	if id == _balls:
		return
	if not BALLS.any(func(b): return b[0] == id):
		id = GameSettings.DEFAULTS["sound/balls"]
	_balls = id
	for n in KINDS.size():
		var k: Array = KINDS[n]
		if k[0] in ["click", "break"]:
			var list: Array[AudioStream] = []
			for i in k[1]:
				list.append(load("res://assets/sfx/%s/%s-%02d.wav" % [id, k[0], i]))
			_clips[n] = list


## A soft, a medium and a hard hit, to choose by ear.
func demo() -> void:
	_demo += 1
	var mine := _demo
	for s in [0.2, 0.45, 0.9]:
		_play(CLICK, s, Vector3.ZERO)
		await get_tree().create_timer(0.45).timeout
		if mine != _demo:   # another one was picked meanwhile
			return


## The hall answers softly, and a break's many clicks at once must not crackle.
func _room() -> void:
	if AudioServer.get_bus_index(BUS) >= 0:
		return
	var at := AudioServer.bus_count
	AudioServer.add_bus(at)
	AudioServer.set_bus_name(at, BUS)
	var hall := AudioEffectReverb.new()
	hall.room_size = 0.55
	hall.damping = 0.55
	hall.hipass = 0.25
	hall.predelay_msec = 18.0
	hall.predelay_feedback = 0.1
	hall.wet = 0.12
	hall.dry = 1.0
	AudioServer.add_bus_effect(at, hall)
	var limit := AudioEffectHardLimiter.new()
	limit.ceiling_db = -0.5
	AudioServer.add_bus_effect(at, limit)


func begin(cues: PackedFloat64Array) -> void:
	_cues = cues
	_at = 0
	_roll.play()


func stop() -> void:
	_cues = PackedFloat64Array()
	_at = 0
	_roll.stop()


## Playback jumps to `t`: what lies before it is not heard.
func seek(t: float) -> void:
	_at = 0
	while _at < _cues.size() and _cues[_at] < t:
		_at += 5


## Plays every event up to playback time `t`; `rolling` is the summed ball speed [m/s].
func advance(t: float, rolling: float) -> void:
	while _at < _cues.size() and _cues[_at] <= t:
		_play(int(_cues[_at + 1]), _cues[_at + 2], Vector3(_cues[_at + 3], _cues[_at + 4], 0.03))
		_at += 5
	var want: float = ROLL_LEVEL * clampf(rolling / 6.0, 0.0, 1.0)
	_roll.volume_db = linear_to_db(maxf(lerpf(db_to_linear(_roll.volume_db), want, 0.25), 0.0001))


func _play(kind: int, s: float, at: Vector3) -> void:
	var k: Array = KINDS[kind]
	var tier := 0
	while tier < k[3].size() and s >= k[3][tier]:
		tier += 1
	var end: int = k[2][tier + 1] if tier + 1 < k[2].size() else k[1]
	var clip: AudioStream = _clips[kind][randi_range(k[2][tier], end - 1)]
	var gain: float = k[4] * pow(maxf(s, 0.05), k[5])
	_voice(clip, gain, at, 0.0)
	if kind == POCKET:   # the ball then runs down the return
		_voice(_gully.pick_random(), gain * 0.5, at, 0.22)
	played += 1


func _voice(clip: AudioStream, gain: float, at: Vector3, delay: float) -> void:
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	var p := _voices[_next]
	_next = (_next + 1) % VOICES
	p.stream = clip
	p.position = at
	p.volume_db = linear_to_db(gain) + randf_range(-0.8, 0.8)
	p.pitch_scale = randf_range(0.97, 1.03)
	p.play()
