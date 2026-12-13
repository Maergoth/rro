extends Control
## Only draw placement previews here. The server owns the accepted loadout.
signal selected(item_id: String)
signal place(item_id: String, x: int, y: int)

const UI = preload("res://scripts/atlas_ui.gd")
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
var pressed_cell := OUT
var pressed_id := ""
var dragging := false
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

func destination(cell: Vector2i) -> Vector2i:
	if dragging:
		# Keep the square grabbed by the player under the pointer.
		return cell - pressed_cell + spots[pressed_id].position
	return cell

func cancel_drag() -> void:
	pressed_id = ""
	pressed_cell = OUT
	dragging = false

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hover = cell_at(event.position)
		if pressed_id != "" and hover != pressed_cell:dragging = true
		var key := pressed_id if dragging else chosen
		if not dragging and occupying(hover) != "":
			mouse_default_cursor_shape = CURSOR_POINTING_HAND
		elif key in owned_ids:
			mouse_default_cursor_shape = CURSOR_CAN_DROP if fits(key, destination(hover)) else CURSOR_FORBIDDEN
		else:mouse_default_cursor_shape = CURSOR_ARROW
		queue_redraw()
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
		var pick := pressed_id != "" and pressed_cell == hover
		var candidate := pressed_id if pressed_id != "" else chosen
		dragging = pressed_id != "" and not pick
		var cell := destination(hover)
		var valid := hover != OUT and (dragging or pressed_cell == hover) and fits(candidate, cell)
		# Receivers may rebuild the entire shop during either signal.
		cancel_drag()
		if pick:selected.emit(candidate)
		elif valid:place.emit(candidate, cell.x, cell.y)

func _get_tooltip(at_position: Vector2) -> String:
	var cell := cell_at(at_position)
	var key := occupying(cell)
	if not dragging and key != "":return str(stock[key].label) + "  ·  Drag to move"
	key = pressed_id if dragging else chosen
	if key not in owned_ids or not stock.has(key):return ""
	var span := footprint(key)
	if not fits(key, destination(cell)):return "Needs %d × %d clear slots" % [span.x, span.y]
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
			draw_style_box(UI.box(Color("11334a"), Color("29536a"), 13), region)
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
		Glyph.paint(self, key, Rect2(center - Vector2.ONE * icon_size * .5, Vector2.ONE * icon_size), ink)
	if hover == OUT or (not dragging and under_pointer != ""):return
	var key := pressed_id if dragging else chosen
	if key not in owned_ids or not stock.has(key):return
	var cell := destination(hover)
	var good := fits(key, cell)
	var region := bounds(BOARD.intersection(Rect2i(cell, footprint(key))))
	var ink := MINT if good else RED
	draw_style_box(UI.box(Color(ink, .21), ink, 13, 2), region)
	if good:
		Glyph.paint(self, key, Rect2(region.get_center() - Vector2(20, 20), Vector2(40, 40)), ink)
	else:
		var center := bounds(Rect2i(hover, Vector2i.ONE)).get_center()
		draw_circle(center, 14, Color("462935"), true, -1, true)
		for s in [-1, 1]:
			var offset := Vector2(6, 6 * s)
			draw_line(center - offset, center + offset, RED, 2.5, true)

static func symbol(parent: Control, item_id: String, rect: Rect2, tint: Color) -> void:
	var glyph := Glyph.new()
	glyph.mouse_filter = MOUSE_FILTER_IGNORE
	glyph.key = item_id
	glyph.ink = tint
	UI.place(parent, glyph, rect)

class Glyph:
	extends Control
	var key: String
	var ink: Color

	func _draw() -> void:
		paint(self, key, Rect2(Vector2.ZERO, size), ink)

	static func stroke(c: Control, points: Array, tone: Color, width := 1.7) -> void:
		var path := PackedVector2Array()
		for i in range(0, points.size(), 2):path.append(Vector2(points[i], points[i + 1]))
		c.draw_polyline(path, tone, width, true)

	static func paint(c: Control, item: String, rect: Rect2, tone: Color) -> void:
		var ratio := minf(rect.size.x, rect.size.y) / 32.0
		c.draw_set_transform(rect.get_center() - Vector2(16, 16) * ratio, 0, Vector2.ONE * ratio)
		match item:
			"cologne":
				c.draw_style_box(UI.box(Color.TRANSPARENT,tone,4,2),Rect2(6,11,20,17))
				stroke(c,[12,11,12,6,20,6,20,11],tone)
				stroke(c,[16,6,16,3,24,3],tone)
				c.draw_circle(Vector2(16,20),4,tone,false,1.8,true)
			"socks","compression-socks":
				stroke(c,[13,4,25,4,25,20,12,29,6,28,4,23,13,17,13,4],tone)
				stroke(c,[13,9,25,9],tone)
				if item=="compression-socks":stroke(c,[13,13,25,13],tone)
			"charm":
				c.draw_circle(Vector2(15,16),11,tone,false,1.8,true)
				for j in 4:c.draw_circle(Vector2(22,23)+Vector2.from_angle(j*PI/2)*3,2.5,tone)
			"hand-cream":
				stroke(c,[6,4,26,4,21,23,11,23,6,4],tone)
				stroke(c,[12,23,12,28,20,28,20,23],tone)
				stroke(c,[12,13,20,13],tone)
				stroke(c,[16,9,16,17],tone)
			"puzzle-book":
				c.draw_style_box(UI.box(Color.TRANSPARENT,tone,3,2),Rect2(5,4,22,24))
				for i in [9,14,19,24]:
					stroke(c,[i,8,i,23],tone,1.1)
					stroke(c,[9,i-1,24,i-1],tone,1.1)
				c.draw_rect(Rect2(14,13,5,5),tone)
			"earring-single", "earring-pair":
				for x in ([16] if item == "earring-single" else [9, 23]):
					c.draw_circle(Vector2(x, 6), 2.6, tone, false, 1.7, true)
					stroke(c, [x,9,x,12,x-5,20,x,28,x+5,20,x,12], tone)
					stroke(c, [x-5,20,x+5,20,x,20,x,27], tone, 1.2)
			"nose-ring":
				c.draw_arc(Vector2(16, 16), 11, -.26 * PI, 1.26 * PI, 48, tone, 2.2, true)
				for x in [9, 23]:c.draw_circle(Vector2(x, 8), 2.5, tone, true, -1, true)
				c.draw_circle(Vector2(16, 27), 2.3, tone, true, -1, true)
			"pocket-notebook":
				c.draw_style_box(UI.box(Color.TRANSPARENT, tone, 3, 2), Rect2(6, 4, 20, 24))
				for y in [9, 16, 23]:stroke(c, [3,y,9,y], tone)
				stroke(c, [12,10,21,10], tone)
				stroke(c, [12,15,19,15], tone)
				stroke(c, [16,28,16,22,20,22,20,28], tone)
			"towel":
				stroke(c, [5,23,5,8,8,5,24,5,27,8,27,24,24,27,8,27,5,24,5,22], tone)
				stroke(c, [5,19,13,19,13,8,16,5], tone)
				stroke(c, [13,19,26,19], tone)
				stroke(c, [6,23,26,23], tone, 1.2)
				stroke(c, [9,10,9,16], tone, 1.2)
			"lucky-coin":
				c.draw_circle(Vector2(16, 16), 13, tone, false, 1.8, true)
				c.draw_circle(Vector2(16, 16), 10, tone, false, 1.1, true)
				stroke(c, [16,8,18,14,23,16,18,18,16,24,14,18,9,16,14,14,16,8], tone, 1.6)
			"timer":
				c.draw_circle(Vector2(16, 18), 11, tone, false, 1.9, true)
				stroke(c, [12,3,20,3,16,3,16,7], tone, 2)
				stroke(c, [24,10,27,7], tone, 2)
				stroke(c, [16,11,16,18,21,21], tone, 1.8)
				c.draw_circle(Vector2(16, 18), 1.6, tone, true, -1, true)
			_:
				stroke(c, [4,11,16,4,28,11,28,23,16,30,4,23,4,11,16,18,28,11,16,18,16,30], tone)
		c.draw_set_transform(Vector2.ZERO)
