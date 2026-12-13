extends "res://scripts/kitchen_games.gd"
## The pass shows every active course. The lower work surface handles the
## ticket selected by the player. Drop positions are scored by the server.
var orders: Array=[]
var current_id:=""
var source:=-1
var cursor:=Vector2.ZERO
var drops:={}
var slide:=0
var ticket: Dictionary
var rail:=0
var food: Array=[]
var tray:=false
const PassStatus=preload("res://scripts/pass_status.gd")
var clock_offset:=0
var draw_at:=0

func setup(challenge: Dictionary,phase: int) -> void:
	_game=challenge
	_phase=phase
	ticket=challenge.recipe
	food=challenge.parts
	tray=challenge.kind=="tray"
	size=Vector2(960,460)
	clip_contents=true
	var name_on_plate:=Recipe.plate_name(ticket)
	var part: String="plate" if food[0].kind=="plate" else str(food[0].label).to_lower()
	instruction=name_on_plate+"   ·   Drag the "+part+" to the marked "+("seat." if tray and phase==2 else "spot.")
	if food.size()>1:instruction=name_on_plate+"   ·   Drag each "+part+" to its numbered spot."
	if food[0].kind=="tray":instruction="Balance the loaded tray by dragging it onto the center mark."
	mouse_default_cursor_shape=CURSOR_POINTING_HAND
	queue_redraw()

func set_orders(rows: Array,id: String,server_time: int) -> void:
	var focus:=current_id!=id or orders.is_empty()
	orders=rows
	current_id=id
	clock_offset=server_time-Time.get_ticks_msec()
	set_process(not orders.is_empty())
	var index:=orders.find_custom(func(row):return row.taskId==id)
	if focus and index>=0 and (index<slide or index>=slide+4):slide=maxi(0,index-2)
	slide=clampi(slide,0,maxi(0,orders.size()-4))
	queue_redraw()

func _process(_delta: float) -> void:
	if Time.get_ticks_msec()<draw_at:return
	draw_at=Time.get_ticks_msec()+250
	queue_redraw()

func _get_tooltip(at_position: Vector2) -> String:
	if at_position.y>=55 or at_position.x<9 or at_position.x>=896:return ""
	var i:=slide+floori((at_position.x-9)/222.)
	return PassStatus.detail(orders[i],clock_offset+Time.get_ticks_msec()) if i<orders.size() else ""

func source_at(i: int) -> Vector2:
	return Vector2(155,237 if food.size()==1 else 151+184*i)

func _gui_input(event: InputEvent) -> void:
	if _done:return
	if event is InputEventMouseMotion and source>=0:
		cursor=event.position
		queue_redraw()
		accept_event()
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			slide=clampi(slide+(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1),0,maxi(0,orders.size()-4))
			queue_redraw()
			accept_event()
			return
		if event.button_index!=MOUSE_BUTTON_LEFT:return
		cursor=event.position
		if event.pressed:
			for i in food.size():
				if not drops.has(i) and cursor.distance_to(source_at(i))<95:source=i
		elif source>=0:
			if cursor.x>330 and cursor.x<960 and cursor.y>=55 and cursor.y<440:
				drops[source]=cursor.round()
				get_tree().call_group("rro_audio","play_effect","ceramic")
			source=-1
			if drops.size()==food.size():
				for i in food.size():_picks.append(int(drops[i].y)*1024+int(drops[i].x))
				_done=true
				played.emit(_picks.duplicate())
		accept_event()
		queue_redraw()

func _main(p: Vector2,k: float) -> void:
	if ticket.id=="house":
		Dish.burger(self,p,k*.91)
	elif Recipe.is_tomato(ticket):
		draw_grill_food(p,.48,.89*k,"tasting",true,"grill",90.)
	else:
		_draw_cut(p,.55,Vector2(.72,.69)*k,true)
		if ticket.id=="tasting":Dish.butter(self,p+Vector2(-12,-4)*k,.57*k)

func _side(p: Vector2,k: float) -> void:
	if ticket.id=="special":Dish.butter(self,p,1.19*k)
	elif ticket.id=="tasting":Dish.onions(self,p,.64*k,1.24,0.)
	else:_ingredient(0,p,.64*k)

func _plate_food(p: Vector2,k: float,stage: int) -> void:
	_plate(p,125*k)
	var steps:=int(ticket.get("steps",3))
	if stage>0:_main(p+Vector2(0,0 if steps==1 else -40)*k,k)
	if stage>1 and steps>=2:_side(p+Vector2(-45,55)*k,k)
	if stage>2 and steps>=3:_ingredient(int(ticket.garnish[-1]),p+Vector2(45,25)*k,.56*k)

func _part(item: Dictionary,p: Vector2,k: float) -> void:
	match item.kind:
		"main":_main(p,k)
		"side":_side(p,k*1.25)
		"garnish":_ingredient(int(ticket.garnish[-1]),p,.66*k)
		"plate":_plate_food(p,k,3)
		"drink":
			_disk(p,42*k,PAPER)
			var drink_color: String={"Orange fizz":"f69d39","Lime soda":"aece3d","Plain soda":"87cfe2","Sunset cocktail":"e54a34"}.get(ticket.drink,"dc4978")
			_disk(p,36*k,Color(drink_color))
			if ticket.drink=="Sunset cocktail":_disk(p+Vector2(4,4)*k,29*k,Color("ffad41"))
			for v in [Vector2(-12,-11),Vector2(6,13),Vector2(14,-8)]:_disk(p+v*k,9*k,Color("ffffff88"))
			_line(p,p+Vector2(23,-52)*k,INK,5)
		"tray":
			_oval(p,118*k,87*k,INK)
			if ticket.quantity==2:
				for direction in [-1,1]:_plate_food(p+Vector2(51*direction,0)*k,.38*k,3)
			else:_plate_food(p,.56*k,3)

func _draw() -> void:
	if not ticket:return
	_box(Rect2(0,0,960,456),Color("e4f1f4"),24)
	_box(Rect2(0,0,960,55),INK,18)
	if orders.is_empty():
		var course:="Practice order"
		if ticket.get("courses")==2:course+="    ·    Course %d"%ticket.course
		var plate:=Recipe.plate_name(ticket)
		if not Recipe.is_tomato(ticket):plate+="    /    "+ticket.side
		_text(Rect2(22,4,916,46),course+"    ·    "+plate,19,PAPER)
	else:
		for i in mini(4,orders.size()-slide):
			var order: Dictionary=orders[slide+i]
			var active: bool=order.taskId==current_id
			var x:=9+222*i
			_box(Rect2(x,4,216,47),Color("bff078") if active else Color("24607a"),14)
			var now:=clock_offset+Time.get_ticks_msec()
			var condition:=PassStatus.condition(order,now)
			var status_color:=Color("c3f6f5") if condition=="Hot" else Color("ffda96")
			_text(Rect2(x,5,216,23),"%s · %s"%[PassStatus.table_name(order),PassStatus.action(order)],15 if order.get("recook",false) else 16,INK if active else PAPER)
			_text(Rect2(x,26,216,22),"%d/%d · %s · %s"%[order.readyCount,order.quantity,PassStatus.age(order,now),condition],15,INK if active else status_color,false)
		_text(Rect2(896,5,59,45),str(orders.size())+" ↕" if orders.size()>4 else "",15,PAPER)
	_box(Rect2(318,64,632,382),Color("deb386") if tray and _phase==2 else Color("acc8cc"),26)
	if tray and _phase!=2:
		_box(Rect2(344,76,588,312),Color("193a51"),74)
		_box(Rect2(356,87,564,290),Color("31586c"),66,Color("6b94a9"),3)
	if not tray or _phase==1 and food[0].kind!="tray":
		for i in int(ticket.quantity):
			_plate_food(Vector2(650 if ticket.quantity==1 else 505+290*i,225 if not tray else 252),1. if not tray else .89,3 if tray else _phase)
	for i in food.size():
		var p:=source_at(i)
		var target:=unpack_point(int(_game.sequence[i]))
		var scale_factor:=.56 if food[i].kind=="plate" else .85 if food[i].kind=="tray" else 1.
		_box(Rect2(p.x-132,p.y-80,264,171),PAPER,26)
		if drops.has(i):
			_text(Rect2(p.x-117,p.y-50,234,96),"Placed",20,SEA)
			_part(food[i],drops[i],.89 if food[i].kind=="plate" else 1.)
		else:
			if source!=i:_part(food[i],p-Vector2(0,13),scale_factor)
			var active: bool=source==i
			_disk(target,54,Color("91f6d184") if active else Color("ffffff83"))
			draw_arc(target,54,0,TAU,64,SEA,4,true)
			_disk(target,18,INK)
			_text(Rect2(target.x-18,target.y-18,36,36),str(i+1) if food.size()>1 else "+",22,PAPER)
		var label: String=Recipe.plate_name(ticket) if food[i].kind=="plate" else food[i].label
		_text(Rect2(p.x-131,p.y+53,262,36),("%d   ·   "%(i+1) if food.size()>1 else "")+label,16,INK)
	var focus: String=["Load tray","Balance" if food[0].kind=="tray" else "Add drink","Serve the table"][_phase] if tray else ["Main","Side","Garnish"][_phase]
	if not tray and Recipe.is_tomato(ticket):focus="Starter" if ticket.get("course")==1 else "Grilled tomato"
	_text(Rect2(344,390,578,50),focus,21,INK)
	if source>=0:_part(food[source],cursor,.74)
