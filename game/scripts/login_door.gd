# Copyright (c) 2026 Bida Sim fork authors.
#
# login_door.gd — how the browser finds its way back to the game after signing in: on a PC to a
# port that only this computer can reach, on an iPhone or iPad out of the sheet iOS shows over
# the game (crates/pool-godot/src/web_sign_in.rs). What comes back is a proof for the server
# that both are the same device. Where there is neither, the page shows a code (account.gd).
class_name LoginDoor
extends Node

signal came(proof: String)
signal closed(why: String)         # the sheet is gone and nobody has signed in; "": the player has put it away

const SCHEME := "bidasim"

var _port := TCPServer.new()
var _callers := []                 # [connection, what it has said, since when]
var _sheet: RefCounted
var _proof := RegEx.create_from_string("[?&]k=([0-9a-f]{64})(?:[ &#]|$)")


func _init() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	if ClassDB.class_exists("WebSignIn"):      # (only in the library for iOS)
		_sheet = ClassDB.instantiate("WebSignIn")
	elif OS.has_feature("pc"):
		_port.listen(0, "127.0.0.1")


## For the server: where to send the browser.
func address() -> Dictionary:
	if _sheet:
		return {"app": true}
	return {"port": _port.get_local_port()} if _port.is_listening() else {}


func open(url: String) -> void:
	if _sheet == null:
		OS.shell_open(url)
	elif not _sheet.call("start", url, SCHEME, DisplayServer.window_get_native_handle(DisplayServer.WINDOW_VIEW)):
		closed.emit.call_deferred(Lang.t("Máy không mở được trang đăng nhập, thử lại nhé."))


func _exit_tree() -> void:
	_port.stop()
	if _sheet:
		_sheet.call("close")


func _process(_delta: float) -> void:
	if _sheet:
		var to: String = _sheet.call("ended")
		if to != "":
			_read(to)
		return
	if _port.is_connection_available():
		_callers.append([_port.take_connection(), "", Time.get_ticks_msec()])
	for c: Array in _callers.duplicate():
		var link: StreamPeerTCP = c[0]
		link.poll()
		var n := mini(link.get_available_bytes(), 4096)
		if n > 0:
			c[1] += link.get_data(n)[1].get_string_from_ascii()
		var whole: bool = c[1].contains("\r\n\r\n")
		if whole:
			_answer(link, c[1].get_slice("\r\n", 0))
		if whole or c[1].length() > 8192 or link.get_status() != StreamPeerTCP.STATUS_CONNECTED or Time.get_ticks_msec() - c[2] > 5000:
			_callers.erase(c)
			if not whole:
				link.disconnect_from_host()


func _read(to: String) -> void:
	var m := _proof.search(to)
	if m:
		came.emit(m.get_string(1))
	elif _sheet:
		closed.emit("" if to == "closed" else Lang.t("Google chưa cho đăng nhập, thử lại nhé.") + (" (%s)" % to.get_slice(":", 1) if to.begins_with("error:") else ""))


## `line`: "GET /?k=… HTTP/1.1". Browsers also ask for an icon.
func _answer(link: StreamPeerTCP, line: String) -> void:
	var good := line.begins_with("GET /?") and _proof.search(line) != null
	var page := ("<!doctype html><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width\"><title>Bida Sim</title>"
		+ "<body style=\"margin:0;min-height:100vh;display:grid;place-items:center;background:#0d1b24;color:#efe9dc;font:22px system-ui,sans-serif\"><p>%s</p>"
		% Lang.t("Xong rồi. Đóng trang này và quay lại game.")) if good else ""
	var body := page.to_utf8_buffer()
	link.put_data(("HTTP/1.1 %s\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: %d\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nX-Content-Type-Options: nosniff\r\nConnection: close\r\n\r\n"
		% ["200 OK" if good else "404 Not Found", body.size()]).to_ascii_buffer() + body)
	if good:
		_read(line)
