# Copyright (c) 2026 Bida Sim fork authors.
#
# net_link.gd — the line to the relay (relay/worker.mjs): a WebSocket that carries one
# JSON object per message. Call poll() every frame. It never reconnects by itself.
class_name NetLink
extends RefCounted

const DIAL_S := 10.0           # no answer for this long: nobody there
const PING_S := 8.0
const SILENT_S := 20.0         # not even a pong: the line is dead, whatever the system says
const LONGEST := 16384         # as the relay's

enum { DOWN, DIALLING, UP }

var state := DOWN
var _ws: WebSocketPeer
var _old: WebSocketPeer        # hung up, still saying goodbye
var _quiet := 0.0
var _next_ping := 0.0


## `key`: to come back to a seat already taken.
func dial(url: String, key := "") -> void:
	hang_up()
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 17
	if key != "":
		_ws.handshake_headers = PackedStringArray(["X-Bida-Key: " + key])
	_quiet = 0.0
	_next_ping = PING_S
	state = DIALLING
	if _ws.connect_to_url(url) != OK:
		_drop()


func send(what: Dictionary) -> void:
	if state == UP:
		_ws.send_text(JSON.stringify(what))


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
		_quiet = 0.0
	while _ws.get_available_packet_count() > 0:
		var text := _ws.get_packet().get_string_from_utf8()
		_quiet = 0.0
		if text == "pong" or text.length() > LONGEST:
			continue
		var m: Variant = JSON.parse_string(text)
		if m is Dictionary:
			out.append(m)
	if state == UP:
		_next_ping -= delta
		if _next_ping <= 0.0:
			_next_ping = PING_S
			_ws.send_text("ping")
	if now == WebSocketPeer.STATE_CLOSED or _quiet > (DIAL_S if state == DIALLING else SILENT_S):
		_drop()
	return out


func _drop() -> void:
	_ws = null
	state = DOWN
