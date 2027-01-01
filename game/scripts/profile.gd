# Copyright (c) 2026 Bida Sim fork authors.
#
# profile.gd — who is playing, in the corner of the menu: their picture and name from Google
# with their coins under it, or an empty face and "Đăng nhập". Pressing it opens the account.
class_name Profile
extends Button

const FACE := 28.0                 # radius
const MOST := 220.0                # how wide a name may be

var _of: Account
var _text := ""


func _init(of: Account, act: Callable) -> void:
	_of = of
	focus_mode = Control.FOCUS_NONE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(st, StyleBoxEmpty.new())
	add_to_group("coins")
	pressed.connect(act)
	of.changed.connect(_fit)
	_fit()


func _fit() -> void:
	var long := func(t: String) -> float: return UiKit.SAY.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x
	var words := _words()
	_text = words
	while long.call(_text) > MOST - 2.0:
		words = words.left(-1)
		_text = words.strip_edges() + "…"
	var wide: float = long.call(_text)
	custom_minimum_size = Vector2(FACE * 2.0 + 14.0 + clampf(wide + 2.0, 90.0, MOST), 60)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _of:
		_fit()


func _words() -> String:
	match _of.state:
		Account.IN: return _of.called() if _of.called() != "" else Lang.t("Tài khoản")
		Account.WAITING: return Lang.t("Đang chờ…")
	return Lang.t("Đăng nhập")


func _draw() -> void:
	var on := is_hovered() or button_pressed
	face(self, Vector2(FACE + 1.0, size.y * 0.5), FACE, _of, on)
	var x := FACE * 2.0 + 14.0
	draw_string(UiKit.SAY, Vector2(x, size.y * 0.5 - 4.0), _text, HORIZONTAL_ALIGNMENT_LEFT, -1, 25, UiKit.GOLD if on else UiKit.IVORY)
	PurseView.coin(self, Vector2(x + 9.0, size.y * 0.5 + 15.0), 9.0)
	draw_string(UiKit.HEAD, Vector2(x + 24.0, size.y * 0.5 + 22.0), Wallet.number(Wallet.coins()), HORIZONTAL_ALIGNMENT_LEFT, -1, 21, UiKit.GOLD)


## The round picture: theirs, the first letter of their name, or nobody's.
static func face(on: CanvasItem, at: Vector2, r: float, of: Account, bright := false) -> void:
	var known := of.state == Account.IN
	var round_it := PackedVector2Array()
	for i in 48:
		round_it.append(Vector2.from_angle(TAU * i / 48.0))
	if known and of.photo:
		var uv := PackedVector2Array()
		var out := PackedVector2Array()
		for p in round_it:
			out.append(at + p * (r - 1.0))
			uv.append(p * 0.5 + Vector2(0.5, 0.5))
		on.draw_colored_polygon(out, Color.WHITE, uv, of.photo)
	else:
		on.draw_circle(at, r - 1.0, UiKit.RAISED, true, -1.0, true)
		if known and of.called() != "":
			var px := int(r * 1.15)
			on.draw_string(UiKit.HEAD, at + Vector2(-r, px * 0.36), of.called().left(1).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, px, UiKit.IVORY)
		else:
			on.draw_circle(at + Vector2(0, -r * 0.24), r * 0.31, UiKit.DIM, true, -1.0, true)
			var body := PackedVector2Array()
			var inside := PackedVector2Array()
			for p in round_it:
				body.append(at + Vector2(0, r * 0.78) + p * Vector2(0.62, 0.62) * r)
				inside.append(at + p * (r - 1.0))
			for piece in Geometry2D.intersect_polygons(body, inside):
				on.draw_colored_polygon(piece, UiKit.DIM)
	on.draw_arc(at, r - 1.0, 0.0, TAU, 64, UiKit.GOLD if bright else Color(UiKit.IVORY, 0.75), 2.0, true)
