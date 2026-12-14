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
var balance:Dictionary={}
var hub:Vector2
var grab:=Vector2.ZERO
var carry:Button
var blocked:=""
var load_action:="Serve"
var load_table:=""
var load_seats:Array=[]
const PassStatus=preload("res://scripts/pass_status.gd")
const SidePlate=preload("res://scripts/side_plate.gd")
var clock_offset:=0
var draw_at:=0

func setup(challenge: Dictionary,phase: int) -> void:
	if is_instance_valid(carry):carry.queue_free()
	_picks.clear()
	drops.clear()
	_done=false
	source=-1
	blocked=""
	_game=challenge
	_phase=phase
	ticket=challenge.recipe
	food=challenge.parts
	tray=challenge.kind=="tray"
	balance=challenge.get("balance",{})
	size=Vector2(960,460)
	clip_contents=true
	var name_on_plate:=Recipe.plate_name(ticket)
	var part: String="plate" if food[0].kind=="plate" else str(food[0].label).to_lower()
	if not tray:
		instruction="Drag the "+part+" onto the "+("plates from left to right." if food.size()>1 else "plate.")
	elif balance:
		hub=Vector2(balance.center[0],balance.center[1])
		instruction="Drag items onto the tray. Move them until the weight dot turns green." if food.size()>1 else "Drag the plate to the center. Adjust it until the weight dot turns green."
		carry=UI.button(self,Rect2(751,371,178,54),"Serve",_serve,21)
		carry.tooltip_text="Lift the tray and take it to "+load_table+"." if load_table else "Lift the balanced tray."
		_update_carry()
	elif food[0].kind=="tray":instruction="Balance the loaded tray by dragging it onto the center mark."
	elif food.size()>1:instruction=name_on_plate+"   ·   Drag each "+part+" to its numbered spot."
	else:instruction=name_on_plate+"   ·   Drag the "+part+" to the marked "+("seat." if phase==2 else "spot.")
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
	if balance:return Vector2(79,_load_card(i).get_center().y)
	if not tray:return Vector2(159 if food.size()==1 else 85+148*i,347)
	return Vector2(155,237 if food.size()==1 else 151+184*i)

func _gui_input(event: InputEvent) -> void:
	if _done:return
	if event is InputEventMouseMotion and source>=0:
		cursor=event.position+grab
		queue_redraw()
		accept_event()
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			slide=clampi(slide+(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1),0,maxi(0,orders.size()-4))
			queue_redraw()
			accept_event()
			return
		if event.button_index!=MOUSE_BUTTON_LEFT:return
		if balance:
			_move_load(event)
			accept_event()
			queue_redraw()
			return
		cursor=event.position
		if event.pressed:
			for i in food.size():
				if drops.has(i):continue
				if not tray:
					if _ingredient_card(i).has_point(cursor):source=i
				elif cursor.distance_to(source_at(i))<95:source=i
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

# Center-of-gravity preview. Only the final coordinates are sent to the server.
func _load_card(i:int) -> Rect2:
	var step:=minf(174.,342./food.size())
	return Rect2(11,270.+(i-food.size()*.5)*step,328,step-7)

func _candidate() -> Vector2:
	if cursor.distance_to(hub)>balance.radius:return cursor
	return (hub+(cursor-hub).limit_length(balance.radius-balance.radii[source])).round()

func _collision(p:Vector2) -> bool:
	for i in drops:
		if i!=source and p.distance_to(drops[i])<balance.radii[i]+balance.radii[source]-1:return true
	return false

func _move_load(event:InputEventMouseButton) -> void:
	blocked=""
	if event.pressed:
		cursor=event.position
		grab=Vector2.ZERO
		for i in food.size():
			if drops.has(i) and cursor.distance_to(drops[i])<=balance.radii[i]:
				source=i
				grab=drops[i]-cursor
				break
			if _load_card(i).has_point(cursor):
				source=i
				break
	elif source>=0:
		cursor=event.position+grab
		if event.position.x<=339:drops.erase(source)
		elif cursor.distance_to(hub)>balance.radius:blocked="Stay on the tray"
		elif _collision(_candidate()):blocked="Give it room"
		else:
			drops[source]=_candidate()
			get_tree().call_group("rro_audio","play_effect","ceramic")
		source=-1
		grab=Vector2.ZERO
	_update_carry()

func _weight_center(items:Dictionary) -> Vector2:
	var sum:=Vector2.ZERO
	var mass:=0.
	for i in items:
		sum+=items[i]*balance.weights[i]
		mass+=balance.weights[i]
	return sum/mass if mass else hub

func _level(items:Dictionary) -> int:
	return roundi(100.*(1.-_weight_center(items).distance_to(hub)/balance.radius))

func _update_carry() -> void:
	carry.disabled=_done or source>=0 or drops.size()!=food.size()
	var tone:Color=RED if not carry.disabled and _level(drops)<90 else SEA
	UI.skin(carry,tone,tone,tone.lightened(.09),24)
	carry.add_theme_stylebox_override("disabled",UI.box(Color("e0ecf0"),Color.TRANSPARENT,24))
	carry.text="Loaded" if _done else load_action

func _serve() -> void:
	if _done or source>=0 or drops.size()!=food.size():return
	for i in food.size():_picks.append(int(drops[i].y)*1024+int(drops[i].x))
	_done=true
	_update_carry()
	played.emit(_picks.duplicate())

func _tray_board() -> void:
	var items:=drops.duplicate()
	var over:bool=source>=0 and cursor.distance_to(hub)<=balance.radius
	var conflict:bool=over and _collision(_candidate())
	if source>=0:
		if over:items[source]=_candidate()
		else:items.erase(source)
	var weight:=_weight_center(items)
	var pull:=weight-hub
	var pct:=_level(items)
	var level:=pct>=90
	var complete:=items.size()==food.size()
	var tone:=Color("7df7ae") if level else Color("ffae55") if not complete else Color("ff8051")
	var guidance:Color=SEA if level else RED
	_text(Rect2(11,60,328,35),("%s    ·    %d / %d loaded"%[load_table if load_table else "On the pass",items.size(),food.size()]),18,INK)
	for i in food.size():
		var r:=_load_card(i)
		var p:=source_at(i)
		var loaded:=items.has(i) and source!=i
		_box(r,GREEN if loaded else PAPER,21,SEA if source==i else Color.TRANSPARENT,3)
		if loaded:
			_disk(p,25,SEA)
			_line(p+Vector2(-11,0),p+Vector2(-3,8),PAPER,5)
			_line(p+Vector2(-3,8),p+Vector2(12,-9),PAPER,5)
		elif source!=i:
			_part(food[i],p,.36 if food.size()==3 and food[i].kind=="plate" else .46 if food[i].kind=="plate" else .87)
		var label:String=Recipe.plate_name(ticket) if food[i].kind=="plate" else food[i].label
		if label.length()>22:
			var caption:=Rect2(130,p.y-42,205,31)
			var pt:=clampi(floori(200.0/_bold.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x*16.),11,16)
			_text(caption,label,pt,INK)
		else:_text(Rect2(134,p.y-39,200,27),label,16,INK)
		var side:String=food[i].get("side",ticket.side)
		_text(Rect2(129,p.y-13,214,26),side if food[i].kind=="plate" and side else "Glass" if food[i].kind=="drink" else "Small plate",15,MUTED,false)
		if i<load_seats.size():
			_box(Rect2(143,p.y+14,87,26),INK,12)
			_text(Rect2(143,p.y+14,87,26),"Seat %d"%int(load_seats[i]),15,PAPER)
		else:_text(Rect2(142,p.y+14,89,25),"Weight",15,MUTED,false)
		for dot in 5:
			_disk(Vector2(238+16*dot,p.y+27),5.5,SEA if dot<balance.weights[i] else Color("c4dce5"))
	# The lower rim follows the shifting load, while the hit geometry stays fixed.
	var radius:float=balance.radius
	_disk(hub+Vector2(0,9)+pull.limit_length(90.)*.14,radius,Color("10344a"))
	_disk(hub,radius,Color("527a8b"))
	_disk(hub,radius-5,Color("274b61"))
	draw_arc(hub,radius-14,0,TAU,96,Color("6f93a3"),2,true)
	if balance.dirty>0:
		for n in mini(12,ceili(balance.dirty*.12)):
			var stain:=hub+Vector2.from_angle(n*2.4)*(88+n%3*29)
			_disk(stain,4+n%4,Color("d5a66977"))
			_disk(stain+Vector2(-6,6),2.5,Color("d5a66990"))
	for i in items:
		_part(food[i],items[i],balance.radii[i]/(125. if food[i].kind=="plate" else 42.))
	if conflict:draw_arc(items[source],balance.radii[source],0,TAU,64,RED,4,true)
	if source>=0 and not over:_part(food[source],cursor,balance.radii[source]/(125. if food[source].kind=="plate" else 42.))
	# Outlined ring stays visible on white china, dark trays and any recipe.
	var settled:=complete and level and source<0
	if not settled:
		for edge in [INK,Color("74f1c3")]:
			draw_arc(hub,balance.safe,0,TAU,48,edge,5 if edge==INK else 2,true)
	if not items.is_empty() and not settled:
		_line(hub,weight,INK,5)
		_line(hub,weight,tone,2)
		_disk(weight,11,INK)
		_disk(weight,8,tone)
		_disk(weight-Vector2(2,2),2.5,PAPER)
	_box(Rect2(732,65,216,380),PAPER,22)
	_text(Rect2(732,72,216,35),"Balance",20,INK)
	var dial:=Vector2(840,175)
	_disk(dial,64,INK)
	draw_arc(dial,53,0,TAU,60,Color("4b7184"),2,true)
	for axis in [Vector2.RIGHT,Vector2.DOWN]:_line(dial-56*axis,dial+56*axis,Color("436679"),2)
	_disk(dial,18,Color("1b756f"))
	draw_arc(dial,18,0,TAU,48,Color("73e7ad"),2,true)
	if not items.is_empty():
		var dot:=dial+pull.limit_length(51)
		_disk(dot,9,tone)
		_disk(dot-Vector2(2,2),3,PAPER)
	var advice:="Add a plate"
	if not items.is_empty():
		advice="Ready to carry" if complete else "Add the rest"
		if not level:advice=("Shift left" if pull.x>0 else "Shift right") if absf(pull.x)>absf(pull.y) else ("Shift up" if pull.y>0 else "Shift down")
	if blocked or conflict:advice="Give it room" if conflict else blocked
	_text(Rect2(732,242,216,38),"Empty" if items.is_empty() else "%d%%"%pct,23,INK if items.is_empty() else guidance)
	_text(Rect2(732,281,216,28),advice,18,RED if conflict or blocked else INK)
	var warning:bool=not level and complete
	_text(Rect2(732,315,216,26),"Spill risk" if warning else "Safe at 90% or more",16,RED if warning else MUTED)
	if balance.dirty>0 and warning:_text(Rect2(732,338,216,26),"Dirt raises spill risk",15,RED,false)

func _illustration(id:String,modifiers:Array,temperature:String,p:Vector2,width:float,mode:="plate") -> bool:
	var image:=Dish.MenuArtwork.texture(id,modifiers,temperature,mode)
	if not image:return false
	var extent:=Vector2(width,width*.8)
	draw_texture_rect(image,Rect2(p-extent*.5,extent),false)
	return true

func _main(p: Vector2,k: float,complete:=false) -> void:
	if ticket.has("artId") and not ticket.has("burger"):
		var modifiers:Array=ticket.get("modifiers",[]) if complete or tray or not ticket.layout.finish else []
		if _illustration(ticket.artId,modifiers,ticket.get("temperature",""),p,(187 if ticket.side else 236)*k):return
	if ticket.get("extra"):
		SidePlate.serving(self,ticket.extra,p,2.1*k)
	elif Recipe.is_tomato(ticket):
		SidePlate.serving(self,"tomato",p,2.1*k)
	elif ticket.has("burger") or (ticket.id=="house" and not ticket.has("layout")):
		var burger:Dictionary=ticket.get("burger",{"id":"house","modifiers":["no-tomato"] if ticket.get("omitTomato",false) else []})
		Dish.burger(self,p,k,burger,"complete" if complete or tray else "base")
	else:
		_draw_cut(p,.55,Vector2(.72,.69)*k,true)
		if not ticket.has("layout"):
			Dish.butter(self,p+Vector2(-12,-4)*k,.57*k)
			if ticket.id=="tasting":Dish.onions(self,p+Vector2(12,2)*k,.41*k,1.24,0.)

func _side(p: Vector2,k: float) -> void:
	var second:bool=ticket.has("secondSide") and ticket.side==ticket.secondSide
	var side:Dictionary=ticket.get("secondSideArt" if second else "sideArt",{})
	if side.is_empty() and ticket.side=="Fries":side={"id":"fries","modifiers":[]}
	if side and _illustration(side.id,side.modifiers,"",p,107*k,"side"):return
	# Legacy in-flight tickets still describe the former accompaniments.
	match ticket.side:
		"Herb butter":Dish.butter(self,p,1.19*k)
		"Caramelized onion":Dish.onions(self,p,.64*k,1.24,0.)
		"Tomato":_ingredient(0,p,.64*k)
		_:SidePlate.serving(self,ticket.side,p,1.19*k)

func _finish_piece(p: Vector2,k: float) -> void:
	if ticket.get("modifiers",[]) and not ticket.has("burger"):
		if _illustration(ticket.artId,ticket.modifiers,ticket.get("temperature",""),p,187*k,"toppings"):return
	match ticket.get("layout",{}).get("finish",""):
		"Herb butter":Dish.butter(self,p,.78*k)
		"Caramelized onion":Dish.onions(self,p,.57*k,1.24,0.)
		"Tomato":
			if ticket.has("burger"):Dish.burger(self,p,k,ticket.burger,"finish")
			elif not tray:_ingredient(0,p,.39*k)
		_:_ingredient(int(ticket.garnish[-1]),p,.56*k)

func _offset(part:String) -> Vector2:
	var xy:Array=ticket.layout[part]
	return Vector2(xy[0],xy[1])

func _plate_food(p: Vector2,k: float,stage: int) -> void:
	# The illustrated entrees have their own crockery. Leave the empty plate
	# visible before placing the entree and under the layered open burger.
	if stage==0 or ticket.has("burger") or not ticket.has("artId"):_plate(p,125*k)
	if ticket.has("layout"):
		# One recipe drives the reference picture, the working dish and the tray.
		if stage>0:_main(p+_offset("main")*k,k,stage>2)
		if stage>1 and ticket.side:_side(p+_offset("side")*k,k)
		if stage>2 and ticket.layout.finish and not ticket.has("burger") and not ticket.get("modifiers",[]):_finish_piece(p+_offset("garnish")*k,k)
		return
	var steps:=int(ticket.get("steps",3))
	var with_side:bool=not ticket.get("extra") and not Recipe.is_tomato(ticket) and not str(ticket.get("side","")).is_empty()
	if stage>0:_main(p+Vector2(0,-40 if with_side else 0)*k,k)
	# The single-step burger arrives at the pass with its chosen side.
	if with_side and (stage>1 or steps==1):_side(p+Vector2(-45,55)*k,k)
	if stage>2 and steps>=3 and not ticket.get("extra"):_ingredient(int(ticket.garnish[-1]),p+Vector2(45,25)*k,.56*k)

func _part(item: Dictionary,p: Vector2,k: float) -> void:
	match item.kind:
		"main":_main(p,k)
		"side":
			var shared:=ticket
			ticket=ticket.merged({"side":item.label},true)
			_side(p,k)
			ticket=shared
		"garnish":_finish_piece(p,k)
		"plate":
			var common:=ticket
			if item.has("side"):ticket=ticket.merged({"side":item.side},true)
			_plate_food(p,k,3)
			ticket=common
		"drink":
			var drink:Dictionary=ticket.get("drinkArt",{})
			if drink and _illustration(drink.id,drink.modifiers,drink.temperature,p,134*k):return
			_disk(p,42*k,PAPER)
			var drink_color: String={"Orange fizz":"f69d39","Lime soda":"aece3d","Plain soda":"87cfe2","Sunset cocktail":"e54a34"}.get(ticket.drink,"dc4978")
			_disk(p,36*k,Color(drink_color))
			if ticket.drink=="Sunset cocktail":_disk(p+Vector2(4,4)*k,29*k,Color("ffad41"))
			for v in [Vector2(-12,-11),Vector2(6,13),Vector2(14,-8)]:_disk(p+v*k,9*k,Color("ffffff88"))
			_line(p,p+Vector2(23,-52)*k,INK,5)
		"tray":
			_oval(p,118*k,87*k,INK)
			if ticket.quantity==2:
				for i in 2:_paired_plate(p+Vector2(51*(2*i-1),0)*k,.38*k,i)
			else:_plate_food(p,.56*k,3)

func _paired_plate(p:Vector2,k:float,index:int) -> void:
	var shared:=ticket
	if index==1 and ticket.has("secondSide"):ticket=shared.merged({"side":shared.secondSide},true)
	_plate_food(p,k,3)
	ticket=shared

func _ingredient_card(i:int) -> Rect2:
	return Rect2(14 if food.size()==1 else 14+148*i,282,290 if food.size()==1 else 142,164)

func _plating() -> void:
	_box(Rect2(14,64,290,209),INK,22)
	var paired:=food.size()==2
	var mixed:bool=paired and ticket.get("secondSide",ticket.side)!=ticket.side
	var shared:=ticket
	_text(Rect2(14,67,290,29),"Match these plates" if mixed else "Match this plate",18,PAPER)
	if not mixed:_plate_food(Vector2(159,181),.64,3)
	for i in food.size():
		var center:=Vector2(505+290*i if paired else 650,220)
		if mixed:
			if i==1:ticket=shared.merged({"side":shared.secondSide},true)
			_plate_food(Vector2(89+i*140,162),.44,3)
			_text(Rect2(20+i*140,225,138,30),ticket.side,13,PAPER)
		_plate_food(center,1.,_phase)
		ticket=shared
		if paired:_text(Rect2(center.x-62,355,124,31),"Plate %d"%(i+1),18,INK)
		var holder:=_ingredient_card(i)
		_box(holder,PAPER,22)
		var p:=source_at(i)
		if drops.has(i):
			_text(Rect2(p.x-66,p.y-24,132,48),"Placed",20,SEA)
			_part(food[i],drops[i],1.)
		elif source!=i:
			var factor:=.76 if food[i].kind=="main" else 1.28
			_part(food[i],p,factor)
		var label:String="Plate %d"%(i+1) if paired else food[i].label
		_text(Rect2(holder.position.x,405,holder.size.x,34),label,17,INK)
	var dish:=Recipe.plate_name(ticket)
	if ticket.side:dish+="   ·   "+ticket.side+(" / "+ticket.secondSide if mixed else "")
	if ticket.side:
		_text(Rect2(330,386,608,28),dish,19,INK)
		_text(Rect2(330,412,608,28),"Match each side to its plate" if mixed and _phase==1 else "Add "+str(food[0].label).to_lower(),17,INK,false)
	else:
		_text(Rect2(330,384,608,38),"Dessert" if ticket.get("extra") in ["cake","sundae"] else "Appetizer",19,INK)
	if source>=0:_part(food[source],cursor,1.)

func _draw() -> void:
	if not ticket:return
	_box(Rect2(0,0,960,456),Color("e4f1f4"),24)
	_box(Rect2(0,0,960,55),INK,18)
	if orders.is_empty():
		var course:=load_table if load_table else "Practice order"
		if ticket.get("courses")==2:course+="    ·    Course %d"%ticket.course
		var plate:=Recipe.plate_name(ticket)
		if not ticket.get("extra") and not Recipe.is_tomato(ticket):plate+="    /    "+ticket.side
		if ticket.get("secondSide",ticket.side)!=ticket.side:plate+=" + "+ticket.secondSide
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
	if balance:
		_tray_board()
		return
	_box(Rect2(318,64,632,382),Color("deb386") if tray and _phase==2 else Color("acc8cc"),26)
	if not tray:
		_plating()
		return
	if _phase!=2:
		_box(Rect2(344,76,588,312),Color("193a51"),74)
		_box(Rect2(356,87,564,290),Color("31586c"),66,Color("6b94a9"),3)
	if _phase==1 and food[0].kind!="tray":
		for i in int(ticket.quantity):
			_paired_plate(Vector2(650 if ticket.quantity==1 else 505+290*i,252),.89,i)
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
	var focus: String=["Load tray","Balance" if food[0].kind=="tray" else "Add drink","Serve the table"][_phase]
	_text(Rect2(344,390,578,50),focus,21,INK)
	if source>=0:_part(food[source],cursor,.74)
