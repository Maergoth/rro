extends Control
## The owner or working Chef edits a draft. The server snapshots each new table's order.
const UI = preload("res://scripts/atlas_ui.gd")
const INK := Color("103e5d")
const SEA := Color("007c84")
const MID := Color("45657b")
const PALE := Color("e4f4f7")
const MINT := Color("adf1cc")
const CENTER := HORIZONTAL_ALIGNMENT_CENTER

var game
var restaurant_id: String
var mains: Array = []
var bulk := false
var sending := false
var options: Dictionary = {}
var doubles: Button
var note: Label
var save: Button
var cancel: Button

func setup(host, id: String, menu: Dictionary) -> void:
	game = host
	restaurant_id = id
	mains = menu.mains.duplicate()
	bulk = menu.bulk
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	UI.block(self, Rect2(0, 0, 1600, 900), Color("082a49af"))
	var card := Panel.new()
	card.add_theme_stylebox_override("panel", UI.box(Color("fcfeff"), Color.TRANSPARENT, 42))
	UI.place(self, card, Rect2(304, 109, 992, 682))
	UI.mark(card, "chef", 44, 32, 55, SEA)
	UI.text(card, Rect2(114, 24, 540, 65), "Service menu", 39, INK, 860, HORIZONTAL_ALIGNMENT_LEFT, true)
	cancel = UI.button(card, Rect2(796, 36, 148, 50), "Cancel", close, 18)
	UI.skin(cancel, INK, INK, Color("276485"), 25)
	UI.text(card, Rect2(48, 91, 900, 39), "Pick one or more mains. Guests already seated keep their orders.", 21, MID, 620)
	for item in menu.choices:
		var x := 48 + options.size() * 304
		var b := UI.button(card, Rect2(x, 150, 288, 246), "", _toggle_main.bind(item.id), 18)
		b.name = item.id
		options[item.id] = b
		var plate := Plate.new()
		plate.dish = item.id
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.place(b, plate, Rect2(94, 15, 100, 100))
		UI.text(b, Rect2(6, 119, 276, 37), item.label, 24, INK, 830, CENTER)
		var dollars := float(item.cents) / 100.0
		var price := "Base price" if dollars == 0 else "+$%.0f   ·   $%.2f supplies" % [dollars, dollars * .80]
		UI.text(b, Rect2(5, 157, 278, 32), price, 18, MID, 680, CENTER)
		var status := UI.text(b, Rect2(5, 194, 278, 34), "", 18, SEA, 820, CENTER)
		status.name = "Status"
		var mark := UI.mark(b, "check", 240, 18, 28, SEA)
		mark.name = "Check"
	doubles = UI.button(card, Rect2(48, 416, 896, 123), "", _toggle_bulk, 18)
	UI.mark(doubles, "cook", 23, 34, 50, SEA)
	UI.text(doubles, Rect2(93, 8, 590, 39), "Allow double orders", 23, INK, 820)
	UI.text(doubles, Rect2(93, 45, 790, 31), "One in five NPC tables orders two plates. Both must be ready for inspection.", 18, MID, 640)
	UI.text(doubles, Rect2(93, 77, 780, 31), "Visitors can spend both requests on two specials or two tastings.", 18, MID, 640)
	var toggle := UI.text(doubles, Rect2(746, 8, 126, 39), "", 20, SEA, 830, HORIZONTAL_ALIGNMENT_RIGHT)
	toggle.name = "Status"
	note = UI.text(card, Rect2(49, 553, 892, 38), "", 18, MID, 650)
	save = UI.button(card, Rect2(48, 600, 896, 56), "Save menu", _save, 21)
	UI.skin(save, SEA, SEA, Color("078b95"), 28)
	if is_instance_valid(game.current_floor):
		game.send_movement(Vector2.ZERO)
		game.current_floor.set_process(false)
	_refresh()

func _toggle_main(id: String) -> void:
	if id in mains:
		if mains.size() == 1:
			_notice("Keep at least one main. Add another dish before removing this one.")
			return
		mains.erase(id)
	else:
		mains.append(id)
	_refresh()

func _toggle_bulk() -> void:
	bulk = not bulk
	_refresh()

func _highlight(b: Button, enabled: bool) -> void:
	UI.skin(b, MINT if enabled else PALE, SEA if enabled else PALE, Color("caefea"), 26)
	b.add_theme_stylebox_override("focus", UI.box(Color.TRANSPARENT, INK, 26, 3))
	var state: Label = b.get_node("Status")
	state.add_theme_color_override("font_color", SEA if enabled else MID)
	state.text = ("On" if enabled else "Off") if b == doubles else ("On menu" if enabled else "Off menu")
	b.disabled = sending

func _refresh() -> void:
	for id in options:
		_highlight(options[id], id in mains)
		options[id].get_node("Check").visible = id in mains
	_highlight(doubles, bulk)
	save.disabled = sending or mains.is_empty()
	save.text = "Saving…" if sending else "Save menu"
	cancel.disabled = sending
	note.add_theme_color_override("font_color", MID)
	note.text = "Extras pay only for on-time scores of 70+ with no misses. Supplies cost 80% either way."

func _notice(message: String) -> void:
	note.add_theme_color_override("font_color", Color("a73925"))
	note.text = message

func _save() -> void:
	if sending or mains.is_empty():return
	sending = true
	_refresh()
	game.api.post_json("/v1/restaurants/%s/menu" % restaurant_id, {"mains": mains.duplicate(), "bulk": bulk}, _saved)

func _saved(ok: bool, data: Dictionary, _code: int) -> void:
	if game.menu_window != self:return
	sending = false
	if ok:
		game.show_status("Menu saved for new tables.")
		close()
	else:
		_refresh()
		_notice(data.get("error", {}).get("message", "Could not save the menu. Try again."))

func close() -> void:
	if sending:return
	if is_instance_valid(game.current_floor):game.current_floor.set_process(true)
	game.menu_window = null
	hide()
	queue_free()

# The three dish markers share their silhouette at either game resolution.
class Plate:
	extends Control
	var dish: String
	func _draw() -> void:
		draw_circle(Vector2(51, 54), 49, Color("103e5d22"), true, -1, true)
		draw_circle(Vector2(50, 50), 49, Color.WHITE, true, -1, true)
		draw_arc(Vector2(50, 50), 44, 0, TAU, 72, Color("67b7bb"), 2, true)
		draw_circle(Vector2(50, 50), 36, Color("e2eff0"), true, -1, true)
		match dish:
			"house":
				_steak(Vector2(45, 47), 1.0)
				_garnish(Vector2(67, 65))
			"special":
				for i in 3:_steak(Vector2(33 + 13 * i, 57 - i * 6), .66)
				_garnish(Vector2(40, 31))
				_garnish(Vector2(61, 67))
			"tasting":
				for i in 3:
					var pos := Vector2(50, 50) + 19 * Vector2.from_angle(TAU * i / 3.0 - PI / 2)
					_steak(pos, .54)
					_garnish(pos + Vector2(6, 5))
	func _steak(pos: Vector2, zoom: float) -> void:
		draw_set_transform(pos, -.45, Vector2(zoom, zoom))
		draw_style_box(UI.box(Color("d57242"), Color("853d24"), 15, 3), Rect2(-23, -16, 46, 34))
		for i in [-11, 0, 11]:
			draw_line(Vector2(i - 3, -10), Vector2(i + 3, 10), Color("99472c"), 4, true)
		draw_set_transform(Vector2.ZERO)
	func _garnish(pos: Vector2) -> void:
		draw_circle(pos - Vector2(7, 4), 7, Color("278558"), true, -1, true)
		draw_circle(pos + Vector2(4, -5), 7, Color("72ba4c"), true, -1, true)
		draw_circle(pos, 6, Color("e64435"), true, -1, true)
		draw_circle(pos - Vector2(2, 2), 2, Color("ffad71"), true, -1, true)
