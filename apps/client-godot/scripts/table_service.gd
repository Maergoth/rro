extends "res://scripts/pass_station.gd"
## Work with the guest and their actual dish after the pass has cleared.
## Nothing on this board performs a debit. The server scores the choices.
const GOLD:=Color("ffcc74")
const Voice=preload("res://scripts/guest_voice.gd")
const NEEDS:=["A glass of water?","I need a napkin.","Could I get a fork?"]
const NUMBERS:=["","one","two","three","four","five","six","seven","eight","nine","ten","eleven","twelve","thirteen","fourteen","fifteen","sixteen"]
const TOGETHER:="One table together, please."
const REQUESTS:=["Water","Napkin","Fork"]
const BINS:=["Leave on table","Clear away","Box to go"]
var service: Dictionary
var heading: String
var message: String
var sources: Array[Rect2]=[]
var targets: Array[Rect2]=[]
var split:=0
var check_breaks:Array[int]=[]
var stage: String
var picked:=0
var page:=0
var table_options:Array=[]
var placing_menus:=false
const Diner=preload("res://scripts/serving_diner.gd")
const ACCENTS=["3d85ce","c95a42","298770","9858b6","ca8b21","44606f"]

func setup(challenge: Dictionary,phase: int) -> void:
	_game=challenge
	_phase=phase
	size=Vector2(960,460)
	clip_contents=true
	set_process(false)
	set_process_input(false)
	mouse_default_cursor_shape=CURSOR_POINTING_HAND
	var seed_value:=int(challenge.get("seed",0))
	var party:Dictionary=challenge.get("seating",challenge.get("service",{}))
	set_meta("party_size",int(party.get("guests",1)))
	if challenge.has("seating"):
		stage="arrival"
		service=challenge.seating.duplicate(true)
		table_options=service.get("choices",[])
		instruction="Tap or sweep across the seats to give each guest a menu."
		if table_options.size()>1:instruction="Choose a table, then sweep across one seat per guest to set menus."
		_select_table(0)
		if int(service.guests)>1:Voice.request(self,TOGETHER,seed_value)
		return
	ticket=challenge.recipe
	service=challenge.service
	stage=service.stage
	var order: Array=challenge.sequence
	var diner:=int(service.seats[0]) if service.get("seats") else 1
	if stage=="payment":
		instruction="Choose how to divide the bill, then issue the requested receipt."
		heading="PAYMENT    /    PARTY OF %d"%int(service.guests)
		var count:=int(service.guests)
		var spoken:String
		if service.has("checks"):
			count-=1
			var groups:=PackedStringArray()
			var ranges:=PackedStringArray()
			for receipt in service.checks:
				var first:=int(receipt.from)
				var last:=int(receipt.to)
				groups.append(str(first) if first==last else "%d–%d"%[first,last])
				ranges.append(NUMBERS[first] if first==last else "%s through %s"%[NUMBERS[first],NUMBERS[last]])
			var receipt_line:="Digital receipt, please." if order.back() else "Paper receipt, please."
			message="“Seat groups %s. %s”"%[",  ".join(groups),receipt_line]
			spoken="Seat groups %s. %s"%[", ".join(ranges),receipt_line]
			instruction="Tap the last seat of each group except the final group. Send the requested receipt."
		else:
			var ways:=int(order[0])
			var share:="One check" if ways==1 else "Split it %d ways"%ways
			message="“"+share+", please. "+("A digital receipt is fine." if order[1] else "Could we get a paper receipt?")+"”"
			spoken=message.replace(str(ways),NUMBERS[ways])
		_payment_request(spoken,seed_value,diner)
		var width:=minf(151.,480./mini(8,count))
		for i in count:
			sources.append(Rect2(436+(i%8)*width,174+50*floori(i/8.),width-8,44 if count>8 else 63))
		for i in 2:targets.append(Rect2(436+240*i,344,231,71))
	elif stage=="checkback":
		instruction="Drag the supplies to the guests who asked for them."
		heading="FIRST BITES    /    "+str(ticket.name).to_upper()
		message="“How is everything tasting?”"
		if service.seats.is_empty():
			instruction=""
			message="The guests stepped away." if service.get("allAway",false) else "“Everything’s good, thanks.”"
			mouse_default_cursor_shape=CURSOR_ARROW
			var ui=preload("res://scripts/atlas_ui.gd")
			var button:Button=ui.button(self,Rect2(340,238,280,68),"Continue",_acknowledge,22)
			ui.primary(button)
			button.grab_focus()
			return
		for i in 3:sources.append(Rect2(17,122+i*108,374,98))
		var delay_ms:=0
		for i in service.seats.size():
			targets.append(Rect2(423,124+161*i if service.seats.size()>1 else 204,519,148))
			delay_ms=Voice.request(self,NEEDS[int(order[i])],seed_value,int(service.seats[i]),delay_ms)+260
	else:
		instruction="Drag the plate and the drink where the guest wants them."
		heading="BEFORE DESSERT    /    "+str(ticket.name).to_upper()
		message="“"+("Box the rest for me" if order[0]==2 else "Take my plate")+" and "+("clear the glass." if order[1] else "leave my drink.")+"”"
		Voice.request(self,message,seed_value,diner)
		for i in 2:sources.append(Rect2(17,124+161*i,408,148))
		for i in 3:targets.append(Rect2(458,122+108*i,484,98))
	queue_redraw()

func _acknowledge() -> void:
	if not _done:_finish([3],"paper")

func check_reply(reply:Dictionary) -> void:
	if stage!="checkback" or not reply.get("text") or reply.partyId!=get_meta("party_id",""):return
	heading="FIRST BITES    /    SEAT %d    /    %s"%[int(reply.seat),str(ticket.name).to_upper()]
	message="“"+str(reply.text)+"”"
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if _done:return
	if stage=="checkback" and service.seats.is_empty():
		if event is InputEventKey and event.pressed and not event.echo and Bindings.code(event)==KEY_E:
			_acknowledge()
			accept_event()
		return
	if stage=="arrival":
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
			placing_menus=event.pressed and event.position.x>=305
		if event is InputEventMouseButton and event.pressed and event.position.x<305 and table_options:
			if event.button_index==MOUSE_BUTTON_LEFT:
				for i in mini(4,table_options.size()-page):
					if _row(i).has_point(event.position):_select_table(i+page)
				if event.position.y>382:_step_page(-1 if event.position.x<157 else 1)
			if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
				_step_page(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1)
			accept_event()
			return
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
			_place_menu(event.position,event.position)
			accept_event()
		elif placing_menus and event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
			_place_menu(event.position-event.relative,event.position)
			accept_event()
		return
	if event is InputEventMouseMotion and source>=0:
		cursor=event.position
		queue_redraw()
		accept_event()
	if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT:return
	accept_event()
	cursor=event.position
	if stage=="payment":
		if event.pressed:
			for i in sources.size():
				if sources[i].has_point(cursor):
					if service.has("checks"):
						if i+1 in check_breaks:check_breaks.erase(i+1)
						elif check_breaks.size()+1<service.checks.size():check_breaks.append(i+1)
						check_breaks.sort()
						split=check_breaks.size()+1 if check_breaks.size()+1==service.checks.size() else 0
					else:split=i+1
					get_tree().call_group("rro_audio","play_effect","paper")
			if split:
				for i in targets.size():
					if targets[i].has_point(cursor):
						var answer:Array=[]
						if service.has("checks"):answer.append_array(check_breaks)
						else:answer.append(split)
						answer.append(i)
						_finish(answer,"credit")
						return
	elif event.pressed:
		for i in sources.size():
			if sources[i].has_point(cursor):source=i
	elif source>=0:
		var held: int=source
		source=-1
		for i in targets.size():
			if not targets[i].has_point(cursor):continue
			if stage=="dessert":
				if (held==0 and i==0) or (held==1 and i==2):continue
				drops[held]=i
			else:drops[i]=held
			if drops.size()==_game.sequence.size():
				var choices: Array=[]
				for j in drops.size():choices.append(drops[j])
				_finish(choices,"ceramic")
				return
			get_tree().call_group("rro_audio","play_effect","ceramic")
	queue_redraw()

func _finish(choices: Array,sound: String) -> void:
	_done=true
	get_tree().call_group("rro_audio","play_effect",sound)
	queue_redraw()
	played.emit(choices)

func _draw() -> void:
	if not service:return
	_box(Rect2(0,0,960,458),ICE,29)
	if stage=="arrival":
		_arrival()
		return
	_box(Rect2(8,6,944,102),INK,23)
	_text(Rect2(22,14,916,32),heading,16,GOLD)
	var pt:=24
	if stage=="checkback":
		while pt>16 and _bold.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>910.:pt-=1
	_text(Rect2(22,42,916,56),message,pt,PAPER)
	if stage=="payment":
		_terminal()
		return
	for i in sources.size():
		var r:=sources[i]
		var filled: bool=stage=="dessert" and drops.has(i)
		_box(r,GREEN if filled else PAPER,21,SEA if source==i else Color.TRANSPARENT)
		var p:=r.get_center()
		var item: String=REQUESTS[i] if stage=="checkback" else ticket.name if i==0 else ticket.drink
		if source!=i:_prop(i,Vector2(91,p.y))
		_text(Rect2(152,p.y-23,210,46),item,20)
		if filled:_text(Rect2(152,p.y+19,210,36),BINS[drops[i]],16,SEA)
	for i in targets.size():
		var r:=targets[i]
		var p:=r.get_center()
		var hover:=source>=0 and r.has_point(cursor)
		var assigned: bool=drops.has(i) if stage=="checkback" else i in drops.values()
		_box(r,GREEN if hover or assigned else Color("c7e2e7"),23,SEA if hover else Color.TRANSPARENT,3)
		if stage=="checkback":
			_avatar(Vector2(488,p.y),int(service.seats[i]))
			_text(Rect2(540,p.y-48,295,32),"SEAT %d"%service.seats[i],17,SEA)
			var need: int=int(_game.sequence[i])
			_text(Rect2(540,p.y-14,295,56),"“"+NEEDS[need]+"”",22)
			if assigned:_prop(drops[i],Vector2(883,p.y))
			else:draw_arc(Vector2(883,p.y),39,0,TAU,40,Color("80b9c7"),3,true)
		else:
			_bin(i,Vector2(538,p.y))
			_text(Rect2(614,p.y-23,230,46),BINS[i],21)
			if assigned:_text(Rect2(826,p.y-21,108,42),"Placed",16,SEA)
	if source>=0:
		_disk(cursor,66,PAPER)
		_prop(source,cursor)

func _row(i:int) -> Rect2:
	return Rect2(26,140+60*i,262,54)

func _select_table(i:int) -> void:
	picked=i
	if table_options:
		service.table=table_options[i].table
		service.capacity=table_options[i].capacity
	_picks.clear()
	targets.clear()
	var count:=int(service.capacity)
	for seat in count:
		var angle:=PI+TAU*seat/count
		var seat_at:=Vector2(625,227)+Vector2.from_angle(angle)*Vector2(239,158)
		var radius:=48.
		if count>6 or "+" in str(service.table):
			var top:=ceili(count*.5)
			var n:=top if seat<top else count-top
			var index:=seat if seat<top else count-1-seat
			seat_at=Vector2(624.+(index-(n-1)*.5)*minf(147.,600./n),88 if seat<top else 368)
			radius=minf(48.,296./n)
		targets.append(Rect2(seat_at-Vector2.ONE*radius,Vector2.ONE*radius*2))
	queue_redraw()

func _step_page(direction:int) -> void:
	page=clampi(page+4*direction,0,4*floori((table_options.size()-1)/4.))
	queue_redraw()

func _place_menu(a: Vector2,b: Vector2) -> void:
	for i in targets.size():
		var p:=targets[i].get_center()
		var hit:=Geometry2D.get_closest_point_to_segment(p,a,b) if a!=b else b
		if p.distance_to(hit)>targets[i].size.x*.5 or i in _picks:continue
		_picks.append(i)
		if _picks.size()>=int(service.guests):
			var answer:=_picks.duplicate()
			if table_options:answer.push_front(int(table_options[picked].get("code",str(service.table).trim_prefix("T"))))
			_finish(answer,"paper")
			return
		get_tree().call_group("rro_audio","play_effect","paper")
		queue_redraw()

func _arrival() -> void:
	_box(Rect2(14,14,286,430),INK,23)
	if service.get("canDecline"):_text(Rect2(21,20,147,39),"Party of %d"%service.guests,20,PAPER)
	else:_text(Rect2(24,20,266,50),"Party of %d"%service.guests,27,PAPER)
	var guests:=int(service.guests)
	for i in guests:
		var n:=ceili(guests*.5) if guests>6 else guests
		var scale_factor:=minf(.4 if guests>6 else .69,2.85/n)
		var p:=Vector2(157+91*scale_factor*((i%n)-.5*(n-1)),98 if guests<=6 else 76 if i<n else 114)
		Diner.draw(self,p,{"seat":i+1,"color":ACCENTS[i%6]},scale_factor)
		if i<_picks.size():
			_disk(p,16,SEA)
			_line(p+Vector2(-9,0),p+Vector2(-2,6),PAPER,3)
			_line(p+Vector2(-2,6),p+Vector2(8,-6),PAPER,3)
	for i in mini(4,table_options.size()-page):
		var option:Dictionary=table_options[page+i]
		var r:=_row(i)
		var active:=picked==page+i
		_box(r,GREEN if active else Color("285270"),14)
		var ink:Color=INK if active else PAPER
		if "+" in str(option.table):
			_text(Rect2(30,r.position.y+1,255,26),option.table,15,ink)
			_text(Rect2(34,r.position.y+24,126,28),"%d seats"%option.capacity,15,ink)
		else:
			_text(Rect2(32,r.position.y,53,54),option.table,21,ink)
			_text(Rect2(85,r.position.y,78,54),"%d seats"%option.capacity,16,ink)
		var status:String="Dirty table" if option.get("dirtyTable",false) else "Dirty chairs" if option.dirty else "Best fit" if option.capacity==guests else "Clean"
		var shade:Color=(RED if active else GOLD) if option.dirty else (SEA if active else Color("a6edd6"))
		_text(Rect2(154,r.position.y+24,128,28) if "+" in str(option.table) else Rect2(162,r.position.y,122,54),status,15,shade)
	if table_options.size()>4:
		_text(Rect2(25,387,129,42),"‹   Previous",17,GOLD if page>0 else Color("829da9"))
		_text(Rect2(154,387,129,42),"Next   ›",17,GOLD if page+4<table_options.size() else Color("829da9"))
	else:_text(Rect2(24,384,266,45),"%d / %d menus"%[_picks.size(),guests],19,GOLD)
	if int(service.capacity)>6 or "+" in str(service.table):
		var pieces:=str(service.table).split("+").size()
		for j in pieces:
			var span:=600./pieces
			_box(Rect2(324+j*span,102,span,256),Color("965c37"),14)
			_box(Rect2(324+j*span,94,span,256),Color("f6c387"),14,Color("d99153"),3)
		_box(Rect2(392,160,464,121),Color("ffdfae"),22)
	else:
		_oval(Vector2(625,236),219,142,Color("965c37"))
		_oval(Vector2(625,223),219,142,Color("e6ad6d"))
		_oval(Vector2(625,223),210,133,Color("f6c387"))
	_text(Rect2(399,171,452,65),str(service.table),40 if str(service.table).length()<11 else 23)
	_text(Rect2(479,231,292,45),"%d seats   ·   %d menus left"%[service.capacity,guests-_picks.size()],18)
	if guests>1:_text(Rect2(441,278,368,32),"“"+TOGETHER+"”",17)
	for i in targets.size():
		var p:=targets[i].get_center()
		var radius:=targets[i].size.x*.5-4
		_disk(p+Vector2(0,4),radius+1,INK)
		_disk(p,radius,PAPER)
		if i in _picks:
			_box(Rect2(p-Vector2(23,30),Vector2(46,60)),SEA,5)
			for y in [-8,0,8]:_line(p+Vector2(-12,y),p+Vector2(12,y),GOLD,3)
		else:
			draw_arc(p,radius-7,0,TAU,40,Color("bad9df"),3,true)
			_text(Rect2(p-Vector2(26,26),Vector2(52,52)),"+",30,SEA)

func _avatar(p: Vector2,seat: int) -> void:
	var skin: Color=[Color("e9ae7c"),Color("b97650"),Color("ffcfaa")][seat%3]
	var hair: Color=[Color("292639"),Color("563631"),Color("b56b37")][seat%3]
	_disk(p,48,PAPER)
	_oval(p+Vector2(0,27),36,20,SEA if seat%2 else INK)
	_disk(p-Vector2(0,11),31,hair)
	_disk(p-Vector2(0,4),26,skin)
	_oval(p-Vector2(7,23),22,10,hair)
	for side in [-1,1]:_disk(p+Vector2(side*10,-4),3,INK)
	draw_arc(p+Vector2(0,1),9,.65,2.5,12,INK,2,true)

func _prop(i: int,p: Vector2) -> void:
	if stage=="dessert":
		if i==0:_plate_food(p,.48,3)
		else:_part({"kind":"drink"},p,.98)
	elif i==0:
		_box(Rect2(p-Vector2(23,32),Vector2(46,64)),Color("c4f0ff"),8,INK,3)
		_box(Rect2(p-Vector2(18,13),Vector2(36,40)),Color("49b9ed"),5)
		for v in [Vector2(6,-11),Vector2(-8,1),Vector2(8,16)]:_disk(p+v,6,PAPER)
	elif i==1:
		_box(Rect2(p-Vector2(32,28),Vector2(64,56)),Color("fff1c7"),5,INK,2)
		_shape([p.x-31,p.y+27,p.x-31,p.y-27,p.x+29,p.y+27],GOLD)
		for x in [17,24]:_line(p+Vector2(x,-25),p+Vector2(x,24),RED,3)
	else:
		_line(p+Vector2(0,29),p-Vector2(0,6),INK,10)
		_box(Rect2(p-Vector2(16,16),Vector2(32,14)),INK,6)
		for x in [-13,0,13]:_line(p+Vector2(x,-31),p+Vector2(x,-13),INK,6)

func _bin(i: int,p: Vector2) -> void:
	if i==0:
		for x in [-28,28]:_line(p+Vector2(x,1),p+Vector2(x,25),INK,6)
		_oval(p-Vector2(0,4),39,14,Color("ba6d42"))
		_oval(p-Vector2(0,9),39,14,Color("f9c17e"))
	elif i==1:
		_box(Rect2(p-Vector2(38,8),Vector2(76,37)),INK,7)
		for n in 3:_oval(p-Vector2(0,6+n*8),27,7,PAPER if n!=1 else Color("a8cacc"))
		_line(p+Vector2(-40,-3),p+Vector2(40,-3),SEA,7)
	else:
		_box(Rect2(p-Vector2(34,4),Vector2(68,31)),Color("cf8342"),5)
		_box(Rect2(p-Vector2(38,20),Vector2(76,22)),GOLD,7)
		_box(Rect2(p-Vector2(8,6),Vector2(16,14)),PAPER,3)

func _money(cents: int) -> String:
	return "$%.2f"%(cents/100.)

func _group_preview() -> String:
	var amounts:=PackedStringArray()
	var guests:=int(service.guests)
	var total:=int(service.checkCents)
	var each:=floori(total/float(guests))
	var first:=0
	for last in check_breaks+[guests]:
		var amount:=0
		if service.has("seatCents"):
			for index in range(first,last):amount+=int(service.seatCents[index])
		else:amount=each*(int(last)-first)+maxi(0,mini(last,total%guests)-first)
		amounts.append(_money(amount))
		first=last
	return "    +    ".join(amounts)

func _payment_request(spoken:String,seed_value:int,diner:int) -> void:
	Voice.request(self,spoken,seed_value,diner)

func _payment_preview() -> String:
	if service.has("checks"):return _group_preview()
	if not split:return "Select the number of checks."
	var total:=int(service.checkCents)
	var due:=floori(total/float(split))
	var extra:=total%split
	var preview:="%d × %s"%[split-extra,_money(due)]
	if extra:preview+="    +    %d × %s"%[extra,_money(due+1)]
	return preview

func _terminal() -> void:
	var total:=int(service.checkCents)
	_box(Rect2(17,122,367,321),Color("fff9e9"),22)
	_text(Rect2(24,139,353,28),"TABLE CHECK",16,MUTED)
	_text(Rect2(24,170,353,58),_money(total),40)
	_text(Rect2(24,229,353,27),"Before tip",16,SEA)
	_line(Vector2(52,273),Vector2(348,273),Color("ecd4ab"),2)
	_text(Rect2(24,296,353,38),service.main,22)
	_text(Rect2(24,336,353,38),ticket.drink,19,MUTED)
	_text(Rect2(24,389,353,29),"Party of %d"%service.guests,16,SEA)
	_box(Rect2(401,122,542,321),INK,29)
	var grouped:=service.has("checks")
	_text(Rect2(426,129,488,40),"Split after seat…" if grouped else "How many checks?",20,PAPER)
	for i in sources.size():
		var chosen:=i+1 in check_breaks if grouped else split==i+1
		_box(sources[i],GOLD if chosen else PAPER,15)
		_text(sources[i],str(i+1),23)
	var preview:=_payment_preview()
	_text(Rect2(423,268,491,68),preview,17 if grouped else 22,GOLD)
	for i in 2:
		_box(targets[i],SEA if split else MUTED,20)
		_text(targets[i],"Send digital" if i else "Print receipt",20,PAPER)
