# Copyright (c) 2026 Bida Sim fork authors.
#
# net_link.gd — the line to the relay (relay/worker.mjs): a WebSocket that carries one
# JSON object per message. Call poll() every frame. It never reconnects by itself.
class_name NetLink
extends RefCounted

const DIAL_S := 12.0           # no answer for this long: nobody there
const PING_S := 4.0
const SILENT_S := 10.0         # not even a pong: the line is dead, whatever the system says
const FULL := 1500             # bytes still waiting to leave: nothing more that can be left out
const LONGEST := 16384         # as the relay's

enum { DOWN, DIALLING, UP }

var state := DOWN
var _ws: WebSocketPeer
var _old: WebSocketPeer        # hung up, still saying goodbye
var _quiet := 0.0
var _next_ping := 0.0
var _asked := -1               # when the ping still unanswered went out [ms]
var _trip := 0                 # the last one took this long, there and back [ms]


## `key`: to come back to a seat already taken. `badge`: who I am, if I am signed in.
func dial(url: String, key := "", badge := "") -> void:
	hang_up()
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 17
	var heads := PackedStringArray()
	if key != "":
		heads.append("X-Bida-Key: " + key)
	if badge != "":
		heads.append("Authorization: Bearer " + badge)
	_ws.handshake_headers = heads
	_quiet = 0.0
	_next_ping = 0.0
	_asked = -1
	_trip = 0
	state = DIALLING
	if _ws.connect_to_url(url) != OK:
		_drop()


func send(what: Dictionary) -> void:
	if state == UP:
		_ws.send_text(JSON.stringify(what))


## How far away the relay is now, there and back [ms].
func lag() -> int:
	return _trip if _asked < 0 else maxi(_trip, Time.get_ticks_msec() - _asked)


## What has been said has not left yet.
func full() -> bool:
	return state == UP and _ws.get_current_outbound_buffered_amount() > FULL


func hang_up() -> void:
	if _ws:
		_ws.close()
		_ws.poll()
		_old = _ws
	_ws = null
	state = DOWN


## What has come in since the last call.
func poll(delta: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _old:
		_old.poll()
		if _old.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			_old = null
	if _ws == null:
		return out
	_ws.poll()
	_quiet += minf(delta, 1.0)     # (an app that was away has not been listening)
	var now := _ws.get_ready_state()
	if now == WebSocketPeer.STATE_OPEN and state == DIALLING:
		state = UP
		_ws.set_no_delay(true)
		_quiet = 0.0
	while _ws.get_available_packet_count() > 0:
		var text := _ws.get_packet().get_string_from_utf8()
		_quiet = 0.0
		if text == "pong":
			_trip = Time.get_ticks_msec() - _asked if _asked >= 0 else _trip
			_asked = -1
			continue
		if text.length() > LONGEST:
			continue
		var m: Variant = JSON.parse_string(text)
		if m is Dictionary:
			out.append(m)
	if state == UP:
		_next_ping -= delta
		if _next_ping <= 0.0:
			_next_ping = PING_S
			_ws.send_text("ping")
			if _asked < 0:
				_asked = Time.get_ticks_msec()
	if now == WebSocketPeer.STATE_CLOSED or _quiet > (DIAL_S if state == DIALLING else SILENT_S):
		_drop()
	return out


func _drop() -> void:
	_ws = null
	state = DOWN
