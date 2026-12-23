# Copyright (c) 2026 Bida Sim fork authors.
#
# tutorial.gd — "Hướng dẫn": four short lessons at the table (aim, stroke, tip
# offset, ball in hand), then the rules in a few lines. It takes the place of the
# drills in main.practice while it runs. The words follow the way the player strokes.
class_name Tutorial
extends Practice

const LESSON := {"id": "lesson", "name": "Hướng dẫn", "tries": 4, "run": ""}
const TITLES := ["Ngắm", "Đánh", "Kéo bi cái lùi lại", "Đặt bi cái"]
const LOW_TIP := -0.2           # a tip lower than this counts as a draw shot [R]
const RULES := "Luôn phải chạm bi số nhỏ nhất trên bàn trước. Bi nào vào lỗ cũng được đánh tiếp.\nAi đưa bi 9 vào lỗ hợp lệ là thắng ván.\nĐánh lỗi thì đối thủ được đặt bi cái chỗ nào tùy thích. Ba lỗi liên tiếp là thua ván."

var _card: PanelContainer
var _title: Label
var _body: Label
var _on_line := 0.0             # how long the aim has been right [s]


func _ready() -> void:
	super()
	_card = PanelContainer.new()
	_card.theme = UiKit.theme()
	_card.add_theme_stylebox_override("panel", UiKit.plate(24))
	_card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.offset_top = 12
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	var v := UiKit.vbox(2)
	_card.add_child(v)
	_title = UiKit.label("", 30, UiKit.GOLD, UiKit.TITLE)
	_body = UiKit.label("", 21)
	_body.custom_minimum_size.x = 540
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for l: Label in [_title, _body]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	main.hud_layer.add_child(_card)


func speaking() -> bool:
	return _card != null and _card.visible


func start(_id: String) -> void:
	drill = LESSON
	attempt = 0
	_next_try()


func stop() -> void:
	super()
	if _card:
		_card.visible = false


func _show_score() -> void:
	pass


func _next_try() -> void:
	_turn += 1
	_on_line = 0.0
	var r: float = main.ball_r
	var ball := CORNER - DIAGONAL * (0.35 if attempt == 3 else 0.5)
	var cue := ball - DIAGONAL * (r * 2.0 + (0.4 if attempt == 2 else 0.6))
	if attempt == 3:
		cue = Vector2(0.0, -main.table_len * 0.25)
	_lay({SPOT_BALL: ball}, cue)
	_go(main.Hand.ANYWHERE if attempt == 3 else main.Hand.NONE)
	if attempt == 0:
		main.phi += 0.13
		main._aim_changed()
	_show(_words())


func _process(delta: float) -> void:
	if drill.is_empty() or not main.state in [main.State.AIM, main.State.PLACE]:
		return
	if attempt == 0 and main.state == main.State.AIM:
		var to: Vector3 = main.ball_nodes[main.ball_ids.find(SPOT_BALL)].position - main.ball_nodes[0].position
		var off := absf(angle_difference(main.phi, atan2(to.y, to.x)))
		_on_line = _on_line + delta if off < 0.008 else 0.0
		if _on_line > 0.5:
			attempt = 1
	_show(_words())


func _show(text: String, title := "") -> void:
	if title == "":
		title = "%d/%d  %s" % [attempt + 1, TITLES.size(), TITLES[attempt]]
	_card.visible = true
	if _body.text != text or _title.text != title:
		_title.text = title
		_body.text = text
	_card.reset_size()


## What to do now.
func _words() -> String:
	var touch: bool = main.touch_ui
	match attempt:
		0:
			return "%s cho cây cơ chỉ thẳng vào bi vàng." % ("Kéo ngón tay sang ngang" if touch else "Rê chuột sang ngang") \
				+ (" Kéo thật chậm để ngắm tinh." if touch else " Giữ Shift để ngắm thật tinh.")
		1:
			return "Ngắm chuẩn rồi. " + _stroke_words()
		2:
			if main.spin_b > LOW_TIP:
				return ("Chạm Điểm đánh ở góc phải dưới, kéo chấm xanh" if touch else "Giữ chuột phải và rê chuột") \
					+ " xuống dưới, để đầu cơ chạm phần thấp của bi."
			return "Được rồi, giờ đánh dứt khoát. Chạm bi vàng xong bi cái sẽ lùi về."
		_:
			if main.state == main.State.PLACE:
				return "Đối thủ đánh lỗi thì bạn được đặt bi cái. " + ("Kéo bi tới chỗ dễ đánh, vuốt chỗ khác để xoay nhìn, rồi bấm Đặt xong." if touch
					else "Rê chuột dời bi tới chỗ dễ đánh, bấm chuột trái để đặt.")
			return "Giờ ngắm và đánh bi vàng vào lỗ."


func _stroke_words() -> String:
	var touch: bool = main.touch_ui
	match main.shoot_style:
		"slider":
			return "Chọn lực rồi bấm Đánh." if touch else "Bấm Cách để đánh."
		"drag":
			if touch:
				return "Đặt ngón tay lên cây cơ ở mép phải, kéo xuống rồi thả tay ra là đánh. Kéo càng xa đánh càng mạnh."
			return "Giữ chuột trái, kéo về phía bạn rồi thả ra. Kéo càng xa đánh càng mạnh."
	if touch:
		return "Đặt ngón tay lên cây cơ ở mép phải, kéo xuống để lùi cơ rồi đẩy lên. Đẩy càng nhanh bi đi càng mạnh."
	return "Giữ chuột trái, kéo chuột về phía bạn để lùi cơ rồi đẩy tới. Đẩy càng nhanh bi đi càng mạnh."


func judge(first: int) -> void:
	main.sim.commit_shot()
	var s: PackedFloat64Array = main.sim.rest_samples()
	main._apply_samples(s)
	main.state = main.State.WAIT
	var potted := _up().is_empty()
	var good := first == SPOT_BALL
	var text := "Vào lỗ, đẹp lắm!" if potted else "Trúng bi rồi. Muốn vào lỗ thì cần ngắm kỹ hơn chút nữa."
	if not good:
		text = "Chưa chạm bi vàng. Làm lại nhé."
	elif attempt == 2 and main._shot_b > LOW_TIP:
		good = false
		text = "Cú này đánh vào giữa bi. Hạ điểm đánh xuống rồi thử lại."
	_show(text, "Tốt" if good else "Thử lại")
	if good:
		attempt = maxi(attempt, 1) + 1
	var turn := _turn
	await get_tree().create_timer(2.0).timeout
	if turn != _turn:
		return
	if attempt < TITLES.size():
		_next_try()
		return
	GameSettings.write("game/taught", true)
	_card.visible = false
	main.ui.ask("Luật bi 9", RULES, [
		["Đấu với máy", func():
			main.go_home()
			main.menu.versus()],
		["Luyện tập", main.pick_drill],
		["Về menu", main.go_home],
	])
