extends "res://scripts/service_games.gd"
## The same station controls and receipt format as the tray and dish games.
const BIN_LABELS := ["Food scraps","Cans & bottles","General waste"]
const BIN_PAINT := [Color("268762"), Color("327cac"), Color("585274")]
const WASTE := [["Apple core","Banana peel","Carrot tops"],["Soda can","Glass bottle","Soup can"],["Broken mug","Snack wrapper","Used glove"]]
const PARTS := ["Drive gear","Pump impeller","Mesh filter"]
const REFILLS := ["Soap cartridge","Towel stack","Paper roll"]
const DISPENSERS := ["Hand soap","Paper towels","Toilet paper"]
const STOCK_KEYS:=["soap","towels","paper"]
const AMBER := Color("ffb84d")
const Sorter=preload("res://scripts/drag_sort.gd")
const SOCKET:=Vector2(280,267)
const ALIGN:=-PI*.5
const ZONE:=.25

var _order: Array[int] = []
var _mess := 0
var sorting:=Sorter.new()
var held_part:=-1
var installed:=-1
var pointer:=Vector2.ZERO
var angle:=0.
var rotating:=false
var last_angle:=0.
var cursor_part:=0
var wrong_slot:=-1
var wrong_until:=0.
var stock:Dictionary={}

func restroom_levels(levels:Dictionary) -> void:
	if _kind!="restock" or stock==levels:return
	stock=levels.duplicate()
	queue_redraw()

func quantity(slot:int) -> int:
	var capacity:=maxi(1,int(stock.get("capacity",24)))
	if sorting.drops.has(slot):return capacity
	return clampi(int(stock.get(STOCK_KEYS[_order[slot]],capacity)),0,capacity)

func setup(challenge: Dictionary, phase: int) -> void:
	super.setup(challenge,phase)
	stock={}
	focus_mode=FOCUS_ALL
	held_part=-1
	installed=-1
	rotating=false
	cursor_part=0
	wrong_slot=-1
	var rng := RandomNumberGenerator.new()
	rng.seed = int(challenge.seed) + phase*31
	_order.clear()
	_mess = rng.randi_range(0,2)
	var direction := 1 if rng.randi_range(0,1) else -1
	match _kind:
		"trash","restock":
			instruction = "Drag each item into its bin. Drop when the lid opens." if _kind=="trash" else "Fit each refill into its dispenser."
			sorting.setup(challenge.sequence if challenge.sequence else [challenge.target],65,Rect2(57,157,242,205),302)
			for i in 3:
				var bin := posmod(_mess + direction*(i-_target),3)
				_order.append(bin)
		"maintenance":
			instruction = "Drag the matching part into the socket, then turn its pointer to green."
			angle=ALIGN+direction*rng.randf_range(1.35,2.74)
			for i in 3:
				var part := posmod(_mess + direction*(i-_target),3)
				_order.append(part)

func _gui_input(event: InputEvent) -> void:
	if _done:return
	if _kind in ["trash","restock"]:
		var held:int=sorting.dragging
		if sorting.handle(event):
			accept_event()
			if sorting.loaded:
				if _kind=="restock" and held>=0 and sorting.drops[held]!=sorting.items[held]:
					wrong_slot=sorting.drops[held]
					wrong_until=_time+.5
					sorting.drops[held]=-1
					sorting.next=sorting.drops.find(-1)
					return
				get_tree().call_group("rro_audio","play_effect","bin")
				if sorting.next<0:
					_inputs.assign(sorting.drops)
					_finish()
		if event is InputEventMouse:
			mouse_default_cursor_shape=CURSOR_DRAG if sorting.dragging>=0 else (CURSOR_POINTING_HAND if sorting.hit(event.position)>=0 else CURSOR_ARROW)
	elif _kind=="maintenance":
		if event is InputEventKey:
			if event.pressed and _repair_key(event):accept_event()
			return
		if event is InputEventMouseMotion:
			pointer=event.position
			if not (event.button_mask&MOUSE_BUTTON_MASK_LEFT):
				rotating=false
				held_part=-1
			elif rotating:_rotate_part()
			var hot:=_part_at(pointer)>=0 if installed<0 else pointer.distance_to(SOCKET)<=114
			mouse_default_cursor_shape=CURSOR_DRAG if held_part>=0 or rotating else (CURSOR_POINTING_HAND if hot else CURSOR_ARROW)
		elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
			pointer=event.position
			accept_event()
			if event.pressed:
				if installed<0:
					held_part=_part_at(pointer)
				elif pointer.distance_to(SOCKET)>19 and pointer.distance_to(SOCKET)<=114:
					rotating=true
					last_angle=(pointer-SOCKET).angle()
			elif held_part>=0:
				if pointer.distance_to(SOCKET)<=92:_install(held_part)
				held_part=-1
			elif rotating:
				_rotate_part()
				rotating=false
				_latch()

func _repair_key(event: InputEventKey) -> bool:
	if event.is_action_pressed("ui_accept"):
		if installed<0:_install(cursor_part)
		else:_latch()
		return true
	var n:=int(event.keycode in [KEY_RIGHT,KEY_DOWN])-int(event.keycode in [KEY_LEFT,KEY_UP])
	if n==0:return false
	if installed<0:cursor_part=posmod(cursor_part+n,3)
	else:angle+=deg_to_rad(10.*n)
	return true

func _part_at(pos:Vector2) -> int:
	for i in 3:
		if Rect2(586,15+148*i,364,135).has_point(pos):return i
	return -1

func _install(i:int) -> void:
	installed=i
	get_tree().call_group("rro_audio","play_effect","wrench")

func _rotate_part() -> void:
	if pointer.distance_to(SOCKET)<14:return
	var current:=(pointer-SOCKET).angle()
	angle+=angle_difference(last_angle,current)
	last_angle=current

func _aligned() -> bool:
	return absf(angle_difference(angle,ALIGN))<=ZONE

func _latch() -> void:
	if installed<0 or not _aligned():return
	angle=ALIGN
	get_tree().call_group("rro_audio","play_effect","wrench")
	_inputs.append(installed)
	_finish()

func _item(i:int) -> String:
	return WASTE[_order[sorting.items[i]]][(_variant+i)%3]

func _draw() -> void:
	match _kind:
		"trash":_trash()
		"maintenance":_repair()
		"restock":_restock()

func _refill(item:int,p:Vector2) -> void:
	draw_set_transform(p,0)
	match item:
		0:
			_round(Rect2(-33,-34,66,67),Color("5bbdc1"),10,INK)
			_round(Rect2(-14,-41,28,12),SEA,4,INK)
			_round(Rect2(-25,-18,50,37),PAPER,4)
			_oval(Vector2(-6,4),9,10,SEA)
			_oval(Vector2(7,-6),5,5,SEA)
		1:
			for i in 5:
				_round(Rect2(-61,14-i*10,122,15),PAPER if i%2==0 else ICE,6,INK)
			_round(Rect2(-10,-28,20,59),Color("d68b44"),2)
		2:
			_round(Rect2(-37,-26,74,59),PAPER,12,INK)
			_oval(Vector2(0,-24),38,13,INK)
			_oval(Vector2(0,-24),36,11,PAPER)
			_oval(Vector2(0,-24),13,6,Color("b87b48"))
			_round(Rect2(-14,-10,61,41),ICE,4,INK)
	draw_set_transform(Vector2.ZERO,0)

func _restock() -> void:
	_round(Rect2(0,0,960,460),Color("daedee"),24)
	for i in 3:
		var source:Vector2=sorting.source(i)
		var card:=Rect2(source.x-144,7,288,132)
		var item:int=_order[sorting.items[i]]
		_round(card,PAPER,24,SEA if has_focus() and sorting.next==i else Color.TRANSPARENT,3)
		if sorting.drops[i]!=-1:
			_label("Fitted",card.position.x,80,288,20,SEA)
		elif sorting.dragging!=i:
			_refill(item,source+Vector2(0,-8))
			_label(REFILLS[item],card.position.x,122,288,20)
		var slot:Rect2=sorting.slots[i]
		var center:=slot.get_center()
		var loaded:=sorting.drops.has(i)
		var rim:Color=Color("d7523a") if i==wrong_slot and _time<wrong_until else MINT if sorting.over==i or loaded else INK
		_round(slot,SEA,26,rim,5)
		_round(Rect2(center-Vector2(91,78),Vector2(182,130)),INK,13)
		if loaded:_refill(_order[i],center-Vector2(0,13))
		else:
			draw_arc(center-Vector2(0,13),33,0,TAU,32,Color("8ab1ba"),3,true)
			_label("+",center.x-32,center.y-1,64,36,ICE)
		_round(Rect2(center+Vector2(-63,67),Vector2(126,12)),INK,6)
		if stock:
			var capacity:=maxi(1,int(stock.get("capacity",24)))
			var count:=quantity(i)
			var percent:=float(count)/capacity
			var color:Color=MINT if loaded or percent>.5 else AMBER if count else Color("e56148")
			if count:_round(Rect2(center+Vector2(-61,69),Vector2(122.*percent,8)),color,4)
			_label("%d / %d"%[count,capacity],slot.position.x,435,slot.size.x,18,INK)
		_label(DISPENSERS[_order[i]],slot.position.x,407,slot.size.x,23)
	if sorting.dragging>=0:
		_refill(_order[sorting.items[sorting.dragging]],sorting.point)

func _trash() -> void:
	_round(Rect2(0,0,960,460),Color("ddf1ed"),26)
	_round(Rect2(0,286,960,174),Color("c3dfe0"),26)
	for i in 7:
		draw_line(Vector2(480+(i-3)*117,286),Vector2(480+(i-3)*155,460),Color("b1d4d6"),3)
	for i in sorting.items.size():
		var p:=sorting.source(i)
		var card:=Rect2(p.x-144,7,288,132)
		_round(Rect2(card.position+Vector2(0,5),card.size),SHADOW,24)
		var selected:=has_focus() and sorting.next==i
		_round(card,PAPER,24,SEA if selected else Color.TRANSPARENT,3)
		if sorting.drops[i]!=-1:
			_label(BIN_LABELS[ _order[sorting.drops[i]] ],card.position.x,81,288,20,SEA)
		elif sorting.dragging!=i:
			var item:=_item(i)
			_label(item,card.position.x,123,288,19,INK)
			draw_set_transform(p+Vector2(0,-9+sin(_time*3.2+i)*2),-.14,Vector2.ONE*.86)
			_waste(item)
			draw_set_transform(Vector2.ZERO,0)
	for i in 3:
		var category := _order[i]
		var fill: Color = BIN_PAINT[category]
		var raised:=sorting.over==i
		var x := 178+i*302
		draw_set_transform(Vector2(x,291),0)
		_oval(Vector2(0,136),113,13,SHADOW)
		if raised:
			_round(Rect2(-123,-132,246,282),MINT,35)
		for side in [-1,1]:
			draw_circle(Vector2(side*69,114),23,INK,true,-1,true)
			draw_circle(Vector2(side*69,114),10,Color("96b2be"),true,-1,true)
			draw_circle(Vector2(side*69,114),4,PAPER)
		_poly([-104,-69,104,-69,88,119,-88,119],INK)
		_poly([-99,-65,99,-65,84,114,-84,114],fill)
		_poly([72,-64,99,-64,84,114,59,114],fill.darkened(.16))
		_poly([-92,-61,-79,-61,-68,95,-79,95],fill.lightened(.17))
		_round(Rect2(-104,-77,208,19),INK,8)
		var top := -108 if raised else -83
		_round(Rect2(-41,top-17,82,23),INK,8)
		_round(Rect2(-32,top-10,64,11),fill.lightened(.25),3)
		_round(Rect2(-114,top,228,27),fill.lightened(.18),10,INK,4)
		_round(Rect2(-103,top+6,204,4),GLINT,2)
		draw_circle(Vector2(0,-1),42,PAPER,true,-1,true)
		match category:
			0:
				_poly([-15,21,-23,4,-22,-11,-10,-22,6,-23,24,-29,22,-4,16,12,2,21],fill)
				draw_line(Vector2(-22,27),Vector2(12,-12),fill.darkened(.35),5,true)
				draw_line(Vector2(-5,7),Vector2(-9,-8),PAPER,3,true)
			1:
				for j in 3:
					var arrow := TAU*j/3
					draw_arc(Vector2.ZERO,24,arrow,arrow+1.5,20,fill,7,true)
					var p := Vector2.from_angle(arrow+1.5)*24
					var d := Vector2.from_angle(arrow+1.5)
					draw_colored_polygon(PackedVector2Array([p-11*d,p+11*d,p+14*d.rotated(PI*.5)]),fill)
			2:
				_round(Rect2(-17,-14,34,39),fill,6)
				_round(Rect2(-23,-22,46,6),fill,3)
				_round(Rect2(-9,-28,18,7),fill,3)
				for j in [-8,0,8]:draw_line(Vector2(j,-7),Vector2(j,17),PAPER,3)
		_label(BIN_LABELS[category],-99,88,198,21,PAPER)
		for n in sorting.drops.count(i):draw_circle(Vector2(-16+16*n,102),5,MINT)
		draw_set_transform(Vector2.ZERO,0)
	if sorting.dragging>=0:
		_oval(sorting.point+Vector2(0,33),44,13,SHADOW)
		draw_set_transform(sorting.point,.08)
		_waste(_item(sorting.dragging))
		draw_set_transform(Vector2.ZERO,0)

func _waste(item: String) -> void:
	var green := Color("4c9f4d")
	var brown := Color("824636")
	match item:
		"Apple core":
			draw_line(Vector2(-2,-23),Vector2(4,-48),brown,6,true)
			_oval(Vector2(17,-40),14,7,green)
			_poly([-29,-26,30,-26,15,-12,12,10,27,26,-28,26,-13,11,-13,-12],Color("ffe399"))
			for side in [-1,1]:
				_oval(Vector2(side*13,-26),20,10,Color("eb5442"))
				_oval(Vector2(side*11,27),20,11,RED)
				_oval(Vector2(side*5,1),3,6,brown)
		"Banana peel":
			for side in [-1,1]:
				draw_polyline(PackedVector2Array([Vector2(0,-7),Vector2(side*18,14),Vector2(side*37,19),Vector2(side*46,10)]),AMBER,14,true)
				draw_circle(Vector2(side*46,10),5,brown)
			_poly([-8,-41,7,-41,14,-6,7,33,-4,41,-12,18],Color("ffdc4b"))
			_round(Rect2(-9,-46,16,8),brown,3)
		"Carrot tops":
			for i in range(-2,3):
				var leaf := Vector2(i*16,-38+abs(i)*9)
				draw_line(Vector2(0,17),leaf,green,6,true)
				draw_circle(leaf,11,green,true,-1,true)
				draw_circle(leaf+Vector2(5,8),8,green.lightened(.1))
			_poly([-25,11,25,11,15,37,-14,37],Color("ff8329"))
			_oval(Vector2(0,12),25,7,AMBER)
		"Soda can","Soup can":
			var paint: Color = RED if item=="Soda can" else SEA
			_round(Rect2(-29,-36,58,77),paint,10,INK,3)
			for y in [-34,36]:_oval(Vector2(0,y),29,7,Color("b5c9c8"))
			_oval(Vector2(0,-34),15,4,INK)
			_round(Rect2(-27,-19,54,40),paint.lightened(.2),3)
			_spark(Vector2(0,2),19,PAPER)
			_round(Rect2(-22,-23,5,53),Color("ffffff60"),3)
		"Glass bottle":
			_round(Rect2(-12,-46,24,50),SEA,6,INK)
			_round(Rect2(-25,-19,50,66),SEA,15,INK)
			_round(Rect2(-15,-47,30,9),Color("509a68"),3,INK)
			_round(Rect2(-23,0,46,30),PEACH,4)
			_round(Rect2(-18,-11,6,47),GLINT,3)
		"Broken mug":
			draw_arc(Vector2(20,4),20,-PI*.5,PI*.5,24,INK,10,true)
			_round(Rect2(-33,-24,60,61),PEACH,12,INK,4)
			_oval(Vector2(-3,-22),30,9,INK)
			_poly([-16,-20,7,-20,-5,-3,8,1,-15,29,-3,6,-14,1],PAPER)
			_poly([34,29,49,19,47,35],PEACH)
		"Snack wrapper":
			_poly([-39,-40,38,-40,29,-25,30,25,39,39,-39,39,-28,23,-28,-25],RED)
			_round(Rect2(-29,-23,59,46),AMBER,5)
			_oval(Vector2(0,0),18,13,Color("fff4ad"))
			for y in [-33,32]:draw_line(Vector2(-28,y),Vector2(29,y),PEACH,3)
		"Used glove":
			var blue := Color("3a82bc")
			for i in 4:
				_round(Rect2(-26+i*14,-43+abs(i-1)*5,13,54),blue,7)
			draw_line(Vector2(-35,-4),Vector2(-17,23),blue,16,true)
			_round(Rect2(-26,-8,55,41),blue,15)
			_round(Rect2(-21,25,45,18),blue.darkened(.1),4)
			for i in 5:draw_circle(Vector2(-11+i*6,sin(i*3.)*11+8),5,brown)

func _repair() -> void:
	_tiles()
	var accent: Color = [SEA,Color("4c6397"),Color("987050")][_variant]
	var correct: bool = _done and _inputs[0] == _target
	var lamp: Color = MINT if correct else Color("ff9757")
	# A commercial washer with its lower service hatch removed.
	for x in [88,418]:_round(Rect2(x,382,55,52),INK,8)
	_round(Rect2(51,47,462,371),INK,28)
	_round(Rect2(57,48,450,355),Color("a3beca"),24)
	_round(Rect2(65,50,434,338),Color("dcebf0"),18)
	_round(Rect2(42,30,477,84),INK,21)
	_round(Rect2(47,34,467,74),accent,18)
	_label("DISHWASHER",57,79,221,22,PAPER)
	for x in [300,329,358]:
		draw_circle(Vector2(x,70),8,INK)
		draw_circle(Vector2(x,70),5,lamp if x==300 else ICE)
	_round(Rect2(393,51,93,41),INK,7)
	_label("OK" if correct else "FAULT",393,78,93,17,lamp)
	_round(Rect2(146,124,268,17),INK,8)
	_round(Rect2(149,123,262,10),Color("719aaa"),5)
	_round(Rect2(91,162,378,210),Color("668795"),22,INK,4)
	_round(Rect2(102,174,356,187),INK,18)
	for x in [82,478]:
		for y in [143,383]:
			draw_circle(Vector2(x,y),6,Color("68828a"))
			draw_line(Vector2(x-3,y+3),Vector2(x+3,y-3),PAPER,2)
	for side in [-1,1]:
		for k in 3:
			var p := Vector2(280 + 113*side,225+41*k)
			var conduit := PackedVector2Array([p + Vector2(62*side,-7),p+Vector2(31*side,-7),p+Vector2(15*side,12),p+Vector2(-57*side,12)])
			draw_polyline(conduit,[Color("f29e56"),Color("69bcd7"),Color("91c788")][k],9,true)
			_round(Rect2(p.x+43*side-7,p.y-20,14,26),PAPER,4)
	draw_circle(Vector2(280,267),93,Color("517485"),true,-1,true)
	draw_circle(Vector2(280,267),86,INK,true,-1,true)
	draw_arc(Vector2(280,267),86,0,TAU,72,lamp,3,true)
	var pulse := .5 + .5*sin(_time*4)
	var fitted:=installed>=0
	var hot:=held_part>=0 and pointer.distance_to(SOCKET)<=92
	if hot:draw_arc(SOCKET,88,0,TAU,72,MINT,9,true)
	draw_set_transform(SOCKET,angle-ALIGN if fitted else 0.,Vector2.ONE*1.52)
	_part(_order[installed] if fitted else _mess,not fitted,pulse)
	draw_set_transform(Vector2.ZERO,0)
	if fitted:
		draw_arc(SOCKET,88,ALIGN-ZONE,ALIGN+ZONE,24,MINT,14,true)
		var tip:=Vector2.from_angle(angle)
		var pointer_color:Color=MINT if _aligned() else AMBER
		draw_line(SOCKET+tip*52,SOCKET+tip*91,INK,15,true)
		draw_line(SOCKET+tip*52,SOCKET+tip*91,pointer_color,8,true)
		draw_circle(SOCKET+tip*83,10,PAPER,true,-1,true)
		draw_circle(SOCKET+tip*83,6,INK)
	_round(Rect2(104,378,352,37),INK,9)
	var status:="Fit the matching part"
	if fitted:status="Release to lock" if _aligned() else "Turn the pointer into green"
	if _done:status="Washer ready" if correct else "Wrong replacement"
	_label(status,104,403,352,18,PAPER)
	for i in 3:
		var selected:=i==installed or i==held_part
		var hover:=installed<0 and (_part_at(pointer)==i or (has_focus() and cursor_part==i))
		var highlight: Color=SEA if hover or selected else Color("b4d7de")
		if _done and selected and not correct:highlight=RED
		var y := 15+i*148
		_round(Rect2(586,y+5,364,135),SHADOW,26)
		_round(Rect2(586,y,364,135),ICE if hover or selected else PAPER,26,highlight,3)
		draw_set_transform(Vector2(656,y+67),0)
		_part(_order[i],selected,0.0)
		draw_set_transform(Vector2.ZERO,0)
		_label(PARTS[_order[i]],710,y+75,222,22)
	if held_part>=0:
		draw_set_transform(pointer,0,Vector2.ONE*(1.52 if hot else 1.24))
		_part(_order[held_part],false,0.)
		draw_set_transform(Vector2.ZERO,0)

func _part(kind: int, socket: bool, pulse: float) -> void:
	var color: Color = [AMBER,Color("70ccd5"),Color("c090cf")][kind]
	var edge: Color = PEACH.lerp(PAPER,pulse) if socket else INK
	var base: Color = INK if socket else color
	match kind:
		0:
			var points := PackedVector2Array()
			for j in 8:
				for k in 4:
					var tooth := TAU*(j*.125+k*.03125)
					points.append(Vector2.from_angle(tooth)*(46 if k in [1,2] else 35))
			draw_colored_polygon(points,base)
			points.append(points[0])
			draw_polyline(points,edge,3,true)
			draw_circle(Vector2.ZERO,22,edge,true,-1,true)
			draw_circle(Vector2.ZERO,15,base,true,-1,true)
		1:
			for j in 3:
				var rot := j*TAU/3
				var blade := PackedVector2Array()
				for p in [Vector2(0,-5),Vector2(21,-29),Vector2(39,-28),Vector2(47,-17),Vector2(43,-5),Vector2(17,7),Vector2(0,5)]:
					blade.append(p.rotated(rot))
				draw_colored_polygon(blade,base)
				blade.append(blade[0])
				draw_polyline(blade,edge,3,true)
			draw_circle(Vector2.ZERO,15,edge,true,-1,true)
			draw_circle(Vector2.ZERO,9,base,true,-1,true)
		2:
			_round(Rect2(-31,-42,62,84),base,8,edge,3)
			for j in 6:
				draw_line(Vector2(-19,-25+j*10),Vector2(19,-25+j*10),edge,3,true)
			for x in [-10,0,10]:
				draw_line(Vector2(x,-26),Vector2(x,26),edge,2,true)
			for y in [-44,33]:_round(Rect2(-35,y,70,11),edge,4)
