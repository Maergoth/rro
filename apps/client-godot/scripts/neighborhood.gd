extends Control
## A street map of the region's permanent ten-column addresses. The controls
## are transparent hit areas. The streets, lots and shops share one canvas.
signal picked(cell: int)

const UI = preload("res://scripts/atlas_ui.gd")
const District = preload("res://scripts/district.gd")
const INK := Color("234b5a")
const PAPER := Color("fff8e6")
const TEAL := Color("007f81")
const VERGE := Color("a9d494")
const SHADOW := Color("28504536")
const PATH := Color("f1dfb8")
const ROAD := Color("84949c")
const CENTERS := [47, 122, 223, 300, 377, 506, 583, 660, 760, 837]
const ROOFS := ["d96550","2c8592","8466a2","e1953e","396489","bd5370","48855e"]
const FOLIAGE := ["6bbd75","4fac89","88bf60","e7b951","6eae69","76c395"]

var tiles: Dictionary = {}
var _shops: Dictionary = {}
var _positions: Array[Vector2] = []
var _scroll: ScrollContainer
var _land: Control
var _overlay: Control
var _selected := -1
var _over := -1
var _seed := 0
var _rows := 0
var _step := 102.0
var _height := 624.0
var _font := UI.font(850)

static func address(cell: int) -> String:
	return District.address(cell)

func setup(entry: Dictionary, selected_cell: int = -1) -> void:
	var capacity := int(entry.capacity)
	var previous := 0
	if _scroll:
		if _seed == hash(str(entry.get("id", ""))):previous = _scroll.scroll_vertical
		remove_child(_scroll)
		_scroll.queue_free()
	tiles.clear()
	_shops.clear()
	_positions.clear()
	_over = -1
	_seed = hash(str(entry.get("id", "")))
	_rows = ceili(capacity / 10.0)
	_height = maxf(624.0, 12.0 + _rows * 102.0)
	_step = (_height - 12.0) / maxi(1, _rows)
	for site in entry.sites:
		_shops[int(site.cell)] = site
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	UI.place(self, _scroll, Rect2(0, 0, 900, 624))
	_land = Control.new()
	_land.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_land.custom_minimum_size = Vector2(882, _height)
	_land.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_land.draw.connect(_paint)
	_scroll.add_child(_land)
	for i in capacity:
		var p := _center(i)
		_positions.append(p)
		var tile := Button.new()
		tile.name = address(i)
		tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var site: Dictionary = _shops.get(i, {})
		tile.tooltip_text = address(i) + "   ·   " + ("Vacant" if site.is_empty() else "%s   ·   %s   ·   %s" % [
			site.name, "NPC" if site.npc else "Player", "Serving" if site.serving else "Closed"])
		for state in ["normal","hover","pressed","focus","disabled"]:
			tile.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		tile.pressed.connect(_pick.bind(i))
		tile.mouse_entered.connect(_hover.bind(i))
		tile.mouse_exited.connect(_leave.bind(i))
		tile.focus_entered.connect(_hover.bind(i))
		tile.focus_exited.connect(_leave.bind(i))
		UI.place(_land, tile, Rect2(p.x - 34, p.y - 42, 68, 82))
		tiles[i] = tile
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.place(_land, _overlay, Rect2(0, 0, 882, _height))
	_overlay.draw.connect(_highlight)
	_scroll.set_deferred("scroll_vertical", previous)
	select(selected_cell)

func select(cell: int) -> void:
	_selected = cell if tiles.has(cell) else -1
	if not _overlay:return
	_overlay.queue_redraw()
	if _selected >= 0:_reveal.call_deferred(_selected)

func _reveal(cell: int) -> void:
	if is_inside_tree() and cell == _selected and tiles.has(cell):
		var y := _positions[cell].y
		if y - 55 < _scroll.scroll_vertical:
			_scroll.scroll_vertical = floori(y - 55)
		elif y + 55 > _scroll.scroll_vertical + _scroll.size.y:
			_scroll.scroll_vertical = ceili(y + 55 - _scroll.size.y)

func _pick(cell: int) -> void:
	select(cell)
	picked.emit(cell)

func _hover(cell: int) -> void:
	_over = cell
	_overlay.queue_redraw()

func _leave(cell: int) -> void:
	if _over == cell:_hover(-1)

func _sway(y: float) -> float:
	return sin(y * .012 + _seed % 9) * 6.5

func _bend(x: float) -> float:
	return sin(x * .017 + _seed % 7) * 4.2

func _center(cell: int) -> Vector2:
	var x := float(CENTERS[cell % 10])
	var y := 6 + (floori(cell / 10.0) + .5) * _step
	var jitter := hash([_seed, cell]) % 7 - 3
	return Vector2(x + _sway(y) + jitter, y + _bend(x) + jitter)

func _line(a: Vector2, b: Vector2, color: Color, width := 1.5) -> void:
	_land.draw_line(a, b, color, width, true)

func _dot(x: float, y: float, radius: float, color: Color) -> void:
	_land.draw_circle(Vector2(x, y), radius, color, true, -1, true)

func _box(x: float, y: float, w: float, h: float, color: Color) -> void:
	_land.draw_rect(Rect2(x, y, w, h), color)

func _shape(coords: Array, color: Color, border := Color.TRANSPARENT) -> void:
	var path := PackedVector2Array()
	for i in range(0, coords.size(), 2):path.append(Vector2(coords[i], coords[i+1]))
	_land.draw_colored_polygon(path, color)
	if border.a:
		path.append(path[0])
		_land.draw_polyline(path, border, 1.25, true)

func _paint() -> void:
	_land.draw_rect(Rect2(0, 0, 910, _height), VERGE)
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	# Texture the entire riverbank before the paths and storefronts.
	for i in 560:
		var x := rng.randf_range(0, 895)
		var y := rng.randf_range(0, _height)
		_dot(x, y, rng.randf_range(.9, 2.8), Color("e1ec915e") if i % 3 else Color("6da87b57"))
	_river()
	for x in [172, 710]:_street(false, x)
	for row in range(0, _rows + 1, 2):_street(true, 6.0 + row * _step)
	if _rows % 2:_street(true, _height - 6)
	for row in range(1, _rows, 2):
		for span in [[0,150],[194,402],[481,687],[732,908]]:
			var lane := PackedVector2Array()
			for x in range(span[0], span[1] + 6, 6):
				var y: float = 6 + _step * row + _bend(x)
				lane.append(Vector2(x + _sway(y), y))
			_land.draw_polyline(lane, Color("8db879"), 10, true)
			_land.draw_polyline(lane, PATH, 7, true)
	for cell in _rows * 10:
		var p := _center(cell)
		rng.seed = hash([_seed, cell, "lot"])
		_land.draw_set_transform(p, 0)
		if cell >= _positions.size():
			_park(cell, rng)
		elif _shops.has(cell):
			_shop(cell, _shops[cell], rng)
		else:
			_vacant(cell, rng)
	_land.draw_set_transform(Vector2.ZERO, 0)

func _river() -> void:
	var river := PackedVector2Array()
	for y in range(-10, int(_height) + 17, 8):
		river.append(Vector2(442 + _sway(y), y))
	for layer in [[76,"86bf8c"],[69,"ebdbb6"],[56,"c7a887"],[50,"489fb0"],[44,"66c8ce"]]:
		_land.draw_polyline(river, Color(layer[1]), layer[0], true)
	for i in range(9, int(_height), 11):
		var x := 442 + _sway(i) + sin(i * .68) * 13
		_line(Vector2(x - 4,i), Vector2(x + 4,i), Color("b6efde90"), 1.7)
	for row in _rows:
		var y := 6 + _step * (row + .5)
		var x := 442 + _sway(y)
		if row % 3 == 1:
			_land.draw_set_transform(Vector2(x-3,y), -.4)
			_shape([-7,-6, 0,-17, 7,-6, 6,12, -6,12], PAPER, INK)
			_shape([-4,-5, 0,-12, 4,-5, 4,9, -4,9], Color("d77548"))
			_box(-5,1,10,3, PAPER)
			_line(Vector2(-11,-4), Vector2(11,7), INK)
			_land.draw_set_transform(Vector2.ZERO, 0)
		else:
			for j in 4:
				_dot(x - 16 + (j % 2) * 5, y + j * 5, 3.6, Color("559c6b"))
			_dot(x - 13, y + 6, 2, PAPER)
		for side in [-1,1]:
			for dy in [-21, 4, 29]:
				var tx: float = x + side * 30
				_dot(tx + 2, y + dy + 2, 6, SHADOW)
				_dot(tx, y + dy, 5, Color("509b72"))
				_dot(tx - 1, y + dy - 2, 4, Color("83be67"))

func _street(horizontal: bool, base: float) -> void:
	var path := PackedVector2Array()
	var span := 916 if horizontal else int(_height) + 16
	for n in range(-12, span, 8):
		path.append(Vector2(n, base + _bend(n)) if horizontal else Vector2(base + _sway(n), n))
	for layer in [[41,"88b987"],[38,"eadfbf"],[29,"fbf2d9"],[25,"6f838d"],[22,"899da5"]]:
		_land.draw_polyline(path, Color(layer[1]), layer[0], true)
	for j in range(0, path.size()-1, 2):
		_line(path[j], path[j+1], Color("f6e7b9"), 1.4)
	if horizontal:
		var bridge := 442 + _sway(base)
		for side in [-1,1]:
			var beam := PackedVector2Array()
			for i in range(-36, 37, 4):beam.append(Vector2(bridge+i,base+_bend(bridge+i)+16*side))
			_land.draw_polyline(beam, INK, 3, true)
			for j in range(0, beam.size(), 3):
				_dot(beam[j].x, beam[j].y, 2.5, PAPER)
		for x in [172,710]:
			var cx: float = x + _sway(base)
			var cy := base + _bend(cx)
			_box(cx - 11, cy - 18, 22, 36, Color("899da5"))
			for j in range(-8, 10, 4):
				_box(cx-17, cy+j, 5, 2, PAPER)
				_box(cx+12, cy+j, 5, 2, PAPER)
		if base > 20 and base < _height - 20:
			for x in [87, 574, 809]:
				var n := hash([_seed, base, x])
				var at: float = x + n % 67 - 33
				var lane := -1 if n % 3 == 0 else 1
				_car(Vector2(at, base + _bend(at) + 5 * lane), PI if lane < 0 else 0.0, n)
	else:
		for row in range(0, _rows, 2):
			var y: float = (row + .64) * _step
			_car(Vector2(base + _sway(y) - 5, y), PI * .5, int(base + y))

func _car(p: Vector2, angle: float, index: int) -> void:
	_land.draw_set_transform(p, angle)
	var tint := Color(ROOFS[index % ROOFS.size()])
	_box(-8,-3,19,9, SHADOW)
	_box(-9,-4,18,8, INK)
	_box(-8,-3,16,6, tint.lightened(.25))
	_box(-6,-3,10,6, INK)
	_box(-4,-3,6,6, tint)
	_box(7,-3,2,2, PAPER)
	_box(7,1,2,2, PAPER)
	_land.draw_set_transform(Vector2.ZERO, 0)

func _tree(x: float, y: float, r: float, tint: Color) -> void:
	_dot(x + 4, y + 4, r, SHADOW)
	_box(x - 1.5, y, 3, r * .95, Color("895f4b"))
	_dot(x, y - 2, r, tint.darkened(.22))
	_dot(x - 1, y - 4, r * .9, tint)
	_dot(x - r * .38, y - r * .55, r * .5, tint.lightened(.2))

func _park(cell: int, rng: RandomNumberGenerator) -> void:
	if cell % 5 == 1:
		_dot(0, 0, 24, PATH)
		_dot(0, 0, 18, INK)
		_dot(0, 0, 16, PAPER)
		_dot(0, 0, 13, Color("4db2c3"))
		_dot(0, 1, 7, Color("8be0e4"))
		_dot(0, 1, 4, INK)
		_box(-2, -8, 4, 10, PAPER)
		_dot(0, -8, 5, PAPER)
		for side in [-1, 1]:
			_line(Vector2(0,-8), Vector2(side*7,-11), Color("f4ffff"))
			_line(Vector2(side*7,-11), Vector2(side*10,-3), Color("f4ffff"))
		return
	for i in rng.randi_range(3,6):
		_tree(rng.randf_range(-22,22), rng.randf_range(-19,14), rng.randf_range(7,13), Color(FOLIAGE[i]))
	if cell % 2:
		_box(-11, 16, 22, 6, Color("966747"))
		_box(-11, 16, 22, 2, Color("f4c282"))

func _vacant(cell: int, rng: RandomNumberGenerator) -> void:
	var side := 1 if rng.randf() < .5 else -1
	var x := side * rng.randf_range(15, 21)
	var y := rng.randf_range(-21, -12)
	_tree(x, y, rng.randf_range(8, 13), Color(FOLIAGE[rng.randi_range(0,5)]))
	if rng.randf() < .56:
		_tree(-x, rng.randf_range(9, 19), rng.randf_range(6, 10), Color(FOLIAGE[rng.randi_range(0,5)]))
	if rng.randf() < .55:
		var fence_x := 7 if side > 0 else -27
		_box(fence_x, 21, 21, 2, Color("7ca476"))
		_box(fence_x, 19, 21, 2, Color("f8e5b7"))
		for i in 3:_box(fence_x+i*10,16,2,7,PAPER)
	for i in 5:
		_dot(-x + rng.randf_range(-6,6), y + rng.randf_range(-4,5), 1.8, PAPER if i % 2 else Color("f7c652"))
	var offset := rng.randi_range(-4, 4)
	_box(-1,offset+3,3,12,Color("795a49"))
	_box(-12,offset-7,29,19,SHADOW)
	_land.draw_style_box(UI.box(Color("fff7d9"),Color("7c9e74"),4), Rect2(-14,offset-10,28,19))
	_label(cell,offset+4,Color("476858"))

func _label(cell: int, baseline: int, tint: Color) -> void:
	_land.draw_string(_font, Vector2(-16,baseline), address(cell), HORIZONTAL_ALIGNMENT_CENTER, 32, 13, tint)

func _shop(cell: int, site: Dictionary, rng: RandomNumberGenerator) -> void:
	var kind := hash([site.id, site.concept]) % 4
	var hue := Color(ROOFS[hash(str(site.id)) % ROOFS.size()])
	var shade := hue.darkened(.28)
	var wall := PAPER.lerp(hue,.21)
	var window := Color("ffd575") if site.serving else Color("326075")
	var w := rng.randi_range(21, 25)
	var top := -rng.randi_range(9, 16)
	# Front steps join the nearest promenade or pavement. The road follows a
	# shallow curve, so its actual edge depends on this storefront's position.
	var p := _positions[cell]
	var street := floori(cell / 10.0) + 1
	var end_y := 6.0 + street * _step + _bend(p.x) - p.y
	if street == _rows or street % 2 == 0:end_y -= 16.0
	if end_y > 29:
		_box(-6, 29, 12, end_y - 29, PATH)
		for y in range(33, int(end_y), 7):_box(-6, y, 12, 1, Color("d1bfa0"))
	_box(-w - 6, 14, 2 * w + 12, 17, PATH)
	_shape([-w,24, w+8,24, w+15,18, w+15,23, w+7,31, -w+6,31], SHADOW)
	_tree(-w-2, -9, 8, Color("5da470"))
	_shape([w,top, w+8,top-9, w+8,15, w,24],wall.darkened(.23),INK)
	_box(-w, top, w*2, 24-top, wall)
	_land.draw_rect(Rect2(-w,top,2*w,24-top), INK, false, 1.5)
	for side in [-1, 1]:
		var start := 7 if side == 1 else -w+3
		_box(start, 4, w-10, 15, INK)
		_box(start+1, 5, w-12, 13, window)
		_box(start+2, 6, 2, 7, Color("ffffff80"))
		_box(start, 11, w-10, 1, wall)
		_box(start-1, 19, w-8, 2, shade)
	_box(-5,3,10,21,shade)
	_box(-3,6,6,10,window)
	_dot(3,17,1,PAPER)
	_box(-7,24,14,2,INK)
	for side in [-1,1]:
		var planter: float = side * (w-3)
		_box(planter-3, 23, 7, 4, Color("a96649"))
		_dot(planter, 22, 4, Color("3a9566"))
		_dot(planter-1, 21, 1.5, Color("ffd36a"))
	# Gable, rooftop patio, tiled hip roof and stepped parapet.
	match kind:
		0:
			_shape([-w-2,top, 0,top-17, w+2,top],hue,INK)
			_shape([0,top-17, 8,top-23, w+10,top-8, w+2,top],shade,INK)
		1:
			_shape([-w-1,top, -w+7,top-12, w+9,top-12, w+1,top],shade,INK)
			_box(-w,top-4,w*2,5,hue)
			_box(9,top-17,9,10,INK)
			_box(8,top-18,11,4,wall)
		2:
			_shape([-w-3,top, -w+7,top-15, w-4,top-15, w+3,top],hue,INK)
			_shape([w-4,top-15, w+3,top, w+10,top-9],shade,INK)
			for y in [4,8,12]:_box(-w+y*.6,top-y,w*2-y*.55,1,shade)
		_:
			_shape([-w,top, -w+6,top-12, w+7,top-12, w,top], shade, INK)
			_box(-w-2,top-7,w*2+4,8,hue)
			_box(-w+4,top-11,w*2-8,5,hue)
			_box(-w-2,top-2,w*2+4,2,PAPER)
	_box(-w, 0, w*2, 6, SHADOW)
	var stripe := (w*2 + 4) / 9.0
	for i in 9:
		var x := -w - 2 + stripe*i
		var tint := PAPER if i % 2 else hue
		_shape([x+1,-5, x+stripe+1,-5, x+stripe,2, x,2], tint)
		_dot(x + stripe*.5, 2, stripe*.5, tint.darkened(.09))
	_land.draw_style_box(UI.box(INK, PAPER, 4), Rect2(-15, -21, 30, 17))
	_label(cell,-8,PAPER)
	if not site.npc:
		_line(Vector2(-w,-7), Vector2(-w,-34), INK, 2)
		_shape([-w,-34,-w+17,-34,-w+12,-29,-w+17,-24,-w,-24],TEAL,PAPER)
	if site.serving:
		_dot(w, -10, 6, INK)
		_dot(w, -10, 4.5, Color("a6ff64"))
		_dot(w-1,-11,1.7,PAPER)

func _highlight() -> void:
	for i in [_over if _over != _selected else -1, _selected]:
		if i < 0 or i >= _positions.size():continue
		var p := _positions[i]
		var chosen: bool = i == _selected
		var tint := Color("fff582") if chosen else PAPER
		var r := 38.0 if _shops.has(i) else 29.0
		_overlay.draw_arc(p, r, 0, TAU, 56, INK, 6, true)
		_overlay.draw_arc(p, r, 0, TAU, 56, tint, 3.5, true)
		if not chosen:continue
		var pin := p - Vector2(0, r + 1)
		pin.y = maxf(pin.y, 13.0)
		_overlay.draw_circle(pin, 12, INK, true, -1, true)
		_overlay.draw_circle(pin, 9.5, tint, true, -1, true)
		_overlay.draw_polyline(PackedVector2Array([pin+Vector2(-5,0),pin+Vector2(-1,4),pin+Vector2(5,-4)]), INK, 2.7, true)
