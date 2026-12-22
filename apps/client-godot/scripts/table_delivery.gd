extends "res://scripts/pass_station.gd"
## Seat identities match the order pad. Only a submitted correction has
## destinations, so there are no pre-serve recipient marks to inspect.
const Diner=preload("res://scripts/serving_diner.gd")
signal handed_out(seats:Array)
var guests:Array=[]
var by_seat:Dictionary={}
var placements:Array[int]=[]
var correcting:Array[int]=[]
var progress:=0.
var hover:=0
var slot_width:=186.
var _chairs:Dictionary={}
var _right:=Vector2.RIGHT
var _surface:=PackedVector2Array()

# Freeze the approach angle when the tray opens. Use the very same chair
# transforms as the floor, including individual sections of a joined party.
func bind_table(game,party_id:String) -> void:
	if not party_id or not is_instance_valid(game.current_floor):return
	var view=game.current_floor.get("iso")
	if not is_instance_valid(view) or not is_instance_valid(view.lens):return
	var axis:Vector3=view.lens.basis.x
	_right=Vector2(axis.x,axis.z).normalized()
	for party in game.latest_snapshot.get("parties",[]):
		if party.id!=party_id:continue
		var parts:Array=party.get("tables",[])
		if not parts:parts=[{"tableObjectId":party.tableObjectId,"seats":party.size}]
		var index:=1
		for part in parts:
			var booking:Dictionary=view.diners.tables.get(part.tableObjectId,{})
			if not booking or not is_instance_valid(booking.model):return
			for i in mini(int(part.seats),booking.entry.seats.size()):
				if index>int(party.size):return
				var chair:Dictionary=booking.entry.seats[i]
				var at:Transform3D=booking.model.transform*Transform3D(view.library.facing(chair),view.library.hip(chair))
				var style:=preload("res://scripts/guest_reaction.gd").guest_style(game,party_id,index)
				var look:={}
				if style.has("tone"):
					look={"skin":view.appearance.SKIN[style.tone],"hair":style.hair_primary,
						"shirt":style.primary if style.get("apron",0)==2 else style.secondary,
						"cut":style.get("hair",0)}
				_chairs[index]={"at":at,"reach":chair.get("reach",.425),"look":look}
				index+=1
		return

func _project(position_3d:Vector3) -> Vector2:
	var point:=Vector2(position_3d.x,position_3d.z)
	return Vector2(_right.dot(point),_right.cross(point))

func _seat_map() -> bool:
	if _chairs.size()!=guests.size():return false
	var bounds:=Rect2()
	for guest in guests:
		var chair:Dictionary=_chairs[int(guest.seat)]
		var face:=_project(chair.at.origin)
		var plate:=_project(chair.at*Vector3(0,0,chair.reach))
		if not by_seat:bounds.position=face
		bounds=bounds.expand(face).expand(plate)
		by_seat[int(guest.seat)]={"person":guest.merged(chair.look),"face":face,"mat":plate}
	var fit:=Vector2(minf(255.,540./maxf(.1,bounds.size.x)),minf(255.,352./maxf(.1,bounds.size.y)))
	var points:=PackedVector2Array()
	slot_width=94.
	for seat in by_seat.values():
		for prop in ["face","mat"]:
			var point:Vector2=Vector2(623,228)+(seat[prop]-bounds.get_center())*fit
			seat[prop]=point
			for other in points:slot_width=minf(slot_width,point.distance_to(other)-2.)
			points.append(point)
	slot_width=maxf(26.,slot_width)
	var outline:=PackedVector2Array()
	for seat in by_seat.values():
		for i in 16:outline.append(seat.mat+Vector2.from_angle(i*TAU/16.)*(slot_width*.52+4.))
	_surface=Geometry2D.convex_hull(outline)
	return true

func setup(challenge:Dictionary,phase:int) -> void:
	super.setup(challenge,phase)
	_prepare_handoffs(challenge)
	by_seat.clear()
	_surface.clear()
	if not _seat_map():
		var top:=ceili(guests.size()*.5)
		slot_width=minf(186.,630./top)
		for i in guests.size():
			var above:=i<top
			var count:=top if above else guests.size()-top
			var index:=i if above else guests.size()-1-i
			var x:=622.+(index-(count-1)*.5)*minf(237.,639./count)
			by_seat[int(guests[i].seat)]={"person":guests[i],"face":Vector2(x,52 if above else 405),
				"mat":Vector2(x,163 if above else 293)}
	instruction="Drag each item to its guest. Each handoff is final."
	if ticket.get("drinkCount") and food.size()==guests.size() and food.size()>1:
		instruction="Drag one glass to each guest. Each handoff is final."
	carry=UI.button(self,Rect2(23,389,250,50),"Continue",_deliver,19)
	carry.tooltip_text="Keep the rest on your tray and return to the floor."
	UI.skin(carry,SEA,SEA,Color("13908b"),25)
	carry.add_theme_stylebox_override("disabled",UI.box(Color("d3e7eb"),Color.TRANSPARENT,25))
	carry.add_theme_color_override("font_disabled_color",MUTED)
	carry.disabled=not started_serving()
	carry.visible=food.size()>1

func _prepare_handoffs(challenge:Dictionary) -> void:
	guests=ticket.serving.seats
	placements.resize(food.size())
	placements.fill(0)
	var saved:Array=challenge.get("handedOut",[])
	if saved.size()==food.size():placements.assign(saved)

func started_serving() -> bool:
	return placements.count(0)<placements.size()

func _available_seat(p:Vector2) -> int:
	var seat:=_at(p)
	if seat and (guests.size()>1 or food[source].kind=="drink"):
		for i in placements.size():
			if placements[i]==seat and food[i].kind==food[source].kind:return 0
	return seat

func set_orders(_rows:Array,_id:String,_server_time:int) -> void:
	# This station has left the pass.
	set_process(false)

func _card(i:int) -> Rect2:
	if food.size()>3:
		var cols:=ceili(sqrt(food.size()))
		var span:=252./cols
		return Rect2(23.+(i%cols)*span,86.+floorf(float(i)/cols)*span,span-5,span-5)
	var stride:=minf(160.,312./food.size())
	return Rect2(23,211.+(i-food.size()*.5)*stride,250,stride-7)

func source_at(i:int) -> Vector2:
	if food.size()>3:return _card(i).get_center()
	return Vector2(77,_card(i).get_center().y)

func mat(seat:int) -> Vector2:
	return by_seat[seat].mat

func _at(p:Vector2) -> int:
	if _surface:
		var best:=slot_width*.72
		var found:=0
		for seat in by_seat:
			var distance:=p.distance_to(Geometry2D.get_closest_point_to_segment(p,by_seat[seat].face,mat(seat)))
			if distance<best:
				found=seat
				best=distance
		return found
	for seat in by_seat:
		var center:Vector2=mat(seat)
		if Rect2(center-Vector2(slot_width*.5,65),Vector2(slot_width,130)).has_point(p):return seat
		if p.distance_to(by_seat[seat].face)<=minf(51.,slot_width*.5):return seat
	return 0

func _position(i:int,picks:Array[int]) -> Vector2:
	var seat:=picks[i]
	if not seat:return source_at(i)
	var p:=mat(seat)
	if picks.count(seat)>1:
		if _surface:p.x+=slot_width*(.24 if food[i].kind=="drink" else -.14)
		elif slot_width<140:p.y+=32 if food[i].kind=="drink" else -19
		else:p.x+=48 if food[i].kind=="drink" else -23
	return p

func _gui_input(event:InputEvent) -> void:
	if _done:return
	if event is InputEventMouseMotion and source>=0:
		cursor=event.position
		hover=_available_seat(cursor)
		accept_event()
		queue_redraw()
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		cursor=event.position
		if event.pressed:
			for i in food.size():
				if not placements[i] and _card(i).has_point(cursor):
					source=i
					break
		elif source>=0:
			_handoff(_available_seat(cursor))
		carry.disabled=_done or source>=0 or not started_serving()
		accept_event()
		queue_redraw()

func _handoff(seat:int) -> void:
	if seat:
		placements[source]=seat
		get_tree().call_group("rro_audio","play_effect","glass" if food[source].kind=="drink" else "ceramic")
	source=-1
	hover=0
	if seat:
		if 0 in placements:handed_out.emit(placements.duplicate())
		else:_deliver()

func _deliver() -> void:
	if _done or not started_serving() or source>=0:return
	_done=true
	carry.disabled=true
	carry.text="Saving…" if 0 in placements else "Served"
	_picks.assign(placements)
	played.emit(_picks.duplicate())

func serve_result(correction:Dictionary) -> void:
	_done=true
	carry.disabled=true
	if correction.is_empty():
		carry.text="Served"
		return
	correcting.assign(correction.seats)
	carry.text="Moving dishes…"
	var tween:=create_tween()
	tween.tween_method(_move_dishes,0.,1.,float(correction.seconds)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func():
		placements.assign(correcting)
		correcting.clear()
		carry.text="Corrected"
		get_tree().call_group("rro_audio","play_effect","ceramic")
		queue_redraw())

func _move_dishes(alpha:float) -> void:
	progress=alpha
	queue_redraw()

func _portrait(seat:int) -> void:
	var entry:Dictionary=by_seat[seat]
	var color:=Color(entry.person.color)
	var table_center:=mat(seat)
	if _surface:
		_line(table_center,entry.face,SEA if hover==seat else color,slot_width*.34)
		draw_circle(table_center,slot_width*.48,SEA if hover==seat else color,true,-1,true)
		draw_circle(table_center,slot_width*.48-(5. if hover==seat else 2.),color.lerp(PAPER,.86),true,-1,true)
		Diner.draw(self,entry.face,entry.person,slot_width/86.)
		return
	_box(Rect2(table_center-Vector2(slot_width*.5-1,56),Vector2(slot_width-2,112)),color.lerp(PAPER,.8),23,
		color if hover!=seat else SEA,3 if hover!=seat else 6)
	if slot_width<167:
		Diner.draw(self,entry.face,entry.person,minf(1.08,slot_width/91.))
		return
	# A folded napkin and silverware stay with the diner.
	_box(Rect2(table_center+Vector2(-79,-31),Vector2(24,63)),color.lerp(PAPER,.32),4)
	var base:=table_center+Vector2(-67,0)
	_line(base+Vector2(0,26),base-Vector2(0,14),PAPER,3.5)
	for j in [-4,0,4]:_line(base+Vector2(j,-24),base+Vector2(j,-12),PAPER,2.)
	_line(base-Vector2(4,12),base+Vector2(4,-12),PAPER,3.)
	Diner.draw(self,entry.face,entry.person,1.08)

func _serving_piece(i:int,p:Vector2,k:float) -> void:
	_part(food[i],p,k*(.7 if food[i].kind=="drink" else .36))

func _draw() -> void:
	if not guests:return
	_box(Rect2(0,0,960,456),Color("e4f1f4"),24)
	_box(Rect2(10,8,276,442),INK,26)
	_text(Rect2(10,12,276,38),"Your tray   ·   %d left"%placements.count(0),20,PAPER)
	if _surface:
		draw_colored_polygon(_surface,Color("dc9958"))
		draw_polyline(_surface,Color("9d572e"),4.,true)
	else:
		_box(Rect2(303,97,639,275),Color("883f26"),36)
		_box(Rect2(303,91,639,275),Color("dc9958"),36,Color("9d572e"),4)
		for row in 8:
			var y:=106+row*34
			_line(Vector2(326,y),Vector2(917,y),Color("bf7946"),2.)
			_line(Vector2(333,y+3),Vector2(915,y+3),Color("edb175"),2.)
	for seat in by_seat:_portrait(seat)
	for i in food.size():
		var rect:=_card(i)
		var y:=rect.get_center().y
		var seat:=placements[i]
		var side:String=food[i].get("side",ticket.get("side","")) if food[i].kind=="plate" else ""
		var title:String=Recipe.plate_name(ticket) if food[i].kind=="plate" else food[i].label
		_box(rect,GREEN if seat else PAPER,18,SEA if source==i else Color.TRANSPARENT,3)
		var scale_piece:=minf(.85,rect.size.y/108.) if food.size()>3 else .9 if food.size()==3 else 1.
		if source!=i and not seat:_serving_piece(i,source_at(i),scale_piece)
		if seat:
			var shown:=correcting[i] if correcting and progress>.5 else seat
			Diner.draw(self,source_at(i),by_seat[shown].person,.78*scale_piece)
		if food.size()>3:
			if i==0:_text(Rect2(17,49,260,28),title,15,PAPER)
		else:_text(Rect2(120,y-29 if side else y-14,150,28),title,14 if title.length()>16 else 16,INK)
		if side:_text(Rect2(120,y-2,150,25),side,14,MUTED,false)
		if source==i or not seat:continue
		var p:=_position(i,placements)
		if correcting and correcting[i]!=seat:
			var end:=_position(i,correcting)
			var arc:=(end-p).normalized().orthogonal()*26.*sin(PI*progress)
			p=p.lerp(end,progress)+arc
		_serving_piece(i,p,minf(1.,slot_width/90.)*(.57 if slot_width<140 and placements.count(seat)>1 else 1.))
	if source>=0:_serving_piece(source,cursor,1.)
