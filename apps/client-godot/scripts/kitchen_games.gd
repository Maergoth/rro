extends Control
## One 960 × 460 station. The server judges the raw timing or choices.
signal played(inputs: Array)
signal pan_pressed

const UI = preload("res://scripts/atlas_ui.gd")
const INK := Color("103e5d")
const SEA := Color("007b77")
const MUTED := Color("4b687c")
const PAPER := Color("fbfeff")
const ICE := Color("e6f2f6")
const GREEN := Color("d8f4e6")
const RED := Color("b24029")
const INGREDIENTS := ["Tomato", "Basil", "Onion", "Cheese", "Olives"]
const RACKS := ["Plates", "Cups", "Cutlery"]
const COLORS := [Color("f5a84c"), Color("43b99d"), Color("688fce")]
const SEAR_SCALE_MS := 3000.0
const CHECK_DURATION_MS := 650
const SENSE_CHANCE := [0, 45, 75, 100]
const SENSE_LEAD_MS := [0, 0, 150, 300]

var instruction := ""
var buttons: Array[Button] = []
var _game: Dictionary = {}
var _phase := 0
var _seed := 0
var _variant := 0
var _done := false
var _down_at := -1
var _elapsed := 0
var _sear_touch := -1
var _last_check := ""
var _check_until := 0
var live_grill := false
var blocked_label := ""
var pan_scale := 1.0
var pan_cue := ""
var _picks: Array[int] = []
var _bold := UI.font(790)
var _body := UI.font(650)

func setup(challenge: Dictionary, phase: int) -> void:
	size = Vector2(960, 460)
	clip_contents = true
	for button in buttons:
		remove_child(button)
		button.queue_free()
	buttons.clear()
	_picks.clear()
	_game = challenge
	_phase = phase
	_seed = int(challenge.seed)
	_variant = int(challenge.variant)
	_done = false
	_down_at = -1
	_elapsed = 0
	_sear_touch = -1
	_last_check = ""
	_check_until = 0
	set_process(false)
	set_process_input(_game.kind == "sear")
	var recipe: Dictionary=challenge.get("recipe",{})
	match _game.kind:
		"sear":
			if live_grill:
				instruction = "Start a pan. Turn when the crust matches."
				if recipe:instruction = recipe.cut+"    ·    Turn when the crust matches."
				var turn := _button("Start pan", Rect2(466, 352, 482, 92))
				turn.pressed.connect(pan_pressed.emit)
				var check := _button("Check crust", Rect2(12, 12, 430, 432))
				check.tooltip_text = "Check the crust while the food cooks. You can also press F or right-click."
				check.pressed.connect(_check_sear)
				check.disabled = true
				queue_redraw()
				return
			instruction = "Hold to sear. Check without letting go. Release when the crust matches."
			if recipe:instruction=recipe.name+"   /   "+recipe.cut+"   ·   Hold and release when the crust matches."
			var sear := _button("Sear", Rect2(12, 12, 936, 436))
			sear.button_down.connect(_start_sear)
			sear.button_up.connect(_release_sear)
		"prep":
			instruction = "Tap three ingredients in the recipe order, left to right."
			if recipe:instruction=recipe.name+"   /   "+recipe.side+"   ·   "+recipe.method
			for i in INGREDIENTS.size():
				_button(INGREDIENTS[i], Rect2(12 + i * 190, 233, 176, 210)).pressed.connect(_pick.bind(i))
		"inspect":
			instruction = "All three plates should match the order. Tap the incorrect plate."
			if recipe:instruction=recipe.name+"   /   "+recipe.side+"   ·   Tap the plate with the wrong ingredient."
			for i in 3:
				_button("Plate %d" % (i + 1), Rect2(12 + i * 317, 132, 302, 312)).pressed.connect(_pick.bind(i))
		"rack":
			instruction = "Choose the rack for the item on the conveyor."
			for i in 3:
				_button(RACKS[_rack_type(i)], Rect2(12 + i * 317, 210, 302, 234)).pressed.connect(_pick.bind(i))
	queue_redraw()

# Native buttons provide capture during a hold, tab focus and keyboard activation.
# All illustrations and focus cues are drawn beneath them in station coordinates.
func _button(title: String, area: Rect2) -> Button:
	var b := Button.new()
	b.name = title
	b.focus_mode = FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "focus", "pressed", "disabled"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for event in [b.mouse_entered, b.mouse_exited, b.focus_entered, b.focus_exited]:
		event.connect(queue_redraw)
	UI.place(self, b, area)
	buttons.append(b)
	return b

# During service the clock belongs to the server. This local copy drives
# only the browning illustration and a manual reading while at the pan.
func show_pan(scale_ms: float,heated_ms:=0) -> void:
	pan_scale = maxf(1.0, scale_ms)
	blocked_label = ""
	buttons[0].name = "Turn now"
	buttons[0].disabled = false
	buttons[1].disabled = false
	_start_sear()
	_down_at=maxi(0,_down_at-heated_ms)

func burner_status(reason: String) -> void:
	if _done or _down_at>=0 or not live_grill or blocked_label==reason:return
	blocked_label=reason
	buttons[0].disabled=not reason.is_empty()
	queue_redraw()

func finish_pan() -> void:
	set_process(false)
	set_process_input(false)
	_down_at = -1
	_done = true
	buttons[1].disabled = true
	queue_redraw()

func _start_sear() -> void:
	if _done or _down_at >= 0:return
	get_tree().call_group("rro_audio","play_effect","sizzle")
	_down_at = Time.get_ticks_msec()
	set_process(true)
	queue_redraw()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or is_queued_for_deletion() or _game.get("kind") != "sear":return
	# Consume both halves of F before the floor receives unhandled keys.
	if event is InputEventKey and event.keycode == KEY_F:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:_check_sear()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and _down_at >= 0:
		get_viewport().set_input_as_handled()
		if event.pressed:_check_sear()
	elif not live_grill and event is InputEventScreenTouch and not _done and event.device != InputEvent.DEVICE_ID_EMULATION:
		# Only the original finger can release the pan. A second tap samples it.
		var local: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		if event.pressed and buttons[0].get_rect().has_point(local):
			get_viewport().set_input_as_handled()
			if _down_at < 0:
				_sear_touch = event.index
				_start_sear()
			elif event.index != _sear_touch:_check_sear()
		elif not event.pressed and event.index == _sear_touch:
			get_viewport().set_input_as_handled()
			_release_sear()
	elif event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION and _sear_touch >= 0:
		get_viewport().set_input_as_handled()

func _check_sear() -> void:
	if _done or _down_at < 0:return
	# A fixed reading from the animation clock, independent of skill rolls.
	# It does not track the cut as the heat rises.
	var now := Time.get_ticks_msec()
	var remaining := int(_game.target) - floori((now - _down_at) / pan_scale)
	var tolerance := int(_game.tolerance)
	if remaining < -tolerance:_last_check = "Overdone"
	elif remaining <= tolerance:_last_check = "Ready"
	elif remaining <= tolerance + (400 if live_grill else 350):_last_check = "Nearly done"
	else:_last_check = "Too pale"
	_check_until = now + CHECK_DURATION_MS
	queue_redraw()

func _process(_delta: float) -> void:
	if _down_at < 0:return
	_elapsed = floori((Time.get_ticks_msec() - _down_at) / pan_scale)
	if not live_grill and _elapsed >= 5000:_release_sear()
	else:queue_redraw()

func _release_sear() -> void:
	if _done or _down_at < 0:return
	_elapsed = clampi(Time.get_ticks_msec() - _down_at, 0, 5000)
	_down_at = -1
	_sear_touch = -1
	_pick(_elapsed)

func _pick(index: int) -> void:
	if _done:return
	get_tree().call_group("rro_audio","play_effect","chop" if _game.kind=="prep" else "ceramic")
	_picks.append(index)
	queue_redraw()
	if _game.kind == "prep" and _picks.size() < _game.sequence.size():return
	_done = true
	set_process(false)
	for b in buttons:b.disabled = true
	played.emit(_picks.duplicate())

func _draw() -> void:
	if _game.is_empty():return
	match _game.kind:
		"sear":_draw_sear()
		"prep":_draw_prep()
		"inspect":_draw_inspection()
		"rack":_draw_racks()

func _box(rect: Rect2, fill: Color, radius: int, edge := Color.TRANSPARENT, width := 2) -> void:
	draw_style_box(UI.box(fill, edge, radius, width), rect)

func _text(rect: Rect2, title: String, pt: int, tint := INK, bold := true) -> void:
	var font := _bold if bold else _body
	var baseline := rect.get_center().y + (font.get_ascent(pt) - font.get_descent(pt)) * .5
	draw_string(font, Vector2(rect.position.x, roundf(baseline)), title, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, pt, tint)

func _disk(center: Vector2, radius: float, tint: Color) -> void:
	draw_circle(center, radius, tint, true, -1, true)

func _line(a: Vector2, b: Vector2, tint: Color, width: float) -> void:
	draw_line(a, b, tint, width, true)
	_disk(a, width * .5, tint)
	_disk(b, width * .5, tint)

func _shape(coords: Array, tint: Color) -> void:
	var path := PackedVector2Array()
	for i in range(0, coords.size(), 2):
		path.append(Vector2(coords[i], coords[i + 1]))
	draw_colored_polygon(path, tint)
	path.append(path[0])
	draw_polyline(path, tint, 1.2, true)

func _oval(center: Vector2, rx: float, ry: float, tint: Color) -> void:
	var path := PackedVector2Array()
	for i in 40:path.append(center + Vector2.from_angle(TAU * i / 40.) * Vector2(rx, ry))
	draw_colored_polygon(path, tint)
	path.append(path[0])
	draw_polyline(path, tint, 1, true)

func _focus(i: int) -> bool:
	return not _done and (buttons[i].is_hovered() or buttons[i].has_focus())

func _tile(i: int, fill: Color) -> Vector2:
	var rect := buttons[i].get_rect()
	var marked: bool = _done and _picks.back() == i
	var active: bool = _focus(i) or marked
	_box(Rect2(rect.position + Vector2(0, 5), rect.size), Color("cbdee3"), 28)
	_box(rect, (Color("ffe4a3") if marked else GREEN) if active else fill, 28, SEA if active else Color("c7dce4"), 3 if active else 2)
	return rect.get_center()

func _plate(pos: Vector2, radius: float) -> void:
	_disk(pos + Vector2(2, 6), radius, Color("16355027"))
	_disk(pos, radius, Color("aec9d4"))
	_disk(pos - Vector2(0, 2), radius - 2, PAPER)
	draw_arc(pos, radius - 7, 0, TAU, 80, Color("60aeac"), 2, true)
	_disk(pos, radius * .80, Color("d4e5e8"))
	_disk(pos + Vector2(0, 2), radius * .78, Color("ffffff"))

# Ingredients share a 130-unit drawing space between recipe, trays and plates.
func _ingredient(index: int, pos: Vector2, zoom: float, tilt := 0.) -> void:
	draw_set_transform(pos, tilt, Vector2.ONE * zoom)
	match index:
		0:
			_disk(Vector2(0, 4), 54, Color("982d27"))
			_disk(Vector2.ZERO, 54, Color("ee4c36"))
			_disk(Vector2.ZERO, 47, Color("ff9b67"))
			for i in 5:
				var angle := TAU * i / 5.
				var axis := Vector2.from_angle(angle)
				_disk(axis * 27, 17, Color("d63626"))
				for j in [-1, 1]:
					_disk(axis * 29 + axis.orthogonal() * j * 7, 3.8, Color("ffe293"))
			_disk(Vector2.ZERO, 15, Color("ffc384"))
			draw_arc(Vector2.ZERO, 50, 3.42, 4.56, 24, Color("ffe0a9"), 3, true)
		1:
			for i in 3:
				var angle := [-.94, .86, -.09][i] as float
				draw_set_transform(pos + Vector2(0, 36 * zoom), tilt + angle, Vector2.ONE * zoom)
				var tip := -78 if i != 2 else -98
				_shape([0, 0, -15, -12, -24, -32, -22, -52, 0, tip, 21, -56, 26, -33, 17, -14], Color("11614b"))
				_shape([0, -4, -15, -16, -21, -35, -17, -55, 0, tip, 18, -55, 21, -33], Color("4aaa4e"))
				_shape([0, -5, 0, tip, 18, -55, 21, -33, 15, -16], Color("87c947"))
				_line(Vector2(0, 7), Vector2(0, -60), Color("cfeb84"), 3)
				for y in [-23, -41]:
					_line(Vector2(0, y), Vector2(-13, y - 11), Color("c0e07b"), 2)
					_line(Vector2(0, y), Vector2(13, y - 11), Color("c0e07b"), 2)
		2:
			for center in [Vector2(-12, -12), Vector2(13, 10)]:
				_disk(center + Vector2(0, 4), 44, Color("693460"))
				for n in 4:
					_disk(center, 44 - n * 10, Color("ab4f93"))
					_disk(center + Vector2(1, -1), 40 - n * 10, Color("fde3ee"))
				draw_arc(center, 41, 3.7, 5.4, 24, PAPER, 3, true)
		3:
			_shape([-56, -3, 21, -47, 54, -31, 58, 24, -36, 48, -56, 39], Color("ac641a"))
			_shape([-53, -3, 20, -45, 52, -28, 55, 21, -35, 44, -53, 36], Color("eb8d1c"))
			_shape([-54, -3, 21, -46, 55, -29, -35, 8], Color("ffe576"))
			_shape([-35, 8, 55, -29, 55, 21, -35, 44], Color("ffc339"))
			for p in [Vector2(-18, 21), Vector2(12, 7), Vector2(36, 14), Vector2(23, -27)]:
				_disk(p, 7, Color("ffe871"))
				_disk(p - Vector2(0, 2), 7, Color("d47d1c"))
		4:
			for p in [Vector2(4, -25), Vector2(-27, 17), Vector2(29, 22)]:
				_disk(p, 28, Color("3d384b"))
				_disk(p - Vector2(1, 3), 24, Color("24283d"))
				_disk(p + Vector2(5, -3), 11, Color("15182b"))
				_disk(p + Vector2(5, -3), 6, Color("f8593d"))
				draw_arc(p, 21, 3.6, 4.8, 16, Color("978699"), 5, true)
	draw_set_transform(Vector2.ZERO)

func _draw_prep() -> void:
	_box(Rect2(12, 12, 936, 164), Color("e3f4ed"), 26)
	_text(Rect2(18, 44, 161, 40), "Recipe", 27)
	_text(Rect2(18, 88, 161, 38), "%d of 3" % _picks.size(), 21, SEA)
	for i in 3:
		var index := int(_game.sequence[i])
		var rect := Rect2(183 + i * 258, 34, 229, 119)
		var done := i < _picks.size()
		var active := i == _picks.size()
		_box(rect, PAPER, 20, SEA if active else Color("cadfda"), 3 if active else 1)
		_ingredient(index, rect.position + Vector2(53, 59), .61, -.12)
		_text(Rect2(rect.position + Vector2(93, 37), Vector2(126, 46)), INGREDIENTS[index], 23)
		var flag := rect.position + Vector2(19, 0)
		var correct: bool = done and _picks[i] == index
		_disk(flag, 16, (SEA if correct else RED) if done else (INK if active else MUTED))
		_text(Rect2(flag - Vector2(16, 16), Vector2(32, 32)), ("✓" if correct else "×") if done else str(i + 1), 19, PAPER)
		if i < 2:
			var tip := rect.end - Vector2(-19, 59)
			_line(tip, tip - Vector2(8, 8), SEA, 4)
			_line(tip, tip - Vector2(8, -8), SEA, 4)
	var tip:="Tap the ingredients below in recipe order, from left to right."
	if _picks.size()<3:tip="Next    ·    Add "+INGREDIENTS[int(_game.sequence[_picks.size()])]+" from the ingredients below."
	_text(Rect2(12, 180, 936, 51), tip, 21, MUTED)
	for i in INGREDIENTS.size():
		var center := _tile(i, Color("fff7e7"))
		var food := center - Vector2(0, 18)
		_plate(food, 74)
		_ingredient(i, food, 1.03 if _focus(i) else .94, -.15)
		_text(Rect2(center.x - 80, 394, 160, 36), INGREDIENTS[i], 22)

func _draw_inspection() -> void:
	var order: Array[int] = []
	var step := 1 + (_seed >> 4) % 4
	if _game.has("recipe"):
		for ingredient in _game.recipe.garnish:order.append(int(ingredient))
		for i in 5:
			var substitute:=(_seed+i)%5
			if substitute not in order:
				order.append(substitute)
				break
	else:
		for i in 4:order.append((_seed + _variant + i * step) % 5)
	_box(Rect2(12, 12, 936, 103), Color("e3f4ed"), 26)
	_text(Rect2(24, 23, 205, 46), "Order", 26)
	_text(Rect2(24, 65, 205, 35), "3 identical plates", 19, SEA, false)
	draw_dashed_line(Vector2(240, 27), Vector2(240, 100), Color("80b9ad"), 2, 5)
	for i in 3:
		var sx := 266 + i * 225
		_ingredient(order[i], Vector2(sx + 39, 63), .6)
		_text(Rect2(sx + 81, 35, 125, 55), INGREDIENTS[order[i]], 22)
	for i in 3:
		var plate := _tile(i, Color("fff2d5")) - Vector2(0, 20)
		_plate(plate, 121)
		for j in 3:
			var index := order[j]
			if i == int(_game.target) and j == (_seed + _phase) % 3:index = order[3]
			var angle := (j + i + _variant) * TAU / 3. - PI * .5
			_ingredient(index, plate + Vector2.from_angle(angle) * 48, .69, sin(angle) * .2)
		_text(Rect2(plate.x - 125, 392, 250, 42), "Plate %d" % (i + 1), 22)

func _rack_type(i: int) -> int:
	return (i + _seed + _phase) % 3

func _ware(kind: int, pos: Vector2, zoom: float, tilt: float, variation: int) -> void:
	draw_set_transform(pos, tilt, Vector2.ONE * zoom)
	match kind:
		0:
			_plate(Vector2.ZERO, 64)
			draw_arc(Vector2.ZERO, 52, 0, TAU, 64, COLORS[0], 3, true)
			for j in 8:
				_disk(Vector2.from_angle(j * PI / 4.) * 47, 2.3, COLORS[0])
		1:
			draw_arc(Vector2(39, 0), 25, -.62 * PI, .62 * PI, 35, INK, 16, true)
			draw_arc(Vector2(39, 0), 25, -.62 * PI, .62 * PI, 35, Color("b3f2e0"), 10, true)
			_box(Rect2(-53, -42, 99, 94), Color("77c8bd"), 22, INK, 3)
			_box(Rect2(-49, -37, 76, 80), Color("c8f5df"), 19)
			_oval(Vector2(-3, -39), 49, 17, INK)
			_oval(Vector2(-3, -39), 46, 14, PAPER)
			_oval(Vector2(-3, -39), 39, 10, Color("509194"))
			_line(Vector2(-38, -7), Vector2(-38, 19), PAPER, 6)
			for n in variation + 1:
				_disk(Vector2(16 * n - 8 * variation, 9), 5, SEA)
		2:
			_line(Vector2(0, -25), Vector2(0, 59), INK, 19)
			_line(Vector2(0, -25), Vector2(0, 59), Color("acd0ea"), 12)
			_line(Vector2(-3, -8), Vector2(-3, 54), PAPER, 3)
			if variation == 1:
				_box(Rect2(-23, -42, 46, 29), Color("acd0ea"), 13, INK, 3)
				for x in [-19, 0, 19]:
					_line(Vector2(x, -64), Vector2(x, -32), INK, 10)
					_line(Vector2(x, -64), Vector2(x, -32), PAPER, 5)
			else:
				_oval(Vector2(0, -39), 25, 33, INK)
				_oval(Vector2(0, -39), 22, 30, Color("b3d4ed"))
				_oval(Vector2(3, -40), 16, 23, Color("709bbb"))
				_line(Vector2(-12, -48), Vector2(-12, -36), PAPER, 5)
	draw_set_transform(Vector2.ZERO)

func _draw_racks() -> void:
	_box(Rect2(12, 12, 936, 184), Color("356782"), 28)
	_box(Rect2(25, 24, 910, 160), Color("18465e"), 24)
	for i in 23:
		var x := 34 + 39 * i
		_box(Rect2(x, 32, 34, 144), Color("40758e"), 12)
		_line(Vector2(x + 8, 43), Vector2(x + 8, 162), Color("548ba3"), 5)
	for x in [190, 265, 335, 640, 710, 785]:
		_line(Vector2(x, 83), Vector2(x + 21, 103), Color("bce9f2"), 8)
		_line(Vector2(x, 123), Vector2(x + 21, 103), Color("bce9f2"), 8)
	_ware(_rack_type(int(_game.target)), Vector2(480, 103), 1.13, -.19, _variant)
	for i in 3:
		var kind := _rack_type(i)
		var center := _tile(i, ICE)
		var offset := center - Vector2(0, 19)
		var base: Color = COLORS[kind]
		_box(Rect2(offset - Vector2(116, 44), Vector2(232, 91)), base.darkened(.32), 15, INK, 3)
		for j in 3:
			_ware(kind, offset + Vector2((j - 1) * 61, -20), .81, -.20 + .20 * j, j)
		_box(Rect2(offset + Vector2(-115, 8), Vector2(230, 58)), base, 14, INK, 3)
		_box(Rect2(offset + Vector2(-120, 1), Vector2(240, 15)), base.lightened(.45), 6, INK, 3)
		for j in 11:
			var x := offset.x - 93 + j * 18.6
			_line(Vector2(x, offset.y + 28), Vector2(x, offset.y + 51), base.darkened(.32), 8)
		_text(Rect2(center.x - 125, 391, 250, 39), RACKS[kind], 23)

func _draw_sear() -> void:
	var target := int(_game.target)
	var tolerance := int(_game.tolerance)
	var held := _down_at >= 0
	_draw_pan(_elapsed / SEAR_SCALE_MS, held)
	_box(Rect2(466, 12, 482, 321), Color("fff3db"), 28)
	var style := "Light sear" if target < 1300 else ("Golden crust" if target < 1700 else "Deep sear")
	_text(Rect2(466, 21, 482, 52), style, 32)
	var sample := Vector2(707, 199)
	_plate(sample, 116)
	_draw_cut(sample, target / SEAR_SCALE_MS)

	# A single server roll decides whether the cook notices this cut turning.
	# It never changes the pan's colour progression or the accepted hold time.
	var rank := clampi(int(_game.get("senseRank", 0)), 0, 3)
	var roll := clampi(int(_game.get("senseRoll", 50)), 0, 99)
	var remaining := target - _elapsed
	var message := "Searing…" if held else ("Submitted" if _done else "Hold to sear")
	var tint := Color("ffcf72") if held else INK
	var noticed: bool = not pan_cue.is_empty() if live_grill else roll < SENSE_CHANCE[rank] and remaining >= -tolerance and remaining <= tolerance + SENSE_LEAD_MS[rank]
	if held and noticed:
		var on_target := pan_cue == "Ready to turn" if live_grill else remaining <= tolerance
		message = pan_cue if live_grill else ("Good crust" if on_target else "Almost…")
		if rank >= 2:
			tint = Color("fff5c3") if on_target else Color("ffad57")
		if rank == 3:
			# Give the strongest cue beside the food, where the player's looking.
			for side in [-1, 1]:
				for j in 3:
					var ray := Vector2.from_angle((j - 1) * .34) * float(side)
					var origin := Vector2(227, 234) + ray * 109
					_line(origin, origin + ray * (22 if on_target else 12), tint, 6 if on_target else 4)
	var button := Rect2(466, 352, 482, 92)
	_box(button, tint, 31, SEA if _focus(0) else Color.TRANSPARENT, 4)
	if live_grill:
		if _done:
			_text(button, "Turned", 28, PAPER)
			return
		if blocked_label:
			_text(Rect2(466, 359, 482, 42), blocked_label, 26, PAPER)
			_text(Rect2(466, 400, 482, 32), "You can return the ticket", 18, GREEN)
			return
		var title := "Turn now" if held else "Start pan"
		if buttons[0].disabled:title = "Turning…" if held else "Starting…"
		_text(Rect2(466, 359, 482, 42), title, 28, INK if held else PAPER)
		_text(Rect2(466, 400, 482, 32), message if held else "Match the crust on the plate", 18, INK if held else GREEN)
		if held:
			var strip := Rect2(61, 366, 332, 60)
			var checked := Time.get_ticks_msec() < _check_until
			var label := "Last check   ·   " + _last_check if checked else "Check crust   ·   F  /  tap pan"
			_box(strip, GREEN if checked else PAPER, 24, SEA if _focus(1) else INK, 3)
			_text(strip, label, 20, RED if checked and _last_check == "Overdone" else INK)
		return
	if _done:
		_text(button, message, 28, PAPER)
		return
	_text(Rect2(466, 359, 482, 40), message, 27, INK if held else PAPER)
	_text(Rect2(466, 398, 482, 33), "Check   ·   F  /  right-click  /  second finger", 18, INK if held else GREEN)
	if held and Time.get_ticks_msec() < _check_until:
		var report := Rect2(61, 366, 332, 60)
		var fill := GREEN if _last_check == "Ready" else PAPER
		_box(report, fill, 24, INK, 3)
		_text(report, "Last check   ·   " + _last_check, 21, RED if _last_check == "Overdone" else INK)

func _draw_pan(heat: float, held: bool) -> void:
	_box(Rect2(12, 12, 430, 432), Color("e0f1f3"), 30)
	var pos := Vector2(227, 234)
	_disk(pos, 183, Color("60899c"))
	_disk(pos, 175, Color("203945"))
	for i in 24:
		var ray := Vector2.from_angle(i * TAU / 24.)
		_line(pos + ray * 151, pos + ray * (170 + 3 * sin(i + 51 * heat)), Color("ff9544") if held else Color("648697"), 10)
	_line(pos + Vector2(94, -103), pos + Vector2(173, -180), INK, 44)
	_line(pos + Vector2(94, -108), pos + Vector2(173, -185), Color("50758b"), 31)
	_line(pos + Vector2(156, -168), pos + Vector2(171, -183), INK, 10)
	_disk(pos, 155, Color("112c3d"))
	_disk(pos, 151, Color("91b1be"))
	_disk(pos, 145, Color("223f50"))
	_disk(pos, 128, Color("182f40"))
	draw_arc(pos, 135, 1.15, 2.5, 35, Color("4f7180"), 5, true)
	for i in 18:
		var ray := Vector2.from_angle(i * 2.4)
		var p := pos + ray * (104 + 13 * sin(i))
		_disk(p, 2.5 + 1.7 * sin(heat * 68 + i), Color("e9b55a"))
	_draw_cut(pos, heat)
	var garnish: Array=_game.get("recipe",{}).get("garnish",[0,0,1])
	_ingredient(int(garnish[0]), pos + Vector2(69, 67), .46, .1)
	_ingredient(int(garnish[1]), pos + Vector2(27, 91), .36, -.3)
	_ingredient(int(garnish[2]), pos + Vector2(-46, -79), .52, -.2)
	if held:
		var smoke := smoothstep(.18, .89, heat)
		var steam := Color(PAPER, .21 + smoke * .39).lerp(Color("887564cf"), smoothstep(.7, .97, heat))
		for i in 3:
			var points := PackedVector2Array()
			for j in 18:
				points.append(pos + Vector2((i - 1) * 45 + 6 * sin(j * .5 + 19 * heat), -42 - (3 + 2.5 * smoke) * j))
			draw_polyline(points, steam, 3 + smoke * 5, true)

# Draw the order and the pan from the same recipe. Grill marks widen with
# heat so players can compare the crust even when hues are hard to distinguish.
func _draw_cut(pos: Vector2, heat: float) -> void:
	var brown := clampf(heat / .48, 0, 1)
	var charred := clampf((heat - .48) / .4, 0, 1)
	var meat := Color("de6960").lerp(Color("e9963b"), brown).lerp(Color("513125"), charred)
	draw_set_transform(pos, -.46 + _variant * .11)
	var cut := [-102, 5, -95, -37, -62, -65, -20, -69, 52, -57, 91, -34, 103, -4, 91, 41, 66, 57, 32, 59, -16, 47, -59, 60, -88, 49]
	_shape(cut, Color("762e21"))
	_shape([-98, 3, -91, -36, -58, -61, -25, -65, 50, -53, 86, -33, 98, -3, 86, 36, 63, 50, 29, 53, -18, 42, -59, 54, -85, 41], Color("ffcc91").lerp(Color("83452e"), brown * .6 + charred * .4))
	_shape([-91, 1, -80, -31, -52, -53, 3, -55, 61, -41, 89, -10, 81, 28, 61, 40, 23, 47, -22, 34, -56, 46, -78, 31], meat)
	for i in 6:
		var x := -65 + i * 25
		var border := absf(float(i) - 2.5) * 7
		_line(Vector2(x - 13, -42 + border), Vector2(x + 13, 38 - border), Color(Color("3e2119"), .64 * brown + .36 * charred), 2 + 6 * brown + 8 * charred)
	for i in 26:
		_disk(Vector2(76 * sin(i * 2.1), 30 * cos(i * 4.4)), 1.8, Color("ffe7b8") if i % 2 else Color("492822"))
	draw_set_transform(Vector2.ZERO)
