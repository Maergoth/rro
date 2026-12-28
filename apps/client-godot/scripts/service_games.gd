extends Control
## The station records player actions only. The server owns each target,
## sequence, timing window and final score.
signal played(inputs: Array)

const UI = preload("res://scripts/atlas_ui.gd")
const INK := Color("103e5d")
const PAPER := Color("fbfeff")
const MINT := Color("beef69")
const SEA := Color("007c84")
const ICE := Color("e5f4f5")
const PEACH := Color("ffd892")
const RED := Color("b43f37")
const GLINT := Color("ffffffbc")
const SHADOW := Color("103e5d24")
const DRINKS := ["Orange fizz","Berry cooler","Lime soda","Plain soda","Sunset cocktail"]
const JUICES := [Color("ff982f"),Color("e9466d"),Color("7bc838"),Color("49c1e9"),Color("ff8544")]
const MENUS := [
	["Coffee","Juice","Pancakes","Eggs","Berries"],
	["Burger","Fries","Cola","Salad","Pizza"],
	["Cake","Coffee","Berries","Juice","Cookie"]]
const FULL_MS := 2500.0

var instruction := ""
var buttons: Array[Button] = []
var _kind := ""
var _counter: Array=[]
var _variant := 0
var _sequence: Array[int] = []
var _target := 0
var _tolerance := 0
var _started := 0
var _press_at := -1
var _pour_ms := 0
var _mix: Dictionary={}
var _pour_part:=0
var _bottle:=-1
var _total:=0
var _base_ml:=0
var _done := false
var _inputs: Array = []
var _effects: Array[Dictionary] = []
var _time := 0.0
var _font := UI.font(740)
var _display := UI.font(800, true)

func setup(challenge: Dictionary, phase: int) -> void:
	for b in buttons:
		remove_child(b)
		b.queue_free()
	buttons.clear()
	_inputs.clear()
	_effects.clear()
	_sequence.clear()
	_kind = challenge.kind
	_variant = int(challenge.variant)
	_target = int(challenge.target)
	_tolerance = int(challenge.tolerance)
	for i in challenge.sequence:_sequence.append(int(i))
	_started = Time.get_ticks_msec()
	_press_at = -1
	_pour_ms = 0
	_mix=challenge.get("mix",{})
	_bottle=-1
	_base_ml=0
	_time = 0.0
	_done = false
	size = Vector2(960,460)
	clip_contents = true
	match _kind:
		"pour":
			if _mix.is_empty():
				instruction = "Hold to pour. Release when the drink reaches the green band."
				var pour := _button(Rect2(603,316,314,92), "Hold to pour")
				pour.button_down.connect(_start_pour)
				pour.button_up.connect(_end_pour)
			else:
				_pour_part=int(challenge.recipe.phase)
				_total=int(challenge.recipe.ml)
				for i in _pour_part:_base_ml+=int(_mix.parts[i].ml)
				var needed: Dictionary=_mix.parts[_pour_part]
				instruction="Hold the %s bottle to add %d ml. Release in the green band."%[needed.label,needed.ml]
				var count: int=_mix.slots.size()
				if count==1:instruction="Hold the soda tap. Release in the green band at %d ml."%needed.ml
				for slot in _mix.slots.size():
					var ingredient: Dictionary=_mix.parts[int(_mix.slots[slot])]
					var bounds:=Rect2(578,267,361,161) if count==1 else Rect2(570+(3-count)*64+slot*128,248,120,201)
					var b:=_button(bounds,ingredient.label)
					b.button_down.connect(_start_pour.bind(slot))
					b.button_up.connect(_end_pour.bind(slot))
		"tray":
			instruction = "Tap the food and drinks in the order shown, from left to right."
			_counter=MENUS[_variant]
			if challenge.get("recipe"):
				var recipe: Dictionary=challenge.recipe
				instruction=recipe.name+"   ·   Load the heavy plate first, then the side. Add the drink last."
				var lineup:=["Steak","Steak strips","Steak trio",recipe.side,recipe.drink]
				_counter=[]
				for i in 5:_counter.append(lineup[posmod(i-phase-int(challenge.seed),5)])
			for i in 5:
				var pick := _button(Rect2(19 + i * 186,246,176,195), _counter[i])
				pick.pressed.connect(_tap.bind(i))
	set_process(true)
	queue_redraw()

func _button(bounds: Rect2, title: String) -> Button:
	var b := Button.new()
	b.name = title
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.focus_mode = FOCUS_ALL
	for state in ["normal","hover","pressed","focus","disabled"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	b.focus_entered.connect(queue_redraw)
	b.focus_exited.connect(queue_redraw)
	b.mouse_entered.connect(queue_redraw)
	b.mouse_exited.connect(queue_redraw)
	UI.place(self,b,bounds)
	buttons.append(b)
	return b

func _start_pour(slot: int=-1) -> void:
	if _done or _press_at >= 0:return
	_bottle=slot
	get_tree().call_group("rro_audio","play_effect","soda_pour" if _mix.is_empty() or _mix.slots.size()==1 else "bottle_pour")
	_press_at = Time.get_ticks_msec()
	queue_redraw()

func _notification(what:int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_EXIT_TREE] and _kind=="pour" and _press_at>=0:
		get_tree().call_group("rro_audio","end_pour")
		_press_at=-1
		_pour_ms=0
		_bottle=-1
		queue_redraw()

func _end_pour(slot: int=-1) -> void:
	if _done or _press_at < 0 or slot!=_bottle:return
	get_tree().call_group("rro_audio","end_pour")
	get_tree().call_group("rro_audio","play_effect","glass")
	_pour_ms = clampi(Time.get_ticks_msec() - _press_at, 0, 5000)
	if not _mix.is_empty():_inputs.append(_bottle)
	_inputs.append(_pour_ms)
	_finish()

func _tap(index: int) -> void:
	if _done:return
	get_tree().call_group("rro_audio","play_effect","ceramic")
	var step := _inputs.size()
	var correct := _sequence[step] == index
	var p := Vector2(107 + index * 186,323)
	_effects.append({"p":p, "time":_time, "ok":correct, "step":step, "item":index})
	_inputs.append(index)
	if _inputs.size() == _sequence.size():_finish()
	else:queue_redraw()

func _finish() -> void:
	_done = true
	_effects.clear()
	for b in buttons:b.disabled = true
	set_process(false)
	queue_redraw()
	played.emit(_inputs.duplicate())

func _process(_delta: float) -> void:
	if _done or _kind.is_empty():return
	var now := Time.get_ticks_msec()
	_time = (now - _started) * .001
	if _press_at >= 0:
		_pour_ms = now - _press_at
		if _pour_ms >= 5000:
			_end_pour(_bottle)
			return
	while not _effects.is_empty() and _time - float(_effects.front().time) > .44:
		_effects.pop_front()
	queue_redraw()

func _draw() -> void:
	match _kind:
		"pour":_draw_pour()
		"tray":_draw_tray()
	for burst in _effects:
		var f := clampf((_time - float(burst.time)) / .44,.09,1.0)
		for j in 12:
			var p: Vector2 = burst.p + Vector2.from_angle(j * TAU / 12) * (23 + f * (30 + j % 3 * 10))
			if burst.ok:_spark(p, (1-f) * 9, PAPER if j%2 else MINT)
			else:draw_circle(p,(1-f) * 5,RED)
		if _kind == "tray" and f < .62:
			var travel := f / .62
			var from: Vector2 = burst.p
			var to := Vector2(250 + int(burst.step)*230,100)
			var lift := Vector2.UP * sin(travel * PI)*70
			_meal(_counter[burst.item],from.lerp(to,travel)+lift,1.04)

func _round(rect: Rect2, fill: Color, radius: int, edge := Color.TRANSPARENT, thickness := 2) -> void:
	draw_style_box(UI.box(fill,edge,radius,thickness),rect)

func _label(text: String, x: float, baseline: float, span: float, pt: int, color := INK, title := false) -> void:
	draw_string(_display if title else _font, Vector2(x,baseline),text,HORIZONTAL_ALIGNMENT_CENTER,span,pt,color)

func _oval(center: Vector2, rx: float, ry: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 44:points.append(center + Vector2.from_angle(i * TAU / 44) * Vector2(rx,ry))
	draw_colored_polygon(points,color)

func _poly(coords: Array, color: Color) -> void:
	var points := PackedVector2Array()
	for i in range(0,coords.size(),2):points.append(Vector2(coords[i],coords[i+1]))
	draw_colored_polygon(points,color)

func _spark(p: Vector2, r: float, shade: Color) -> void:
	# The last animation frame collapses all eight points to one pixel.
	if r<.5:return
	var points := PackedVector2Array()
	for i in 8:points.append(p + Vector2.from_angle(i * PI / 4) * (r if i % 2 == 0 else r * .27))
	draw_colored_polygon(points,shade)

func _tiles() -> void:
	_round(Rect2(0,0,960,460), PAPER, 26)
	_round(Rect2(0,0,560,460), Color("a1dbdd"), 26)
	for i in 8:
		for j in 6:
			var shade := Color("b9e8e4") if (i+j)%3 else Color("c6efea")
			_round(Rect2(8+i*68,8+j*75,66,73),shade,12)

func _slice(p: Vector2, tint: Color) -> void:
	draw_circle(p,41,tint.darkened(.12),true,-1,true)
	draw_circle(p,37,PAPER,true,-1,true)
	for i in 8:
		var start := i*PI/4
		draw_arc(p,18,start+.06,start+.73,10,tint,28,true)
	draw_circle(p,6,PAPER)

func _garnish(variant: int) -> void:
	match variant:
		1:
			for i in 3:
				var p:=Vector2(366+i*20,112+(i%2)*16)
				draw_circle(p,17,INK,true,-1,true)
				draw_circle(p,14,Color("cb375c") if i!=1 else Color("654377"),true,-1,true)
				draw_circle(p-Vector2(5,6),4,GLINT)
			_poly([378,100,355,93,347,80,365,85],SEA)
			_poly([380,100,390,79,406,75,399,92],SEA)
		3:
			var straw:=PackedVector2Array([Vector2(335,193),Vector2(390,74),Vector2(436,60)])
			draw_polyline(straw,INK,14,true)
			draw_polyline(straw,Color("e65950"),9,true)
			for i in 5:draw_line(Vector2(351+i*7,155-i*15),Vector2(358+i*7,159-i*15),PAPER,5,true)
		4:
			draw_line(Vector2(357,134),Vector2(439,75),INK,4,true)
			for i in 2:
				var p:=Vector2(393+i*22,108-i*16)
				draw_circle(p,16,INK,true,-1,true)
				draw_circle(p,13,Color("d1244c"),true,-1,true)
				draw_circle(p-Vector2(5,5),4,GLINT)
		_:
			_slice(Vector2(397,127),JUICES[variant])

func _coupe(level: float,stream: Color,running: bool) -> void:
	var surface:=300.-176.*level
	_oval(Vector2(280,375),78,13,INK)
	_oval(Vector2(280,373),73,10,ICE)
	_round(Rect2(269,280,22,94),ICE,10,INK,4)
	_poly([128,111,432,111,324,307,236,307],INK)
	_poly([137,116,423,116,320,300,240,300],ICE)
	if running:
		_round(Rect2(270,95,20,surface-88),stream,7)
		_round(Rect2(273,97,4,surface-96),GLINT,2)
	if level>.001:
		var poured:=_base_ml+_pour_ms/float(_mix.parts[int(_mix.slots[_bottle]) if _bottle>=0 else _pour_part].msPerMl)
		var red:=clampf((poured-135.)/15.,0.,1.)
		var gold:=clampf((poured-45.)/90.,0.,1.)
		for i in 20:
			var t:=i/20.
			var h:=(300.-surface)*t
			var h2:=(300.-surface)*(t+.05)
			var r:=38+h*.56
			var r2:=38+h2*.56
			var tone:=Color("db8b2d").lerp(Color("ffcb45"),gold).lerp(Color("c71850"),red*(1.-t*t))
			_poly([280-r,300-h,280+r,300-h,280+r2,300.-h2-.2,280-r2,300.-h2-.2],tone)
		var radius:=38+(300-surface)*.56
		draw_line(Vector2(280-radius,surface),Vector2(280+radius,surface),Color("ffe79e"),6,true)
		for j in 10:
			var t:=fposmod(j*.116+_time*.39,1.)
			draw_circle(Vector2(280+sin(j*4.15)*(26+86*level*t),296.-(296.-surface)*t),2.6,GLINT)
	draw_line(Vector2(168,145),Vector2(227,249),GLINT,9,true)
	_round(Rect2(123,107,314,13),PAPER,6,INK,3)
	_garnish(4)

func _target_band(goal: float,band: float,on_mark: bool) -> void:
	_round(Rect2(125,goal-band,310,band*2),Color("8ffa8470") if not on_mark else Color("affd65c0"),12,SEA,2)
	draw_dashed_line(Vector2(136,goal),Vector2(425,goal),INK,3,9,true,true)
	_poly([105,goal-12,124,goal,105,goal+12],INK)
	_poly([455,goal-12,436,goal,455,goal+12],INK)

func _draw_pour() -> void:
	_tiles()
	var tint: Color = JUICES[_variant]
	var stream:=tint
	var unit:=5.0
	var capacity:=FULL_MS/unit
	var right:=true
	if not _mix.is_empty():
		var index:=int(_mix.slots[_bottle]) if _bottle>=0 else _pour_part
		right=index==_pour_part
		var source: Dictionary=_mix.parts[index]
		unit=float(source.msPerMl)
		stream=Color(source.color)
		capacity=_total*(1.28 if _mix.parts.size()==1 else 1.12)
		tint=tint.lerp(stream,clampf(_pour_ms/unit/maxf(1,_base_ml+_pour_ms/unit),0,1)*.42)
	var running := _press_at >= 0 and not _done
	var level := clampf((_base_ml+_pour_ms/unit)/capacity,0.0,1.0)
	var on_mark := right and absi(_pour_ms - _target) <= _tolerance
	var over := _pour_ms > _target + _tolerance
	# Tiled soda fountain, drip tray, polished steel dispenser.
	_round(Rect2(10,346,540,105),Color("deb080"),16)
	_round(Rect2(93,357,374,63),INK,26)
	_round(Rect2(96,355,368,56),Color("678c9b"),24)
	for i in 19:
		_round(Rect2(115+i*18,365,9,33),INK,5)
	_round(Rect2(141,-9,278,78),INK,27)
	_round(Rect2(149,-9,262,70),stream,23)
	_round(Rect2(166,13,228,7), GLINT,4)
	_round(Rect2(232,60,96,24),Color("557482"),8,INK)
	_round(Rect2(253,78,54,20),ICE,6,INK)
	_round(Rect2(263,81,7,12),PAPER,2)
	var target_unit:=unit if _mix.is_empty() else float(_mix.parts[_pour_part].msPerMl)
	if _variant==4:
		_coupe(level,stream,running)
		_target_band(300.-176.*(_base_ml+_target/target_unit)/capacity,maxf(3.,176.*_tolerance/(target_unit*capacity)),on_mark)
		_draw_bar(roundi(_pour_ms/unit),right,on_mark,over)
		return
	var surface := 368 - level * 246
	_poly([161,116,399,116,366,379,194,379],INK)
	_poly([166,120,394,120,361,374,199,374],Color("d8f5f6"))
	if running:
		_round(Rect2(267,95,26,surface - 88),stream,8)
		_round(Rect2(270,99,5,surface - 98),GLINT,3)
		for i in 8:
			var v := fposmod(_time * 3 + i*.13,1.0)
			draw_circle(Vector2(288,surface) + Vector2((-1 if i%2 else 1) * v*38,-sin(v*PI)*34),4,tint)
	if level > .003:
		var radius := 78 + level * 32
		var liquid := PackedVector2Array([Vector2(202,368)])
		for i in 33:
			var u := i/32.0
			var wave := sin(u*8+_time*16)*minf(3,level*200) if running else 0.0
			liquid.append(Vector2(280+radius*(u*2-1),surface+wave))
		liquid.append(Vector2(358,368))
		draw_colored_polygon(liquid,tint)
		draw_polyline(liquid.slice(1,34),tint.lightened(.32),7,true)
		for i in 34:
			var life := fposmod(_time*(.42+i%4*.1)+i*.127,1.0)
			var yy := 361-life*(361-surface)
			var xx := 280 + sin(i*8.+life*.27)*(66+(360-yy)*.11)
			draw_circle(Vector2(xx,yy),1.5+(i%4),Color("ffffff88"))
	if level >= 1.0:
		for i in [0,1,2,3]:
			_round(Rect2(169+i*67,116,18,40+19*(i%3)),tint,9)
	if _variant in [1,3]:
		for i in 5:
			var ice_y:=maxf(surface+12.,281.) if level<.15 else surface+22.
			draw_set_transform(Vector2(229+(i%3)*46+floori(i/3.)*21,minf(347.,ice_y+floori(i/3.)*32.)),.38+sin(i*2.)*.48)
			_round(Rect2(-16,-16,32,32),Color("dffaff88"),7,Color("ffffffaa"),2)
		draw_set_transform(Vector2.ZERO,0)
	draw_line(Vector2(182,137),Vector2(207,340),GLINT,9,true)
	draw_line(Vector2(375,139),Vector2(369,192),GLINT,5,true)
	_round(Rect2(157,110,246,13),PAPER,6,INK,3)
	_garnish(_variant)
	var goal := 368 - 246*(_base_ml+_target/target_unit)/capacity
	var band := maxf(4,246*_tolerance/(target_unit*capacity))
	_target_band(goal,band,on_mark)
	if not _mix.is_empty():
		_draw_bar(roundi(_pour_ms/unit),right,on_mark,over)
		return
	draw_set_transform(Vector2(760,70),0,Vector2(.73,.73))
	_slice(Vector2.ZERO,tint)
	draw_set_transform(Vector2.ZERO,0)
	_label(DRINKS[_variant],570,156,380,34,INK,true)
	_label("%d ml" % roundi(_pour_ms/5.0),570,230,380,56,RED if over else SEA)
	_label("Aim for %d ml" % roundi(_target/5.0),570,270,380,22)
	var pressed := running or buttons[0].is_hovered() or buttons[0].has_focus()
	var fill := Color("ffc5ad") if over else MINT if on_mark else INK if pressed else SEA
	var caption := "Poured" if _done else "Too much!" if over else "Release now!" if on_mark else "Keep pouring" if running else "Hold to pour"
	_round(Rect2(603,323,314,92),SHADOW,46)
	_round(Rect2(603,316,314,92),fill,46)
	_label(caption,603,371,314,25,INK if over or on_mark else PAPER)

func _draw_bar(ml: int,right: bool,on_mark: bool,over: bool) -> void:
	var count: int=_mix.parts.size()
	if count==1:
		_label("SODA FOUNTAIN",579,57,359,17,SEA)
		_label(DRINKS[_variant],579,110,359,36,INK,true)
		_label("%d ml"%ml,579,190,359,58,RED if over else SEA)
		_label("Target   ·   %d ml"%_total,579,226,359,22)
		var held:=_press_at>=0
		var selected:=buttons[0].is_hovered() or buttons[0].has_focus()
		var tone:=Color("ffc5ad") if over else MINT if on_mark else INK if held or selected else SEA
		_round(Rect2(578,275,361,161),SHADOW,32)
		_round(Rect2(578,267,361,161),tone,32)
		for i in 5:draw_circle(Vector2(724+(i%3)*29+floori(i/3.)*17,298+floori(i/3.)*24),7+(i%3),GLINT)
		var action:="Poured" if _done else "Too much!" if over else "Release!" if on_mark else "Keep pouring" if held else "Hold soda tap"
		_label(action,578,382,361,29,INK if over or on_mark else PAPER)
		return
	_label(DRINKS[_variant]+"   ·   %d ml"%_total,563,39,390,25 if _variant==4 else 27,INK,true)
	for i in count:
		var part: Dictionary=_mix.parts[i]
		var y:=55+i*38+(3-count)*18
		_round(Rect2(578,y,361,35),INK if i==_pour_part else ICE,12)
		draw_circle(Vector2(599,y+17),9,Color(part.color),true,-1,true)
		draw_string(_font,Vector2(618,y+24),part.label,HORIZONTAL_ALIGNMENT_LEFT,149,18,PAPER if i==_pour_part else INK)
		_label("%d ml"%part.ml,790,y+24,96,18,PAPER if i==_pour_part else INK)
		_label("✓" if i<_pour_part else "←" if i==_pour_part else "",886,y+24,39,20,MINT if i==_pour_part else SEA)
	var state:="Hold a bottle"
	if _bottle>=0:
		state="Wrong bottle" if not right else "Over target" if over else "Release!" if on_mark else "Pouring"
		if _done and right:state="Poured"
	_round(Rect2(578,180,361,56),Color("ffdfce") if not right or over else MINT if on_mark else ICE,19)
	_label("%s    ·    %d ml"%[state,ml],579,217,359,22,RED if not right or over else INK)
	for slot in count:
		var b:=buttons[slot]
		var part: Dictionary=_mix.parts[int(_mix.slots[slot])]
		var active:=slot==_bottle
		var tint:=Color(part.color)
		var x:=630+(3-count)*64+slot*128
		var lift:=5 if active else -4 if b.is_hovered() or b.has_focus() else 0
		_round(Rect2(x-60,248,120,201),tint.lightened(.81),22,INK if active else SEA if lift else Color.TRANSPARENT,3)
		_oval(Vector2(x,392),36,8,SHADOW)
		_round(Rect2(x-15,274+lift,30,54),ICE,6,INK,3)
		_round(Rect2(x-20,262+lift,40,20),tint,6,INK,3)
		_round(Rect2(x-31,302+lift,62,88),PAPER,17,INK,3)
		_round(Rect2(x-26,313+lift,52,72),tint,14)
		_round(Rect2(x-21,309+lift,7,67),GLINT,4)
		_round(Rect2(x-28,328+lift,56,38),PAPER,3)
		draw_set_transform(Vector2(x,347+lift),0,Vector2(.34,.34))
		_slice(Vector2.ZERO,tint)
		draw_set_transform(Vector2.ZERO,0)
		_label(part.label,x-58,428,116,18,INK)

func _draw_tray() -> void:
	_round(Rect2(0,0,960,460), Color("efd6b3"),26)
	for row in 5:
		var y := 38 + row*96
		draw_line(Vector2(0,y),Vector2(960,y),Color("d9b994"),3)
		for j in 8:
			var x := 44 + 121*j + 23*sin(row+2*j)
			draw_line(Vector2(x-24,y+24),Vector2(x+22,y+24),Color("f7e2c9"),4,true)
	# Raised metal tray with a rubber mat and two handles.
	_round(Rect2(70,65,820,111),INK,28)
	_round(Rect2(82,78,796,85),Color("efd6b3"),19)
	_round(Rect2(113,18,734,215),SHADOW,52)
	_round(Rect2(113,10,734,215),Color("97bbc2"),52,INK,4)
	_round(Rect2(125,20,710,190),Color("245769"),44,PAPER,3)
	for step in _sequence.size():
		var i := _sequence[step]
		var x := 250 + step*230
		var active := step == _inputs.size()
		var served := step < _inputs.size()
		var right: bool = served and _inputs[step] == i
		var edge := MINT if active or right else Color("ffb7a4") if served else Color("7a9da7")
		_round(Rect2(x-91,38,182,154),Color("ecf7f4") if active else INK,27,edge,3)
		draw_circle(Vector2(x-67,63),16,edge,true,-1,true)
		if right:
			draw_polyline(PackedVector2Array([Vector2(x-74,63),Vector2(x-69,68),Vector2(x-61,57)]),INK,3,true)
		else:_label("×" if served else str(step + 1),x-83,70,32,18,INK)
		var item: String = _counter[i]
		var moving := served and _effects.any(func(e: Dictionary) -> bool:return e.step == step and _time - float(e.time) < .27)
		if not moving:
			var placed: String = _counter[_inputs[step]] if served else item
			_meal(placed,Vector2(x,100),.96 if served else .8)
		var missed := served and not right
		_label("Wanted " + item if missed else item,x-86,175,172,17 if missed else 20,INK if active else PAPER)
		if step < 2:
			var arrow := Vector2(x+115,114)
			draw_polyline(PackedVector2Array([arrow-Vector2(5,10),arrow+Vector2(5,0),arrow+Vector2(-5,10)]),PAPER,4,true)
	for i in 5:
		var b := buttons[i]
		var x := 107 + i*186
		var hot := not _done and (b.is_hovered() or b.has_focus())
		var lift := 5 if hot else 0
		_round(Rect2(x-88,252,176,195),SHADOW,28)
		_round(Rect2(x-88,246-lift,176,195),PAPER,28,SEA if hot else Color("e7ccac"),3)
		var p := Vector2(x,325-lift)
		_oval(p+Vector2(0,6),73,62,Color("c1dadd"))
		_oval(p,73,62,ICE)
		_oval(p,63,53,PAPER)
		var item: String = _counter[i]
		_meal(item,p,1.16 if hot else 1.06)
		_label(item,x-87,420-lift,174,22)

func _meal(item: String, center: Vector2, scale_factor: float) -> void:
	draw_set_transform(center,0,Vector2.ONE * scale_factor)
	_oval(Vector2(1,37),45,8,SHADOW)
	var cocoa := Color("693e2e")
	var crust := Color("dd853e")
	var tomato := Color("e45445")
	var leaf := Color("78b950")
	match item:
		"Steak","Steak strips","Steak trio":
			var strips:=item=="Steak strips"
			for i in (1 if item=="Steak" else 3):
				var p:=Vector2.ZERO if item=="Steak" else (Vector2(21*i-21,3-i*3) if strips else Vector2.from_angle(TAU*i/3.-PI*.5)*25.)
				var radius:=Vector2(44,29) if item=="Steak" else (Vector2(13,29) if strips else Vector2(20,16))
				_round(Rect2(p-radius,2*radius),Color("db7748"),18,Color("7d3c20"),3)
				for j in [-1,0,1]:
					var y: float=j*radius.y*.43
					draw_line(p+Vector2(-radius.x*.58,y+3),p+Vector2(radius.x*.58,y-3),Color("873c1e"),4,true)
		"Coffee":
			_oval(Vector2(0,31),53,14,Color("a8d6da"))
			draw_arc(Vector2(33,5),17,-PI*.5,PI*.5,22,INK,11,true)
			draw_arc(Vector2(33,5),17,-PI*.5,PI*.5,22,PAPER,6,true)
			_round(Rect2(-36,-18,72,53),PAPER,23,INK,3)
			_oval(Vector2(0,-15),36,13,INK)
			_oval(Vector2(0,-15),33,10,cocoa)
			_oval(Vector2(-7,-16),10,4,PEACH)
			_oval(Vector2(6,-16),10,4,PEACH)
			_poly([-16,-16, 0,-9, 16,-16],PEACH)
			for i in [-1,1]:
				var x: float = i*10
				draw_polyline(PackedVector2Array([Vector2(x,-31),Vector2(x+4,-38),Vector2(x,-45)]), SEA, 3,true)
		"Juice","Cola","Orange fizz","Berry cooler","Lime soda","Plain soda","Sunset cocktail":
			var fill := Color("ffaa28") if item=="Juice" else cocoa
			if item in DRINKS:fill=JUICES[DRINKS.find(item)]
			_poly([-31,-37,31,-37,23,41,-23,41],INK)
			_poly([-28,-34,28,-34,20,38,-20,38],ICE)
			_poly([-26,-24,26,-24,19,35,-19,35],fill)
			draw_line(Vector2(-18,-16),Vector2(-14,24),GLINT,4,true)
			draw_line(Vector2(5,-25),Vector2(13,-48),tomato,5,true)
			draw_line(Vector2(13,-48),Vector2(31,-48),tomato,5,true)
			for i in 5:draw_circle(Vector2(5+sin(i*7)*9,i*11-17),2.7,GLINT)
			if item=="Juice":
				draw_circle(Vector2(-24,-30),15,Color("ff8d1a"))
				draw_circle(Vector2(-24,-30),12,PEACH)
				for i in 6:draw_line(Vector2(-24,-30),Vector2(-24,-30)+Vector2.from_angle(i*TAU/6)*12,PAPER)
		"Pancakes":
			for i in 3:
				_oval(Vector2(0,23-i*15),48,18,crust)
				_oval(Vector2(0,18-i*15),47,18,PEACH)
			_oval(Vector2(0,-14),34,13,Color("be6228"))
			_round(Rect2(-16,-11,9,29),Color("be6228"),4)
			_poly([-15,-19,3,-25,19,-16,1,-8],Color("fff79c"))
		"Eggs":
			_round(Rect2(-44,-35,88,73),crust,20,cocoa,3)
			_round(Rect2(-38,-30,76,61),PEACH,17)
			for offset in [Vector2(-10,7),Vector2(13,-7)]:
				draw_circle(offset,22,PAPER,true,-1,true)
				draw_circle(offset,12,Color("ffa72e"),true,-1,true)
				draw_circle(offset+Vector2(-4,-4),4,GLINT)
		"Berries","Salad","Caprese","Red relish","Olive salad":
			var fruit := item=="Berries"
			for i in 13:
				var p := Vector2(sin(i*4)*34,cos(i*4)*12-13)
				var color := (tomato if i%3 else Color("6452a3")) if fruit else (leaf if i%3 else SEA)
				if item=="Caprese":color=[tomato,PAPER,leaf][i%3]
				if item=="Red relish":color=[tomato,Color("ac6982"),Color("42313b")][i%3]
				if item=="Olive salad":color=[Color("3a3646"),PAPER,leaf][i%3]
				draw_circle(p,13,color,true,-1,true)
				draw_circle(p+Vector2(-4,-4),4,color.lightened(.3))
			if item=="Salad":
				for i in 3:draw_circle(Vector2(-25+23*i,-12+sin(i)*4),8,tomato)
			_poly([-48,-4,48,-4,36,26,18,39,-18,39,-36,26],INK)
			_poly([-45,-1,45,-1,33,24,17,35,-17,35,-33,24],PAPER)
			_round(Rect2(-42,4,84,8),Color("6ec4c2"),4)
		"Burger":
			_round(Rect2(-48,16,96,24),crust,12,cocoa)
			_round(Rect2(-49,4,98,21),cocoa,10)
			_poly([-48,6,-24,19,-4,8,21,14,47,6,44,-3,-44,-3],Color("ffda40"))
			_round(Rect2(-48,-9,96,12),tomato,6)
			for i in 7:draw_circle(Vector2(-42+i*14,-9+sin(i*3.8)*3),10,leaf)
			_round(Rect2(-46,-42,92,32),Color("f8b457"),16,crust)
			for i in 7:_oval(Vector2(-30+10*i,-26+sin(i*4)*6),3,1.5,PAPER)
		"Fries":
			for i in 9:
				var p := Vector2((i-4)*10,-31 + sin(i*4)*13)
				draw_line(p,Vector2(p.x*.68,12),crust,11,true)
				draw_line(p,Vector2(p.x*.68,12),PEACH,7,true)
			_poly([-44,-11,44,-11,32,41,-32,41],RED)
			_poly([-40,-9,40,-9,29,37,-29,37],tomato)
			_spark(Vector2(0,14),17,PEACH)
		"Pizza":
			_poly([-43,-28,43,-28,-11,45],crust)
			_poly([-39,-26,39,-26,-11,39],Color("ffce58"))
			_round(Rect2(-47,-37,94,16),crust,8)
			for p in [Vector2(-20,-13),Vector2(12,-12),Vector2(-8,12)]:
				draw_circle(p,9,tomato,true,-1,true)
				draw_circle(p-Vector2(2,2),2.5,Color("ffb093"))
		"Cake":
			_round(Rect2(-43,-18,86,55),Color("f4aaa1"),6,cocoa)
			_round(Rect2(-41,3,82,10),PAPER,3)
			_poly([-43,-17,9,-38,43,-17],PAPER)
			for i in 8:draw_circle(Vector2(-36+i*10,-16),7,PAPER)
			draw_circle(Vector2(1,-32),11,tomato,true,-1,true)
			draw_circle(Vector2(-2,-36),3,GLINT)
		"Cookie":
			draw_circle(Vector2(0,0),44,crust,true,-1,true)
			draw_circle(Vector2(-1,-3),41,PEACH,true,-1,true)
			for i in 12:
				var p := Vector2.from_angle(i*2.4) * (i%4 * 8 + 9)
				draw_circle(p,4+i%3,cocoa,true,-1,true)
	draw_set_transform(Vector2.ZERO,0)
