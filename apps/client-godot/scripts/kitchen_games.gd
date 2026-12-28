extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## One 960 × 460 station. The server judges the raw timing or choices.
signal played(inputs: Array)
signal pan_pressed
signal pan_action(operation:String)
signal food_selected(ticket: Dictionary)

const UI = preload("res://scripts/atlas_ui.gd")
const Dish=preload("res://scripts/dish_art.gd")
const Recipe=preload("res://scripts/recipe_target.gd")
const GrillQueue=preload("res://scripts/grill_queue.gd")
const INK := Color("103e5d")
const SEA := Color("007b77")
const MUTED := Color("4b687c")
const PAPER := Color("fbfeff")
const ICE := Color("e6f2f6")
const GREEN := Color("d8f4e6")
const RED := Color("b24029")
const INGREDIENTS := ["Tomato", "Basil", "Onion", "Cheese", "Olives"]
const RACKS := ["Plates", "Cups", "Cutlery", "Pans"]
const Sorter=preload("res://scripts/drag_sort.gd")
var sorting:=Sorter.new()
const COLORS := [Color("f5a84c"), Color("43b99d"), Color("688fce"), Color("d48963")]
const BROWNING_UNITS := 3000.0
const CHECK_DURATION_MS := 4000
const CHECK_COOLDOWN_MS := 10000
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
var _heat_at_sync_ms := 0
var _elapsed := 0
var turn_degrees:=0.
var turn_origin:=Vector2.ZERO
var turn_pivot:=Vector2.ZERO
var turn_start:=0.
var turn_grip:=0.
var turning:=false
var dragged:=false
var cut_rotation:=0.
var technique:="grill"
var rim_angle:=0.
var last_rim:=Vector2.ZERO
var butter_side:=0
var spoon_x:=0.
var _last_check := ""
var _check_until := 0
var check_ready:=0
var flips:=0
var flip_button:Button
var flip_required:=false
var crosshatch:=false
var temperature_target:=0
var live_grill := false
var blocked_label := ""
var pan_scale := 1.0
var pan_cue := ""
var grill: Array[Dictionary]=[]
var grill_page:=0
var grill_focus:=-1
var grill_next: Button
const PAGE:=12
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
	_heat_at_sync_ms = 0
	_elapsed = 0
	turn_degrees=0.
	turn_grip=0.
	turning=false
	dragged=false
	butter_side=0
	spoon_x=0.
	rim_angle=0.
	last_rim=Vector2.ZERO
	_last_check = ""
	_check_until = 0
	check_ready=0
	flips=int(challenge.get("flipCount",0))
	temperature_target=int(challenge.get("targetTempF",0))
	flip_required=challenge.get("flipRequired",false)
	crosshatch=challenge.get("crosshatch",false)
	grill.clear()
	grill_page=0
	grill_focus=-1
	set_process(false)
	set_process_input(_game.kind == "sear")
	var recipe: Dictionary=challenge.get("recipe",{})
	match _game.kind:
		"sear":
			technique=recipe.get("action","grill")
			instruction=grill_instruction()
			var turn := _button(action_caption(false), Rect2(711, 347, 237, 96))
			turn.pressed.connect(pan_pressed.emit)
			var check := _button("Check Temp", Rect2(711, 275, 237, 60))
			check.tooltip_text = Bindings.hint("Read the internal temperature every 10 seconds. Press F or right-click.")
			check.pressed.connect(_check_sear)
			check.disabled = true
			grill_next=_button("Next burners",Rect2(492,10,185,40))
			grill_next.pressed.connect(next_grill)
			grill_next.hide()
			for i in PAGE:
				var hot:=_button("Grill slot "+str(i+1),Rect2())
				hot.pressed.connect(select_food.bind(i))
				hot.hide()
			flip_button=_button("Flip",Rect2(711,337,237,46))
			flip_button.tooltip_text="Flip once for an even crust. Each extra flip costs 10% quality."
			flip_button.pressed.connect(_flip)
			flip_button.hide()
			queue_redraw()
		"prep":
			stroke.clear()
			cuts.clear()
			guide_age=0.
			set_process(true)
			hint=""
			instruction="Remember the angle. Drag to slice as the guide fades."
			if recipe:instruction=Recipe.plate_name(recipe)+"   ·   "+instruction
			mouse_default_cursor_shape=CURSOR_CROSS
		"inspect":
			instruction = "All three plates should match the order. Tap the incorrect plate."
			if recipe:instruction=recipe.name+"   /   "+recipe.side+"   ·   Tap the plate with the wrong ingredient."
			for i in 3:
				_button("Plate %d" % (i + 1), Rect2(12 + i * 317, 132, 302, 312)).pressed.connect(_pick.bind(i))
		"rack":
			instruction = "Drag each dish off the conveyor into a matching rack."
			focus_mode=FOCUS_ALL
			# The whole highlighted rack including its label accepts drops.
			sorting.setup(challenge.sequence if challenge.sequence else [challenge.target],103,Rect2(12,210,302,234),317)
	queue_redraw()

# Native buttons provide tab focus and keyboard activation.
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
	if _done or scale_ms<=0.:return
	pan_scale = scale_ms
	blocked_label = ""
	buttons[0].name = action_caption(true)
	buttons[0].disabled = false
	buttons[1].disabled = false
	flip_button.visible=flip_required
	if flip_required and not buttons[0].text:
		buttons[0].position.y=390
		buttons[0].size.y=54
	if _down_at<0:get_tree().call_group("rro_audio","play_effect","sizzle")
	# Heat can predate this client session. Replace the previous sample
	# on each focus receipt, even if the same pan is acknowledged twice.
	_down_at=Time.get_ticks_msec()
	_heat_at_sync_ms=maxi(0,heated_ms)
	_elapsed=_browning(_down_at)
	set_process(true)
	queue_redraw()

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
	buttons[0].disabled = true
	flip_button.hide()
	queue_redraw()

func _browning(now: int) -> int:
	return clampi(floori((_heat_at_sync_ms+maxi(0,now-_down_at))/pan_scale),0,5000)

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or is_queued_for_deletion() or _game.get("kind") != "sear":return
	if event is InputEventKey and get_viewport().gui_get_focus_owner() is TextEdit:return
	if not _done and (crosshatch or technique in ["baste","onion"]):_rotation_input(event)
	# Consume both halves of F before the floor receives unhandled keys.
	if event is InputEventKey and Bindings.code(event) == KEY_F:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:_check_sear()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and _down_at >= 0:
		get_viewport().set_input_as_handled()
		if event.pressed:_check_sear()

func grill_instruction() -> String:
	var recipe: Dictionary=_game.get("recipe",{})
	var cut: String=recipe.get("cut","Steak")
	if cut=="Burger":cut="Patty"
	var portion: Dictionary=recipe.get("portion",{})
	if temperature_target:
		var name_tag:String=portion.get("doneness",cut)
		if technique=="baste":name_tag="Baste"
		elif technique=="onion":name_tag="Onions"
		return "%s   ·   Target %d°F internal"%[name_tag,temperature_target]
	if portion:
		return "%s   ·   %s   ·   %s at standard thickness"%[cut,portion.doneness,Recipe.cook_time(portion.baseSeconds)]
	var timing:="   ·   "+Recipe.cook_time(recipe.stageSeconds) if recipe.get("stageSeconds") else ""
	match technique:
		"baste":return "Baste"+timing+"   ·   Sweep between dots 3 times. Lift at gold."
		"onion":return "Finish onions"+timing+"   ·   Stir half a turn. Lift at amber."
	return cut+timing+"   ·   Check the internal temperature."

func grill_marks() -> String:
	return _game.get("grillMarks","crosshatch" if crosshatch else "parallel" if flip_required else "none")

func crosshatched() -> bool:
	return crosshatch and absf(absf(turn_degrees)-90.)<=8.

func action_caption(heated: bool) -> String:
	match technique:
		"baste":return "Lift cut" if heated else "Start basting"
		"onion":return "Lift onions" if heated else "Finish onions"
	return "Finish" if heated else "Start grilling"

func _baste_edge(side: int) -> void:
	if butter_side!=0 and side!=butter_side:
		turn_degrees=minf(4.,turn_degrees+1.)
		get_tree().call_group("rro_audio","play_effect","sizzle")
	butter_side=side

func _spoon(pos: Vector2,rect: Rect2,press: bool) -> void:
	var delta:=pos-rect.get_center()
	var radius:=(rect.size.y-68.)*.5
	if technique=="baste":
		spoon_x=clampf(delta.x/(radius*.81),-1.,1.)
		if absf(delta.y)>radius or absf(delta.x)>rect.size.x*.58:
			butter_side=0
			return
		if absf(spoon_x)>=.85:_baste_edge(signi(roundi(spoon_x)))
		if not press:dragged=true
		return
	if delta.length()<radius*.28 or delta.length()>radius*1.65:
		last_rim=Vector2.ZERO
		return
	rim_angle=delta.angle()
	if not press and last_rim!=Vector2.ZERO:
		var movement:=last_rim.angle_to(delta)
		if absf(movement)<PI*.55:
			turn_degrees=clampf(turn_degrees+rad_to_deg(movement),-180.,180.)
			if absf(turn_degrees)>4.:dragged=true
	last_rim=delta

# Drag anywhere on the selected burner, or adjust with the arrow keys.
# Dragging changes the food. Heat advances independently from a start click.
func _rotation_input(event: InputEvent) -> void:
	if event is InputEventKey and _down_at>=0 and event.keycode in [KEY_LEFT,KEY_RIGHT]:
		get_viewport().set_input_as_handled()
		if event.pressed:
			var direction:=1 if event.keycode==KEY_RIGHT else -1
			if technique=="baste":
				if butter_side==0:butter_side=-direction
				_baste_edge(direction)
				spoon_x=direction
			else:
				turn_degrees=clampf(turn_degrees+10.*direction,-180.,180.)
				rim_angle=deg_to_rad(turn_degrees)
		return
	if event.device==InputEvent.DEVICE_ID_EMULATION:return
	if event is InputEventMouseButton and event.button_index!=MOUSE_BUTTON_LEFT:return
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		turning=false
		if not event.pressed:return
		var pos: Vector2=get_global_transform_with_canvas().affine_inverse()*event.position
		var slot:=grill_focus-grill_page*PAGE
		if _down_at<0 or slot<0 or slot>=PAGE or not grill_rect(slot).has_point(pos):return
		turning=true
		dragged=false
		turn_pivot=grill_rect(slot).get_center()
		turn_origin=pos-turn_pivot
		turn_start=turn_degrees
		if turn_origin.length()>=6.:turn_grip=turn_origin.angle()-deg_to_rad(turn_start)
		if technique!="grill":
			butter_side=0
			_spoon(pos,grill_rect(slot),true)
	elif turning and _down_at>=0 and (event is InputEventMouseMotion or event is InputEventScreenDrag):
		var pos: Vector2=get_global_transform_with_canvas().affine_inverse()*event.position
		if technique!="grill":
			_spoon(pos,grill_rect(grill_focus-grill_page*PAGE),false)
			return
		# Keep the grabbed point under the cursor, regardless of panel scale
		# or burner position. Crossing the center has no defined angle.
		var radial:=pos-turn_pivot
		if radial.length()<6.:
			turn_origin=Vector2.ZERO
			return
		if turn_origin.length()<6.:
			turn_start=turn_degrees
			turn_origin=radial
			turn_grip=turn_origin.angle()-deg_to_rad(turn_start)
			return
		if radial.distance_to(turn_origin)>3.:dragged=true
		if dragged:
			var angle:=turn_start+rad_to_deg(turn_origin.angle_to(radial))
			turn_degrees=wrapf(angle,-180.,180.)
			queue_redraw()

func _flip() -> void:
	if _done or not flip_required or _down_at<0 or flip_button.disabled:return
	if live_grill:pan_action.emit("flip")
	else:record_flip(flips+1)

func record_flip(count:int) -> void:
	flips=count
	_last_check="Flipped once" if flips==1 else "%d flips"%flips
	if not live_grill and flips>1:_last_check+="   ·   −%d%% quality"%((flips-1)*10)
	_check_until=Time.get_ticks_msec()+2200
	queue_redraw()

func _check_sear() -> void:
	var now:=Time.get_ticks_msec()
	if _done or _down_at<0 or now<check_ready or buttons[1].disabled:return
	if live_grill:
		pan_action.emit("check")
		return
	# Practice has an independent heat clock for each burner.
	var ratio:=float(_browning(now))/maxf(1.,float(_game.target))
	var current:=practice_temperature(ratio)
	show_reading(current,ratio>=.5,CHECK_COOLDOWN_MS)

func practice_temperature(ratio:float) -> int:
	var start:=int(_game.get("startTempF",temperature_target if technique=="baste" else 40))
	var rise:=int(_game.get("tempRiseF",2 if technique=="baste" else temperature_target-start))
	return roundi(start+rise*ratio)

func restore_check(wait_ms:int) -> void:
	check_ready=Time.get_ticks_msec()+clampi(wait_ms,0,CHECK_COOLDOWN_MS)
	buttons[1].disabled=wait_ms>0

func show_reading(temperature:int,ready:bool,wait_ms:int) -> void:
	restore_check(wait_ms)
	_last_check="%d°F"%temperature
	if flip_required and not flips:_last_check+="   ·   "+("Ready to flip" if ready else "Not ready to flip")
	else:_last_check+="   ·   Target %d°F"%temperature_target
	_check_until=Time.get_ticks_msec()+CHECK_DURATION_MS
	queue_redraw()

func _process(_delta: float) -> void:
	if _game.get("kind")=="prep":
		guide_age+=_delta
		queue_redraw()
		if guide_age>=GUIDE_END:set_process(false)
		return
	if _down_at < 0:return
	var now:=Time.get_ticks_msec()
	_elapsed = _browning(now)
	if check_ready and now>=check_ready:
		check_ready=0
		buttons[1].disabled=false
	queue_redraw()

func _pick(index: int) -> void:
	if _done:return
	get_tree().call_group("rro_audio","play_effect","ceramic")
	_picks.append(index)
	if _game.kind=="sear":_picks.append_array([roundi(absf(turn_degrees)),flips])
	queue_redraw()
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

# Positions are local to the same board at every display scale. Sample by
# distance so a high polling rate or a pause in the stroke has no advantage.
var stroke:=PackedVector2Array()
var cuts: Array[PackedVector2Array]=[]
const GUIDE_END:=1.8
var guide_age:=0.
var hint:=""

func unpack_point(code: int) -> Vector2:
	return Vector2(code%1024,code>>10)

func _gui_input(event: InputEvent) -> void:
	if not _done and _game.get("kind")=="rack":
		if sorting.handle(event):
			accept_event()
			if sorting.loaded:
				get_tree().call_group("rro_audio","play_effect","ceramic")
				if sorting.next<0:
					_picks.assign(sorting.drops)
					_done=true
					played.emit(_picks.duplicate())
			queue_redraw()
		if event is InputEventMouse:
			mouse_default_cursor_shape=CURSOR_DRAG if sorting.dragging>=0 else (CURSOR_POINTING_HAND if sorting.hit(event.position)>=0 else CURSOR_ARROW)
		return
	if _done or _game.get("kind")!="prep":return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		accept_event()
		if event.pressed:
			stroke.clear()
			stroke.append(event.position)
			hint=""
		elif not stroke.is_empty():
			stroke.append(event.position)
			finish_slice()
	elif event is InputEventMouseMotion and not stroke.is_empty():
		if event.button_mask&MOUSE_BUTTON_MASK_LEFT:
			if stroke[-1].distance_to(event.position)>1:stroke.append(event.position)
		else:stroke.clear()
		accept_event()
	else:return
	queue_redraw()

func finish_slice() -> void:
	var length:=0.
	for i in range(1,stroke.size()):length+=stroke[i-1].distance_to(stroke[i])
	# Ignore an accidental tap. Even a glancing, short or completely missed
	# stroke counts as the cut and is graded against the original server guide.
	if length<2.:
		hint="Hold and drag to slice"
		stroke.clear()
		return
	# Even distances preserve curves at both high and low mouse polling rates.
	var segment:=1
	var traveled:=0.
	for sample in 33:
		var distance:=length*sample/32.
		while segment<stroke.size()-1:
			var step:=stroke[segment-1].distance_to(stroke[segment])
			if traveled+step>=distance:break
			traveled+=step
			segment+=1
		var p:=stroke[segment-1].move_toward(stroke[segment],distance-traveled)
		_picks.append(clampi(roundi(p.y),0,439)*1024+clampi(roundi(p.x),0,959))
	cuts.append(stroke.duplicate())
	stroke.clear()
	get_tree().call_group("rro_audio","play_effect","chop")
	if cuts.size()==_game.ingredients.size():
		_done=true
		set_process(false)
		played.emit(_picks.duplicate())
	else:
		guide_age=0.
		set_process(true)

func prep_center(i: int) -> Vector2:
	return Vector2(480.+(i-(_game.ingredients.size()-1)*.5)*320.,220.)

func _draw_prep() -> void:
	_box(Rect2(4,8,952,441),Color("935f40"),38)
	_box(Rect2(4,2,952,438),Color("e7ae73"),38)
	for i in 8:
		var y:=36+i*51
		_line(Vector2(24,y),Vector2(936,y),Color("713a1919"),2.)
		for j in 4:
			var x:=55+posmod(j*216+i*159,763)
			_line(Vector2(x,y+14),Vector2(x+54+j*5,y+14),Color("fff0be3b"),3.)
	_box(Rect2(20,17,920,406),Color.TRANSPARENT,27,Color("af784b"),3)
	for i in _game.ingredients.size():
		var pos:=prep_center(i)
		var n:=int(_game.ingredients[i])
		var current: bool=i==cuts.size()
		var cut: bool=i<cuts.size()
		var a:=unpack_point(int(_game.sequence[2*i]))
		var b:=unpack_point(int(_game.sequence[2*i+1]))
		var accent:=INK if current else Color("855337")
		if current:
			_disk(pos,139,Color("fff7ce58"))
			draw_arc(pos,139,0,TAU,88,Color("fff3be"),3,true)
		_disk(pos+Vector2(0,-164),21,SEA if cut else accent)
		_text(Rect2(pos.x-21,35,42,42),"✓" if cut else str(i+1),21,PAPER)
		_oval(pos+Vector2(1,44),89,50,Color("68302330"))
		_ingredient(n,pos,1.60,-.1)
		if cut:
			var path: PackedVector2Array=cuts[i]
			draw_polyline(path,Color("5c392a"),9,true)
			draw_polyline(path,Color("f5bd81"),4,true)
		elif current and guide_age<GUIDE_END:
			var fade:=1.-smoothstep(.75,GUIDE_END,guide_age)
			_line(a,b,Color(INK,fade*.72),9)
			draw_dashed_line(a,b,Color(PAPER,fade),4,12,true,true)
			for end in [a,b]:
				_disk(end,13,Color(accent,fade))
				_disk(end,9,Color(Color("bcf876"),fade))
		_box(Rect2(pos.x-98,365,196,43),accent if current else Color("ffebc5"),22)
		_text(Rect2(pos.x-98,365,196,43),INGREDIENTS[n],21,PAPER if current else accent)
	if stroke.size()>1:
		draw_polyline(stroke,INK,8,true)
		draw_polyline(stroke,Color("bcf876"),4,true)
		_disk(stroke[-1],8,PAPER)
	if not hint.is_empty():
		_box(Rect2(211,33,538,46),INK,23)
		_text(Rect2(211,33,538,46),hint,19,PAPER)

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
	if i==int(_game.get("panRack",-1)):return 3
	return i if _game.has("washLoad") else (i + _seed + _phase) % 3

func _ware(kind: int, pos: Vector2, zoom: float, tilt: float, variation: int) -> void:
	if _game.has("washLoad"):variation=0
	draw_set_transform(pos, tilt, Vector2.ONE * zoom)
	match kind:
		3:
			# Keep the handle within the same pick area as a plate.
			var bowl:=Vector2(-14,10)
			var tip:=Vector2(58,-44)
			_line(bowl,tip,INK,18)
			_line(bowl,tip,Color("b5ccce"),12)
			_line(Vector2(34,-26),tip,Color("263444"),16)
			_disk(tip,6,COLORS[3])
			_disk(bowl,53,INK)
			_disk(bowl,49,Color("b5ccce"))
			_disk(bowl,45,Color("404858"))
			draw_arc(bowl,39,3.4,4.6,20,Color("8796a1"),3,true)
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
	for x in [287, 328, 604, 645]:
		_line(Vector2(x, 83), Vector2(x + 21, 103), Color("bce9f2"), 8)
		_line(Vector2(x, 123), Vector2(x + 21, 103), Color("bce9f2"), 8)
	for i in sorting.items.size():
		var source:=sorting.source(i)
		if sorting.drops[i]!=-1:
			_disk(source,28,INK)
			_line(source+Vector2(-11,0),source+Vector2(-3,9),PAPER,5)
			_line(source+Vector2(-3,9),source+Vector2(12,-8),PAPER,5)
		elif sorting.dragging!=i:
			if has_focus() and i==sorting.next:draw_arc(source,78,0,TAU,60,PAPER,3,true)
			_ware(_rack_type(sorting.items[i]),source,1.07,-.13,(_variant+i)%3)
	for i in 3:
		var kind := _rack_type(i)
		var center:=Vector2(163+317*i,327)
		var rect: Rect2=sorting.slots[i]
		var active:=sorting.over==i
		_box(rect,GREEN if active else ICE,28,SEA if active else Color("c7dce4"),4 if active else 2)
		var offset := center - Vector2(0, 19)
		var base: Color = COLORS[kind]
		_box(Rect2(offset - Vector2(116, 44), Vector2(232, 91)), base.darkened(.32), 15, INK, 3)
		for j in 3:
			var position_on_rack:=offset+Vector2((j-1)*71,-20)
			_oval(position_on_rack,30,14,INK)
			draw_arc(position_on_rack,29,0,TAU,36,Color("ffffff80"),2,true)
		var loaded:=0
		for source in sorting.items.size():
			if sorting.drops[source]!=i:continue
			_ware(_rack_type(sorting.items[source]),offset+Vector2((loaded-1)*71,-20),.72,-.15+.15*loaded,(_variant+source)%3)
			loaded+=1
		_box(Rect2(offset + Vector2(-115, 8), Vector2(230, 58)), base, 14, INK, 3)
		_box(Rect2(offset + Vector2(-120, 1), Vector2(240, 15)), base.lightened(.45), 6, INK, 3)
		for j in 11:
			var x := offset.x - 93 + j * 18.6
			_line(Vector2(x, offset.y + 28), Vector2(x, offset.y + 51), base.darkened(.32), 8)
		_text(Rect2(center.x - 125, 391, 250, 39), RACKS[kind], 23)
	if sorting.dragging>=0:
		var held:int=sorting.dragging
		_oval(sorting.point+Vector2(0,38),56,17,Color("103e5d55"))
		_ware(_rack_type(sorting.items[held]),sorting.point,.95,-.08,(_variant+held)%3)

# Active burners are authoritative. Empty slots can preview unclaimed tickets,
# but only starting the food reserves a place. Never estimate another cook's
# remaining heat or show an off-screen cue without a server sensing result.
func sync_grill(kitchen: Dictionary,tasks: Array,worker: String,id: String,tables: Dictionary) -> void:
	if _game.get("kind")!="sear" or not live_grill:return
	var count:=int(kitchen.get("capacity",0))
	var active: Dictionary={}
	var tickets: Dictionary={}
	var queue: Array[Dictionary]=[]
	for ticket in tasks:
		if ticket.get("challengeKind")!="sear":continue
		tickets[ticket.id]=ticket
		if not ticket.get("claimedByCharacterId") and ticket.id!=id:queue.append(ticket)
	for pan in kitchen.get("burners",[]):
		active[int(pan.slot)-1]=pan
		count=maxi(count,int(pan.slot))
	var focus:=-1
	var gap:=-1
	for n in count:
		if active.has(n):
			if active[n].taskId==id:focus=n
		elif gap<0:gap=n
	if id and focus<0 and kitchen.get("available",0)>0:focus=gap
	if focus!=grill_focus and focus>=0:grill_page=floori(float(focus)/PAGE)
	grill_focus=focus
	grill.clear()
	var slots_left:=int(kitchen.get("available",0))
	for n in count:
		var slot: Dictionary={"focus":n==focus}
		if active.has(n):
			var pan: Dictionary=active[n]
			var mine: bool=pan.workerId==worker
			var ticket: Dictionary=tickets.get(pan.taskId,{})
			slot.ticket=ticket if GrillQueue.can_take(kitchen,pan.taskId,worker) else {}
			slot.owner="Yours" if mine else str(pan.workerName)
			slot.menu=ticket.get("context",{})
			slot.phase=ticket.get("phaseIndex",0)
			slot.table=str(tables.get(ticket.get("partyId"),""))
			slot.cue=slot.menu.get("panCue","") if mine else ""
		elif slots_left>0:
			slots_left-=1
			if n!=focus and queue:
				var order: Dictionary=queue.pop_front()
				slot.offer=order
				slot.table=str(tables.get(order.get("partyId"),""))
				slot.menu=order.context
				slot.phase=order.get("phaseIndex",0)
		else:slot.disabled=true
		grill.append(slot)
	arrange_grill()

func next_grill() -> void:
	grill_page=(grill_page+1)%maxi(1,ceili(float(grill.size())/PAGE))
	arrange_grill()

func grill_rect(i: int) -> Rect2:
	if not live_grill:
		var width:=660./maxi(1,grill.size())
		return Rect2(25.+i*width,62,width-8,258)
	var amount:=mini(PAGE,grill.size()-grill_page*PAGE)
	var cols:=4 if amount>6 else 3
	var rows:=3 if amount>8 else 2
	var w:=660./cols
	var h:=376./rows
	return Rect2(25+(i%cols)*w,59+floori(float(i)/cols)*h,w-7,h-7)

func arrange_grill() -> void:
	if grill_page*PAGE>=grill.size():grill_page=0
	grill_next.visible=grill.size()>PAGE
	for i in PAGE:
		var b:=buttons[i+3]
		var idx:=grill_page*PAGE+i
		b.visible=idx<grill.size()
		if not b.visible:continue
		var slot: Dictionary=grill[idx]
		var rect:=grill_rect(i)
		b.position=rect.position
		b.size=rect.size
		b.disabled=not (slot.focus or slot.get("ticket") or slot.get("offer"))
		b.tooltip_text="Inspect this cut" if slot.focus else ("Switch to this food" if slot.get("ticket") else "Open this order")
		if b.disabled:b.tooltip_text=str(slot.get("owner","Free burner"))
	queue_redraw()

func select_food(index: int) -> void:
	var n:=grill_page*PAGE+index
	if n>=grill.size():return
	var slot: Dictionary=grill[n]
	if slot.focus:
		if _done:return
		if _down_at<0:pan_pressed.emit()
		elif not dragged:_check_sear()
	elif slot.get("ticket"):food_selected.emit(slot.ticket)
	elif slot.get("offer"):food_selected.emit(slot.offer)

# Beads of juice form and evaporate as the surface heats up. The
# reference plate uses the same drawing at the guest’s requested finish.
func _juices(center: Vector2,k: float,heat: float) -> void:
	for n in 5:
		var strength:=clampf(1.-absf(heat-.23-.09*n)*5.,0.,1.)
		if strength<=0.:continue
		var p:=center+Vector2(-30.+n*15.,sin(4.*n)*15.-5.)*k
		_disk(p,4.8*k*strength,Color("993812"))
		_disk(p+Vector2(-1,-1)*k,3.2*k*strength,Color("ffdc89"))

func draw_grill_food(center: Vector2,heat: float,k: float,meal: String,tomato: bool,method: String,turn: float,flipped:=false,order:Dictionary={}) -> void:
	var family:=str(order.get("family",""))
	var art:=str(order.get("artId",""))
	if method=="onion":
		Dish.skillet(self,center,k,heat)
		Dish.onions(self,center,.89*k,heat,deg_to_rad(turn))
	elif method=="baste":
		Dish.skillet(self,center,k,heat)
		var finish:=float(order.get("searedLevel",8))/12.
		var marked:bool=order.get("searedMarks","parallel")!="none"
		if not Dish.grill_piece(self,center,k*.75,finish,0.,marked,family,art):
			_draw_cut(center,clampf(finish,0.,1.),Vector2.ONE*k*.55,marked)
		var tint:=Color("fff7ac").lerp(Color("f3911f"),clampf(heat*.74,0.,1.)).lerp(Color("5f2814"),clampf((heat-.92)*1.58,0.,1.))
		for j in 3:
			var y: float=(j-1)*11.
			var width: float=32.+5.*sin(float(j)*PI/2.)
			var visible_sauce:=1. if j<int(turn) else .15
			_line(center+Vector2(-width,y+5)*k,center+Vector2(width,y-5)*k,Color(tint,visible_sauce),6.*k)
		Dish.butter(self,center+Vector2(18.,-27.)*k,k*maxf(.26,.8-heat*.4))
	elif Dish.grill_piece(self,center,k,heat,deg_to_rad(turn),flipped,family,art):
		pass
	elif tomato:
		var r:=57.*k
		_disk(center,r,Color("a33329"))
		_disk(center,r*.92,Color("fb6e48").lerp(Color("613025"),heat))
		for i in 5:
			var ray:=Vector2.from_angle(TAU*i/5+deg_to_rad(turn))
			_disk(center+ray*r*.5,r*.25,Color("e84729"))
			_disk(center+ray*r*.57,r*.09,Color("ffdf91"))
		if not flipped:return
		for i in 3:
			var delta:=Vector2(-r*.38+i*r*.38,0)
			var line:=Vector2(.18,.67)*r
			for angle in [0.,deg_to_rad(turn)]:
				_line(center+(delta-line).rotated(angle),center+(delta+line).rotated(angle),Color(Color("48201c"),clampf(heat*2.,0,1)),5.*k)
	elif family=="Burger" or (meal=="house" and not family):Dish.patty(self,center,k,heat,deg_to_rad(turn),flipped)
	else:
		cut_rotation=deg_to_rad(turn)
		_draw_cut(center,heat,Vector2.ONE*.75*k,flipped)
		cut_rotation=0.
	if method=="grill" and not tomato:_juices(center,k,heat)

func _guide(center: Vector2,radius: float,k: float,gold: Color) -> void:
	var bright:=Color("62f2bd")
	if technique=="baste":
		var dx:=Vector2.RIGHT*radius*.81
		for direction in [-1,1]:
			var p: Vector2=center+dx*direction
			_disk(p,8.,INK)
			_disk(p,5.5,bright if direction!=butter_side else PAPER)
		draw_dashed_line(center-dx,center+dx,PAPER,2.,6.,true,true)
		Dish.spoon(self,center+dx*spoon_x,k,.26)
		return
	var angle:=absf(turn_degrees)
	var onion:=technique=="onion"
	var goal:=180. if onion else 90.
	var shade:=bright if absf(angle-goal)<=(16. if onion else 8.) else gold
	if not onion:
		radius=minf(radius,79.*k)
		var current:=deg_to_rad(turn_degrees)
		draw_arc(center,radius,0.,TAU,80,Color("162330b8"),4.,true)
		for side in [-1,1]:
			var target:=center+Vector2.from_angle(turn_grip+side*PI*.5)*radius
			_disk(target,6.,bright)
		draw_arc(center,radius,turn_grip,turn_grip+current,40,shade,3.,true)
		var grip:=center+Vector2.from_angle(turn_grip+current)*radius
		_disk(grip,7.,INK)
		_disk(grip,5.,PAPER)
		return
	draw_arc(center,radius,PI,TAU,40,Color("1e262b"),7.,true)
	draw_arc(center,radius,PI,PI+deg_to_rad(angle),40,shade,4.,true)
	_disk(center+Vector2.from_angle(PI+deg_to_rad(goal))*radius,7.,bright)
	_disk(center+Vector2.from_angle(PI+deg_to_rad(angle))*radius,5.,PAPER)
	if onion:
		var direction:=Vector2.from_angle(rim_angle)
		Dish.spoon(self,center+direction*radius*.58,k,1. if direction.y>0. else .33)

func _technique_status(style: String,held: bool) -> void:
	var message:=style
	var color:=INK
	if held:
		var degrees:=roundi(absf(turn_degrees))
		match technique:
			"baste":
				message="%d / 3   ·   Sweeps"%degrees
				if degrees==3:color=SEA
				if degrees>3:color=RED
			"onion":
				message="Stirred" if degrees>=164 else "Stir onions"
				if degrees>=164:color=SEA
			_:
				message="1 flip" if flips==1 else "%d flips"%flips if flip_required else "No flip needed"
				if flips==1:color=SEA
				elif flips>1:color=RED
				if crosshatch:
					message="Crosshatched" if crosshatched() else "Turn to the dot"
					color=SEA if crosshatched() else INK
	_text(Rect2(710,210,240,43),message,18,color)

func _draw_sear() -> void:
	var target:=int(_game.target)
	var held:=_down_at>=0
	var tolerance:=int(_game.tolerance)
	var recipe: Dictionary=_game.get("recipe",{})
	var meal: String=recipe.get("id","house")
	var selected_tomato:=Recipe.is_tomato(recipe)
	var rank:=clampi(int(_game.get("senseRank",0)),0,3)
	var remaining:=target-_elapsed
	var cue:=pan_cue
	if not live_grill and held and int(_game.get("senseRoll",100))<SENSE_CHANCE[rank] and remaining>=-tolerance and remaining<=tolerance+SENSE_LEAD_MS[rank]:
		cue="Ready to finish" if remaining<=tolerance else "Almost ready"
	var checked:=held and Time.get_ticks_msec()<_check_until
	var charcoal:=Color("152934")
	var gold:=Color("ffd483")
	_box(Rect2(9,8,687,438),charcoal,28)
	var title:="Shared grill" if live_grill else "Practice grill"
	_text(Rect2(23,12,208,40),title,23,PAPER)
	if recipe.has("artId"):
		var image:=Dish.MenuArtwork.texture(recipe.artId,recipe.modifiers,recipe.temperature)
		if image:draw_texture_rect(image,Rect2(222,10,57,45),false)
		var plate_name:=Recipe.plate_name(recipe)
		_text(Rect2(279,12,212,40),plate_name,14 if plate_name.length()>20 else 17,Color("fff0c2"))
	else:_text(Rect2(230,12,238,40),"%d burners"%grill.size(),17,Color("adc5d2"))
	if grill.size()>PAGE:_text(grill_next.get_rect(),"Next burners   ›",17,gold)
	if grill.is_empty():_text(Rect2(20,85,665,266),"No working burners",24,PAPER)
	for i in mini(PAGE,grill.size()-grill_page*PAGE):
		var index:=grill_page*PAGE+i
		var slot: Dictionary=grill[index]
		var rect:=grill_rect(i)
		var mine: bool=slot.focus
		var cooking: bool=held if mine else slot.has("owner")
		var highlight:=buttons.size()>i+3 and _focus(i+3)
		var edge:=gold if mine else (Color("78d9ce") if highlight else Color("516a76"))
		var center:=rect.get_center()
		var scale_factor:=minf(rect.size.x/207.,rect.size.y/165.)
		_box(rect,Color("3d332f") if cooking else Color("21333c"),17,edge,4 if mine else 2)
		for j in 12:
			var x:=rect.position.x+rect.size.x*(j+1)/13.
			_line(Vector2(x,rect.position.y+36),Vector2(x,rect.end.y-35),Color("6b4d39") if cooking else Color("2e434a"),5)
			_line(Vector2(x-1,rect.position.y+36),Vector2(x-1,rect.end.y-35),Color("a17c61") if cooking else Color("465960"),1.4)
		var tag: String=str(slot.get("table",""))
		var cook: String="Selected" if mine else str(slot.get("owner",""))
		var top:="#%d   %s   %s"%[index+1,tag,cook]
		_text(Rect2(rect.position+Vector2(4,3),Vector2(rect.size.x-8,28)),top,15,edge if mine else PAPER)
		var label: String="Free" if not slot.get("disabled") else "Offline"
		var menu: Dictionary=slot.get("menu",{})
		var code: String=meal if mine else menu.get("menuId","house")
		var tomato:=selected_tomato if mine else Recipe.is_tomato(menu)
		if slot.get("needs_cut") or (not live_grill and slot.get("offer")):
			label="Pick a cut" if mine else "Open order"
		elif cooking or mine or slot.get("offer"):
			var heat:=_elapsed/BROWNING_UNITS if mine else float(slot.get("heat",menu.get("browning",3)/12.)) if cooking else 0.
			heat=clampf(heat,0.,1.5)
			if cooking:
				for n in 4:
					var p:=center+Vector2(-58+n*37,12*sin(n*1.7))*scale_factor
					_disk(p,(13.+sin(Time.get_ticks_msec()/130.+n)*2)*scale_factor,Color("ed95314b"))
			var method: String=technique if mine else "grill"
			if not mine and not tomato and code in ["special","tasting"]:
				method=["grill","baste","onion"][clampi(int(slot.get("phase",0)),0,2)]
			var cut_scale:=minf(scale_factor,(rect.size.y-62.)/166.)
			draw_grill_food(center,heat,cut_scale,code,tomato,method,turn_degrees if mine else float(slot.get("rotation",menu.get("panRotation",0.))),mine and flips%2==1,recipe if mine else menu)
			if mine and (crosshatch or technique in ["baste","onion"]):_guide(center,(rect.size.y-68.)*.5,cut_scale,gold)
			label=Recipe.plate_name(recipe) if mine else menu.get("mealLabel","Patty" if code=="house" else "Grilled tomato" if tomato else "Steak")
			if method=="grill" and not tomato and cooking:
				var cut_data: Dictionary=recipe.get("portion",{}) if mine else menu.get("portion",{})
				if cut_data:label=cut_data.doneness
				# Smoke builds as the surface darkens, without a readiness alarm.
				for j in 3:
					var age:=fposmod(Time.get_ticks_msec()*.0009+j*.34,1.)
					var alpha:=clampf((heat-.42)*1.6,0.,.8)*(1.-age)
					var smoke:=center+Vector2((j-1)*23.+5.*sin(age*6.),-16.-age*34.)*cut_scale
					_disk(smoke,(4.+9.*age)*cut_scale,Color(Color("ffefdb"),alpha))
			if method=="baste":label="Butter baste"
			if method=="onion":label="Onions"
			if slot.get("offer"):label=("Open " if live_grill else "Start ")+label.to_lower()
			if mine and held and (checked or cue):label=_last_check if checked else cue
			if not mine and slot.get("cue"):label=slot.cue
			if slot.get("result"):label=slot.result
			if not live_grill:
				var seconds: float=slot.get("duration",0.)
				_text(Rect2(rect.position.x,330,rect.size.x,34),("About "+Recipe.cook_time(seconds) if seconds else "Tap to add"),17,gold if mine else PAPER)
		_text(Rect2(rect.position.x+3,rect.end.y-32,rect.size.x-6,27),label,15,gold if mine or slot.get("cue") else GREEN)
	if not live_grill:
		_text(Rect2(17,378,670,46),"Other burners keep cooking while you switch." if grill.size()>1 else "Watch the surface and check the food.",17,PAPER)
	_box(Rect2(707,8,245,255),Color("fff3db"),25)
	var style: String=recipe.get("crust","Light sear" if target<1300 else ("Golden crust" if target<1700 else "Deep sear"))
	var aim: String={"grill":"Match this crust","baste":"Match the glaze","onion":"Match the onions"}[technique]
	if recipe.get("portion"):
		aim=recipe.portion.doneness
		style="Match this crust"
	if temperature_target:aim="Target %d°F internal"%temperature_target
	_text(Rect2(709,12,241,39),aim,19,MUTED)
	_plate(Vector2(830,130),78)
	draw_target(Vector2(830,130),.82)
	if technique=="baste":style="Golden butter"
	if technique=="onion":style="Amber onions"
	_technique_status(style,held)
	var sample:=Rect2(711,275,237,60)
	_box(sample,GREEN if checked else ICE,20,SEA if checked else Color.TRANSPARENT)
	var wait:=ceili((check_ready-Time.get_ticks_msec())*.001)
	var caption_check:="Check Temp   ·   %ds"%wait if wait>0 else "Check Temp   ·   F"
	_text(sample,_last_check if checked else caption_check,16,INK)
	if flip_button.visible:
		_box(flip_button.get_rect(),INK,18,SEA if flip_button.has_focus() else Color.TRANSPARENT,3)
		_text(flip_button.get_rect(),"Flip again   ·   −10%" if flips else "Flip",18,PAPER)
	var action:Rect2=buttons[0].get_rect()
	_box(action,gold if held else SEA,24,INK if _focus(0) else Color.TRANSPARENT,3)
	var caption:=action_caption(held)
	if blocked_label:caption=blocked_label
	if _done:caption="Submitted"
	if flip_button.visible:
		_text(action,caption,21,INK if held else PAPER)
		return
	_text(Rect2(712,353,235,45),caption,21,INK if held else PAPER)
	var note: String=cue if held and cue else ("Finish at target" if held else "Click once to start")
	if _done:note="" if live_grill else "Check your score"
	_text(Rect2(712,395,235,36),note,16,INK if held else GREEN)

func draw_target(center:Vector2,k:float) -> void:
	var recipe:Dictionary=_game.get("recipe",{})
	var turn:float={"grill":90. if crosshatch else 0.,"baste":3.,"onion":180.}[technique]
	draw_grill_food(center,float(_game.target)/BROWNING_UNITS,k,recipe.get("id","house"),Recipe.is_tomato(recipe),technique,turn,grill_marks()!="none",recipe)

# Draw the order and the pan from the same recipe. Grill marks widen with
# heat so players can compare the crust even when hues are hard to distinguish.
func _draw_cut(pos: Vector2, heat: float, factor:=Vector2.ONE,plated:=false) -> void:
	var brown := clampf(heat / .48, 0, 1)
	var charred := clampf((heat - .48) / .4, 0, 1)
	var meat := Color("de6960").lerp(Color("e9963b"), brown).lerp(Color("513125"), charred)
	draw_set_transform(pos, -.28 + _variant * .11+cut_rotation,factor)
	var cut := [-102, 5, -95, -37, -62, -65, -20, -69, 52, -57, 91, -34, 103, -4, 91, 41, 66, 57, 32, 59, -16, 47, -59, 60, -88, 49]
	_shape(cut, Color("762e21"))
	_shape([-98, 3, -91, -36, -58, -61, -25, -65, 50, -53, 86, -33, 98, -3, 86, 36, 63, 50, 29, 53, -18, 42, -59, 54, -85, 41], Color("ffcc91").lerp(Color("83452e"), brown * .6 + charred * .4))
	_shape([-91, 1, -80, -31, -52, -53, 3, -55, 61, -41, 89, -10, 81, 28, 61, 40, 23, 47, -22, 34, -56, 46, -78, 31], meat)
	for i in (6 if plated else 0):
		var x := -65 + i * 25
		var border := absf(float(i) - 2.5) * 7
		_line(Vector2(x - 13, -42 + border), Vector2(x + 13, 38 - border), Color(Color("3e2119"), .64 * brown + .36 * charred), 2 + 6 * brown + 8 * charred)
	if plated and (absf(sin(cut_rotation))>.98 or _game.get("kind")!="sear"):
		for i in 4:
			var y: float=-27.+i*17.
			_line(Vector2(-69,y+9),Vector2(68,y-9),Color(Color("3e2119"),.85*brown),2+5*brown)
	for i in 26:
		_disk(Vector2(76 * sin(i * 2.1), 30 * cos(i * 4.4)), 1.8, Color("ffe7b8") if i % 2 else Color("492822"))
	draw_set_transform(Vector2.ZERO)
