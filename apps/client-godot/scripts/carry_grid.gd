extends Control
## Only draw placement previews here. The server owns the accepted loadout.
signal selected(item_id: String)
signal place(item_id: String, x: int, y: int)
signal empty_cell(cell: Vector2i)
signal remove(item_id: String)
signal rejected(message: String)

const UI = preload("res://scripts/atlas_ui.gd")
const Art = preload("res://scripts/style_art.gd")
const BOARD := Rect2i(0, 0, 4, 3)
const OUT := Vector2i(-1, -1)
const GOLD := Color("ffd482")
const MINT := Color("83efce")
const RED := Color("ff947b")

var stock := {}
var spots := {}
var chosen := ""
var owned_ids: Array = []
var hover := OUT
var target := OUT
var pressed_cell := OUT
var pressed_id := ""
var dragging := false
var external_id := ""
var enabled := true:
	set(value):
		enabled = value
		if not enabled:
			cancel_drag()
			hover = OUT
			external_id = ""
			mouse_default_cursor_shape = CURSOR_ARROW
		queue_redraw()
var caption_font := UI.font(710)

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	mouse_exited.connect(func():
		hover = OUT
		queue_redraw())

func setup(items: Array, carried: Array, selected_id: String, owned: Array) -> void:
	stock.clear()
	spots.clear()
	chosen = selected_id
	owned_ids = owned
	cancel_drag()
	for item in items:
		if item.get("worn", false) or item.get("kind", "") == "clothes":continue
		if int(item.get("w", 0)) <= 0 or int(item.get("h", 0)) <= 0:continue
		stock[item.id] = item
	for entry in carried:
		var key: String = entry.itemId
		if stock.has(key):
			spots[key] = Rect2i(Vector2i(int(entry.x), int(entry.y)), footprint(key))
	queue_redraw()

func footprint(key: String) -> Vector2i:
	return Vector2i(int(stock[key].w), int(stock[key].h))

func cell_at(point: Vector2) -> Vector2i:
	if not Rect2(Vector2.ZERO, size).has_point(point):return OUT
	return Vector2i((point * Vector2(BOARD.size) / size).floor())

func occupying(cell: Vector2i) -> String:
	for key in spots:
		if spots[key].has_point(cell):return key
	return ""

func fits(key: String, cell: Vector2i) -> bool:
	if not stock.has(key) or key not in owned_ids:return false
	var region := Rect2i(cell, footprint(key))
	if not BOARD.encloses(region):return false
	var slot: String = stock[key].get("slot", "")
	for other in spots:
		if other == key or (slot != "" and stock[other].get("slot", "") == slot):continue
		if region.intersects(spots[other]):return false
	return true

# An empty square is a target anywhere in the footprint. Prefer placing the
# top left there, but also allow a two-cell item at a right or bottom edge.
func fit_at(key: String, cell: Vector2i) -> Vector2i:
	if not BOARD.has_point(cell) or not stock.has(key) or key not in owned_ids:return OUT
	var span := footprint(key)
	for y in span.y:
		for x in span.x:
			var origin := cell - Vector2i(x, y)
			if fits(key, origin):return origin
	return OUT

func choices(cell: Vector2i) -> Array[String]:
	var result: Array[String] = []
	for key in stock:
		if fit_at(key, cell) != OUT:result.append(key)
	return result

func destination(cell: Vector2i) -> Vector2i:
	if dragging:
		# Keep the square grabbed by the player under the pointer.
		return cell - pressed_cell + spots[pressed_id].position
	return fit_at(external_id if external_id != "" else chosen, cell)

func cancel_drag() -> void:
	pressed_id = ""
	pressed_cell = OUT
	dragging = false

static func drag_item(id: String, source: Control) -> Variant:
	var preview := TextureRect.new()
	preview.texture = Art.texture(id)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.size = Vector2(48, 48)
	preview.mouse_filter = MOUSE_FILTER_IGNORE
	source.set_drag_preview(preview)
	return {"carry_item": id}

func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	if not enabled or not data is Dictionary:return false
	var key := str(data.get("carry_item", ""))
	if not stock.has(key) or key not in owned_ids:return false
	external_id = key
	hover = cell_at(at_position)
	queue_redraw()
	return fit_at(key, hover) != OUT

func _drop_data(at_position: Vector2, data: Variant) -> void:
	if not enabled or not data is Dictionary:return
	var key := str(data.get("carry_item", ""))
	var cell := fit_at(key, cell_at(at_position))
	if cell == OUT:
		rejected.emit("This item doesn't fit here.")
		return
	place.emit(key, cell.x, cell.y)

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		external_id = ""
		cancel_drag()
		hover = OUT
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if not enabled:return
	if event is InputEventMouseMotion:
		hover = cell_at(event.position)
		if pressed_id != "" and hover != pressed_cell:dragging = true
		if dragging:
			mouse_default_cursor_shape = CURSOR_CAN_DROP if fits(pressed_id, destination(hover)) else CURSOR_FORBIDDEN
		elif occupying(hover) == "" and fit_at(chosen, hover) != OUT:
			mouse_default_cursor_shape = CURSOR_CAN_DROP
		else:mouse_default_cursor_shape = CURSOR_POINTING_HAND
		queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		accept_event()
		cancel_drag()
		queue_redraw()
		var key := occupying(cell_at(event.position))
		if key != "":remove.emit(key)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		hover = cell_at(event.position)
		queue_redraw()
		if event.pressed:
			pressed_cell = hover
			pressed_id = occupying(hover)
			dragging = false
			return
		if pressed_cell == OUT:return
		var same := pressed_cell == hover
		var picked := pressed_id
		dragging = picked != "" and not same
		var cell := destination(hover)
		# Receivers may rebuild the entire shop during any signal.
		cancel_drag()
		if picked != "":
			if same:selected.emit(picked)
			elif hover == OUT:remove.emit(picked)
			elif fits(picked, cell):place.emit(picked, cell.x, cell.y)
			else:rejected.emit("This item doesn't fit here.")
		elif same:
			if cell != OUT:place.emit(chosen, cell.x, cell.y)
			else:empty_cell.emit(hover)

func _get_tooltip(at_position: Vector2) -> String:
	var cell := cell_at(at_position)
	var key := occupying(cell)
	if not dragging and key != "":
		var item: Dictionary = stock[key]
		var title := "%s   ·   %d × %d" % [item.label, item.w, item.h]
		if item.get("effect", ""):title += "\n" + str(item.effect)
		if enabled:title += "\nDrag to move or right-click to remove"
		return title
	if not enabled:return ""
	key = pressed_id if dragging else chosen
	if not dragging and fit_at(key, cell) == OUT:return "Choose an item for this slot"
	if dragging and not fits(key, destination(cell)):return "Drag outside to remove"
	return ("Release to move " if dragging else "Place ") + str(stock[key].label)

func bounds(area: Rect2i) -> Rect2:
	var pitch := size / Vector2(BOARD.size)
	return Rect2(Vector2(area.position) * pitch, Vector2(area.size) * pitch).grow(-4.0)

func _draw() -> void:
	draw_style_box(UI.box(Color("09263b"), Color("21485f"), 17), Rect2(Vector2.ZERO, size))
	var under_pointer := occupying(hover)
	for y in BOARD.size.y:
		for x in BOARD.size.x:
			var cell := Vector2i(x, y)
			var region := bounds(Rect2i(cell, Vector2i.ONE))
			var dot := region.get_center()
			if cell == target:draw_style_box(UI.box(Color("355056"), GOLD, 13, 2), region)
			else:draw_style_box(UI.box(Color("11334a"), Color("29536a"), 13), region)
			draw_line(dot - Vector2(5, 0), dot + Vector2(5, 0), Color("44748b"), 2)
			draw_line(dot - Vector2(0, 5), dot + Vector2(0, 5), Color("44748b"), 2)
	for key in spots:
		var region := bounds(spots[key])
		var active: bool = key == chosen
		var dim: bool = dragging and key == pressed_id
		var edge := GOLD if active else MINT if key == under_pointer else Color("389799")
		var fill := Color("194956") if active else Color("0f505d")
		draw_style_box(UI.box(Color("123a4b") if dim else fill, edge, 13, 2 if active else 1), region)
		var ink := Color("68949d") if dim else GOLD if active else MINT
		var icon_size := 74.0 if region.size.y > 110 else 47.0
		var center := region.get_center()
		if region.size.x > 110:
			center.y -= 11.0
			var caption := Rect2(region.position.x + 3, region.end.y - 25, region.size.x - 6, 21)
			if region.size.y > 110:caption.position.y -= 9
			draw_string(caption_font, caption.position + Vector2(0, 15), stock[key].label, HORIZONTAL_ALIGNMENT_CENTER, caption.size.x, 14, ink)
		var picture:=Art.texture(key)
		if picture:draw_texture_rect(picture,Rect2(center-Vector2.ONE*icon_size*.5,Vector2.ONE*icon_size),false,Color(1,1,1,.45) if dim else Color.WHITE)
	if not enabled or hover == OUT or (external_id == "" and not dragging and under_pointer != ""):return
	var key := pressed_id if dragging else external_id if external_id != "" else chosen
	var cell := destination(hover)
	var good := fits(key, cell)
	if not good and not dragging and external_id == "":
		draw_style_box(UI.box(Color(MINT, .12), MINT, 13, 2), bounds(Rect2i(hover, Vector2i.ONE)))
		return
	var region := bounds(Rect2i(cell, footprint(key)) if good else Rect2i(hover, Vector2i.ONE))
	var ink := MINT if good else RED
	draw_style_box(UI.box(Color(ink, .21), ink, 13, 2), region)
	if good:
		var picture:=Art.texture(key)
		if picture:draw_texture_rect(picture,Rect2(region.get_center()-Vector2(20,20),Vector2(40,40)),false)
	else:
		var center := bounds(Rect2i(hover, Vector2i.ONE)).get_center()
		draw_circle(center, 14, Color("462935"), true, -1, true)
		for s in [-1, 1]:
			var offset := Vector2(6, 6 * s)
			draw_line(center - offset, center + offset, RED, 2.5, true)
