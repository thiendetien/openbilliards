# Copyright (c) 2027 Bida Sim fork authors.
#
# nick.gd — the name others see: small letters a to z and digits, nothing else, so that nobody
# writes nonsense with it. Chosen once (GameMenu.naming) and then it stays. Signed in, it belongs
# to the account and to nobody else (relay/account.mjs); a guest's is shown to others with four
# digits behind it, "teo99#4821", which the relay puts there.
class_name Nick
extends RefCounted

const LEAST := 3
const MOST := 16
const KEY := "match/name1"


## What is left of `text`: "Tí 99!" is "ti99".
static func clean(text: String) -> String:
	var out := ""
	if text == "":
		return out
	for c in TextServerManager.get_primary_interface().strip_diacritics(text.left(64)).to_lower().replace("đ", "d"):
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			out += c
	return out.left(MOST)


static func ok(who: Variant) -> bool:
	return who is String and who.length() >= LEAST and clean(who) == who


## As the relay tells it: the digits of a guest stay.
static func told(text: String) -> String:
	var who := clean(text.get_slice("#", 0))
	var tail := text.get_slice("#", 1) if text.contains("#") else ""
	return who + "#" + tail if who != "" and tail.length() == 4 and clean(tail).is_valid_int() else who


## Nothing one would not want to read at a table.
static func decent(who: String) -> bool:
	return Lobby.shown(who) == who


## The player's own, "" while they have not chosen one.
static func mine() -> String:
	var who: String = GameSettings.read(KEY)
	return who if ok(who) else ""


## A field that takes nothing else.
static func field(text := "") -> LineEdit:
	var e := LineEdit.new()
	e.text = clean(text)
	e.max_length = 32                  # (letters with marks may come as two; `clean` cuts it)
	e.context_menu_enabled = false
	e.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
	e.custom_minimum_size = Vector2(0, 50 if UiKit.touch else 44)
	e.add_theme_font_override("font", UiKit.HEAD)
	e.add_theme_font_size_override("font_size", 24)
	e.text_changed.connect(func(t: String):
		var good := clean(t)
		if good != t:
			var at := clean(t.left(e.caret_column)).length()
			e.text = good
			e.caret_column = at)
	return e
