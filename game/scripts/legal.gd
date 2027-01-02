# Copyright (c) 2026 Bida Sim fork authors.
#
# legal.gd — the privacy policy, the terms and the notices of everything in the game that
# others made. The texts are in assets/legal (export_presets.cfg takes them along); the
# engine brings its own.
class_name Legal
extends RefCounted

## Raise it when the policy or the terms change in substance: a phone asks again.
const VERSION := 10
const DIR := "res://assets/legal/"


## On a phone or tablet nobody plays before agreeing.
static func must_ask() -> bool:
	return GameSettings.mobile() and int(GameSettings.read("game/legal")) < VERSION


static func agree() -> void:
	GameSettings.write("game/legal", VERSION)


## "privacy" or "terms", in the language of the game: without its first line, the title.
static func page(id: String) -> String:
	var text := FileAccess.get_file_as_string(DIR + id + ("_en" if Lang.english else "") + ".txt")
	return text.substr(text.find("\n") + 1).strip_edges()


## [title, what it is, its text]: the text is a Callable, the engine's is long.
static func notices() -> Array:
	var out := [["Godot Engine", Lang.t("Bộ máy chạy game và các thư viện của nó, giấy phép MIT"), _engine]]
	for part in FileAccess.get_file_as_string(DIR + "licenses.txt").split("@@@ ", false):
		var cut := part.find("\n")
		var head := part.left(cut).split(" | ")
		var text := part.substr(cut + 1).strip_edges()
		out.append([head[0], head[1], func(): return text])
	return out


static func _engine() -> String:
	var out := PackedStringArray([Engine.get_license_text().strip_edges()])
	for c: Dictionary in Engine.get_copyright_info():
		var lines := PackedStringArray([c["name"]])
		for p: Dictionary in c["parts"]:
			for who in p["copyright"]:
				lines.append("Copyright (c) " + who)
			lines.append("License: " + p["license"])
		out.append("\n".join(lines))
	var texts := Engine.get_license_info()
	for id in texts:
		out.append("%s\n\n%s" % [id, String(texts[id]).strip_edges()])
	return "\n\n----------\n\n".join(out)
