# Copyright (c) 2026 Bida Sim fork authors.
#
# lang.gd — the language of the game. Everything is written in Vietnamese in the scripts, and
# that is the default; English comes out of LangEn.WORDS, with the Vietnamese as the key.
# Labels and buttons translate their text by themselves (TranslationServer). What is drawn by
# hand, measured, or put together with % goes through Lang.t() first.
class_name Lang
extends RefCounted

const CHOICES := [["vi", "Tiếng Việt"], ["en", "English"]]

static var english := false
static var _words: Translation


static func t(text: String) -> String:
	return LangEn.WORDS.get(text, text) if english else text


## Puts the chosen language in force; `id` only for this run (--lang=en).
static func apply(id := "") -> void:
	english = (id if id != "" else str(GameSettings.read("game/lang"))) == "en"
	if english and _words == null:
		_words = Translation.new()
		_words.locale = "en"
		for k: String in LangEn.WORDS:
			_words.add_message(k, LangEn.WORDS[k])
		TranslationServer.add_translation(_words)
	elif not english and _words:           # (Vietnamese has no list: with one for English still there Godot would fall back on it)
		TranslationServer.remove_translation(_words)
		_words = null
	TranslationServer.set_locale("en" if english else "vi")
