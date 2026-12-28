extends Control
## Counter gestures are local. Send the graded recipe only when both pieces
## share a numbered pad, or a glass leaves the well to be served.
const UI=preload("res://scripts/atlas_ui.gd")
const Printer=preload("res://scripts/bar_tickets.gd")
const Hand=preload("res://scripts/drink_hand.gd")
const Clearance=preload("res://scripts/shift_clearance.gd")
const NAVY:=Color("0e2735ed")
const SEA:=Color("0a665f")
const PAPER:=Color("fff5db")
const MINT:=Color("92f0d2")
const GOLD:=Color("ffd178")
const CUP:=1
const TICKET:=2
var face:=UI.font(740)
var work
var held:=-1
var aimed:=false
var cursor:=Vector2.ZERO
var hover:=-1
var rack:Array[Dictionary]=[]
var opening:=PackedVector2Array()
const SET_DOWN_MS:=225
const SLOT_RADIUS:=17.
var home:=Vector2.ZERO
var carrying:=false
var returning:=false
var lifted:=false
var lowered_at:=-1
var _raised:=0.
var _settled:=false
var _resume:=Vector2.ZERO
var _offset:=Vector2.ZERO
var _spark:=Vector2.ZERO
var _spill:=Color.WHITE
var _age:=0.
const BREAK_TIME:=.6
var dragging:=0
var staged:=0
var target:=Vector2.ZERO
var glass:=Vector2.ZERO
var ticket:=Vector2.ZERO
var pads:=PackedVector2Array()
var blocked:={}
var slot:=0
var _paper:Node3D
var guest:=Rect2()
var hand:=Rect2()
var complete:=false
var destination:=""

func setup(panel) -> void:
	work=panel
	name="CounterGestures"
	mouse_filter=MOUSE_FILTER_IGNORE
	panel.stage.add_child(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func _local(at:Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse()*at

func _world(at:Vector2) -> Vector2:
	return get_global_transform_with_canvas()*at

func reset() -> void:
	work.camera.follow_seat(Vector3.INF)
	if held>=0:work.camera._stow()
	held=-1
	hover=-1
	carrying=false
	returning=false
	lifted=false
	lowered_at=-1
	_raised=0.
	_settled=false
	_offset=Vector2.ZERO
	aimed=false
	rack.clear()
	dragging=0
	staged=0
	slot=0
	if is_instance_valid(_paper):_paper.hide()
	destination=""
	complete=false
	work.camera.carry_glass(Vector2.INF)
	queue_redraw()

func layout() -> void:
	if not work.camera.settled or not work.active:
		rack.clear()
		opening.clear()
		queue_redraw()
		return
	var cam=work.camera
	target=_local(cam.anchor(cam.rim))
	if work._phase()=="pour" and not rack:_project_rack()
	elif work._phase()!="pour":
		rack.clear()
		hover=-1
	glass=_local(cam.anchor(cam.MAT+Vector3.UP*.08))
	ticket=_local(cam.anchor(Printer.SLOT+Vector3.UP*.09))
	complete=not work.training and work._phase()=="done" and not work.failed_measure
	guest=Rect2()
	pads.clear()
	blocked.clear()
	var person:=Vector3.INF
	if complete and work.at_counter(work.active):person=cam.seat_point(work.active,work.game.latest_snapshot.get("parties",[]))
	cam.follow_seat(person)
	if complete:
		var limits:=Clearance.band(self,work.game)
		hand=Rect2(1374,clampf(609.,limits.x+8.,maxf(limits.x+8.,limits.y-112.)),104,104)
		for i in 8:pads.append(_local(cam.anchor(cam._view.bar_art._slot(i))))
		for cup in work.bar.get("ready",[]):
			if cup.wellId==work.well_id:blocked[int(cup.get("slot",0))]=true
		if slot and blocked.has(slot) and not work.pending:
			slot=0
			staged=0
			work._message("Pad taken. Pick another number.")
		if work.at_counter(work.active):
			var seat:=_local(cam.guest_anchor(person))
			if Rect2(332,4,936,882).has_point(seat):
				guest=Rect2(seat-Vector2(41,35),Vector2(82,70))
	_place_cup()
	queue_redraw()

# Project from the actual staggered mats. Each pad gets a bounded target
# even on a wide well. The nearest centre breaks ties at oblique angles.
func pad_at(at:Vector2) -> int:
	var best:=0
	var distance:=INF
	for i in pads.size():
		var d:=pads[i].distance_to(at)
		if d<distance and d<=_radius(i)+3.:
			best=i+1
			distance=d
	return best

func _radius(i:int) -> float:
	return clampf(pads[i].distance_to(pads[i^1])*.49,12.,34.)

func _place_cup() -> void:
	var cam=work.camera
	if is_instance_valid(_paper):_paper.hide()
	if dragging==CUP:cam.carry_glass(_world(cursor))
	elif staged&CUP and slot:cam._cup.position=cam._view.bar_art._slot(slot-1)
	else:cam.carry_glass(Vector2.INF)
	if staged&TICKET and slot and dragging!=TICKET:
		if not is_instance_valid(_paper) or _paper.get_parent()!=cam._rig:
			_paper=Node3D.new()
			cam._rig.add_child(_paper)
		_paper.position=cam._view.bar_art._slot(slot-1)
		var seat:="%s · Seat %d"%[work.active.tableLabel,int(work.active.seat)]
		cam._view.bar_art.pass_ticket(_paper,work.active.label,seat,Vector3(0,.03,0),1.)
		_paper.show()

func _edge(at:Vector2) -> bool:
	if work.active.get("openPour"):return false
	var screen:Vector2=work.get_global_transform_with_canvas().affine_inverse()*_world(at)
	return not Rect2(Vector2.ZERO,work.size).grow(-6.).has_point(screen)

func _carry() -> void:
	dragging=0
	destination="carry"
	work._keep()

func _project_rack() -> void:
	var cam=work.camera
	opening.clear()
	for n in 41:
		var point:Vector3=cam.rim+Vector3.RIGHT.rotated(Vector3.UP,TAU*n/40.)*cam.radius
		opening.append(_local(cam.anchor(point)))
	for i in work.order.size():
		# The numbered label and projected glass use the same pickup and
		# return shape, including the neck on an oblique view.
		var base:=_local(cam.bottle_at(i,Vector3.UP*.031))
		var shoulder:=_local(cam.bottle_at(i,Vector3.UP*.154))
		var cap:=_local(cam.bottle_at(i,Vector3.UP*.302))
		var width:=base.distance_to(_local(cam.bottle_at(i,Vector3(.044,.031,0))))
		var label:=_local(cam.bottle_at(i,Vector3.UP*.095))
		rack.append({"base":base,"body":shoulder,"cap":cap,"radius":width,"label":label})
		if i==held:home=label

func _distance(at:Vector2,shape:Dictionary) -> float:
	return minf(at.distance_to(shape.label)-SLOT_RADIUS,
		minf(at.distance_to(Geometry2D.get_closest_point_to_segment(at,shape.base,shape.body))-shape.radius,
		at.distance_to(Geometry2D.get_closest_point_to_segment(at,shape.body,shape.cap))-shape.radius*.53))

func _hit(at:Vector2) -> int:
	for i in rack.size():
		if _distance(at,rack[i])<=0.:return i
	return -1

func _progress() -> float:
	if lowered_at<0:return 0.
	return smoothstep(0.,float(SET_DOWN_MS),Time.get_ticks_msec()-lowered_at)

func _grip() -> Vector2:
	return _local(work.camera.bottle_at(held,Vector3.UP*.11,false))

func _pose(hand_distance:=0.) -> void:
	if held<0 or held>=rack.size():return
	var d:=_distance(cursor,rack[held])
	var lift:=smoothstep(0.,89.,d)
	var clearance:=.085*_raised*(1.-_progress())
	_settled=lowered_at>=0 and clearance<=0.
	aimed=work.camera.carry_bottle(held,_world(cursor),lift,work.pressed>=0,clearance,hand_distance) and not returning
	var motion=work.camera.motion
	if motion.broken:
		_spark=_local(work.camera.anchor(motion.point))
		_spill=work._ink(work.order[held])
		_age=BREAK_TIME
		var second:int=motion.contact
		work.camera.shatter()
		work.bottle_broken(held,second)
		return
	if motion.contact>=0:
		lowered_at=-1
		_settled=false
	if work.pressed>=0 and not aimed:
		work._up(held)
		work._message("Pour stopped outside the rim. Return the bottle before redoing the mix.")
		return
	work.hint.text=bottle_hint()
	queue_redraw()

func bottle_hint() -> String:
	if not carrying:return "Drag the bottle back to its ring"
	if work.camera.motion.contact>=0:return "Glass touching · Pull forward"
	if lowered_at>=0:return "Release to put it down" if _progress()>=1. else "Hold steady…"
	if returning:return "Return to the bottle outline"
	if work.pressed>=0:return "Release right click to stop"
	if aimed:return "Hold right click to pour"
	return "Aim inside the "+("blender" if work.recipe.blendMs else "glass")

func lower() -> void:
	if carrying and lowered_at>=0 and not _settled:_pose()

func start_return(interrupted:=false) -> void:
	returning=true
	aimed=false
	if interrupted:
		carrying=false
		lowered_at=-1
	_pose()

func move(at:Vector2) -> void:
	if held>=0:
		if not carrying or held>=rack.size():return
		# A resumed drag starts exactly where the bottle was left. Gradually
		# transfer the grip so that the cursor still lands on the rack mark.
		var weight:=1.-clampf(_resume.distance_to(at)/maxf(1.,minf(90.,_resume.distance_to(home))),0.,1.)
		var previous:=cursor
		cursor=(at+_offset*weight).clamp(Vector2(340,152),Vector2(1250,694))
		var d:=_distance(cursor,rack[held])
		if d>0.:
			lifted=true
			_raised=maxf(_raised,smoothstep(0.,30.,d))
			lowered_at=-1
		elif lifted and lowered_at<0:
			lowered_at=Time.get_ticks_msec()
		_pose(previous.distance_to(cursor)*.044/maxf(1.,rack[held].radius))
		return
	cursor=at
	if dragging==CUP:
		_place_cup()
		if _edge(at):_carry()
	queue_redraw()

func _left(at:Vector2,down:bool) -> bool:
	if down:
		if carrying:return true
		if _grip().distance_to(at)>37. and cursor.distance_to(at)>20.:return false
		_offset=cursor-at
		_resume=at
		carrying=true
		move(at)
		return true
	if not carrying:return false
	move(at)
	if held<0:return true
	if work.pressed>=0:work._up(held)
	if not lifted or (_progress()>=1. and _settled):
		if lifted:get_tree().call_group("rro_audio","play_effect","glass_load")
		work.finish_step()
	else:
		carrying=false
		returning=true
		_raised*=1.-_progress()
		lowered_at=-1
		aimed=false
		work.hint.text=bottle_hint()
		work._message("Drag back to the bottle outline. Hold steady before releasing.")
		queue_redraw()
	return true

func handle(event:InputEvent) -> bool:
	if not work.camera.settled or not work.active:return false
	if event is InputEventMouseMotion:
		if carrying or dragging:
			move(_local(event.position))
			return true
		var over:=-1 if held>=0 else _hit(_local(event.position))
		if over!=hover:
			hover=over
			queue_redraw()
		return false
	if not event is InputEventMouseButton:return false
	var at:=_local(event.position)
	if event.button_index==MOUSE_BUTTON_RIGHT and held>=0:
		if not carrying or returning:return true
		if event.pressed:
			# The UI around the counter is not part of the drag surface.
			if not Rect2(340,152,910,542).has_point(at):return true
			move(at)
			if held<0:return true
			if aimed:
				work._down(held)
				move(at)
			else:work._message("Aim inside the ring before pouring.")
		elif work.pressed>=0:work._up(held)
		return true
	if event.button_index!=MOUSE_BUTTON_LEFT:return false
	if held>=0:return _left(at,event.pressed)
	if rack and event.pressed:
		var i:=_hit(at)
		if i<0:return false
		if work.can_pick(i):
			held=i
			carrying=true
			hover=-1
			home=rack[i].label
			cursor=at
			get_tree().call_group("rro_audio","play_effect","glass_load")
			move(at)
		elif work.pours.any(func(p):return p.id==work.order[i].id):
			work._message("Already poured "+str(work.order[i].label)+". Use Redo to start over.")
		return true
	if not complete or work.keep.disabled:return false
	if event.pressed:
		if dragging:return true
		if staged and pad_at(at)==slot:
			dragging=staged
			staged=0
			slot=0
		elif not (staged&CUP) and glass.distance_to(at)<58.:dragging=CUP
		elif not work.active.get("openPour") and not (staged&TICKET) and ticket.distance_to(at)<48.:dragging=TICKET
		else:return false
		move(at)
		_place_cup()
		return true
	if not dragging:return false
	var piece:=dragging
	dragging=0
	var drop:=pad_at(at)
	if piece==CUP and work.camera.on_tool("sink",event.position):
		work._drain()
		return true
	if piece==CUP and (_edge(at) or Hand.hit(hand,at)):
		_carry()
		return true
	if drop and blocked.has(drop):
		work._message("Spot %d is occupied."%drop)
	elif drop and slot and drop!=slot:
		work._message("Match the %s on pad %d."%["glass" if staged==CUP else "ticket",slot])
	elif drop:
		slot=drop
		staged|=piece
		get_tree().call_group("rro_audio","play_effect","glass_load" if piece==CUP else "paper")
		if staged==(CUP|TICKET) or (work.active.get("openPour") and staged==CUP):destination="pass"
	elif piece==CUP and guest.has_area() and guest.has_point(at):
		destination="guest"
	else:
		work._message("Drop on a numbered pad." if piece==TICKET else "Drag the glass to your hand or a numbered pad.")
	_place_cup()
	queue_redraw()
	if destination:work._keep()
	return true

func _tag(box:Rect2,caption:String,selected:bool=false) -> void:
	draw_style_box(UI.box(SEA if selected else NAVY,MINT if selected else GOLD,11,2),box)
	draw_string(face,box.position+Vector2(0,box.size.y*.5+6),caption,HORIZONTAL_ALIGNMENT_CENTER,box.size.x,17,PAPER)

func breaking(delta:float) -> bool:
	if _age<=0.:return false
	_age=maxf(0.,_age-delta)
	queue_redraw()
	return _age>0.

func _draw_break() -> void:
	# One short burst centred on the actual contact, no per-fragment nodes.
	var t:=BREAK_TIME-_age
	var alpha:=smoothstep(0.,.28,_age)
	var flash:=1.-smoothstep(0.,.21,t)
	draw_circle(_spark,16.+90.*t,Color(PAPER,flash),false,1.+5.*flash,true)
	for i in 26:
		var theta:=i*2.4
		var speed:=110.+(i*43)%135
		var p:=_spark+Vector2(cos(theta)*speed,sin(theta)*speed-90.)*t+Vector2.DOWN*630.*t*t
		if i%3==0:
			draw_circle(p,2.5+i%4,Color(_spill,alpha),true,-1.,true)
			draw_circle(p-Vector2.ONE,1.,Color(PAPER,alpha),true,-1.,true)
			continue
		var side:=Vector2.from_angle(theta+t*(9.-i))*(3.+i%4)
		var tip:=side.orthogonal()*(1.+i%3)
		draw_colored_polygon(PackedVector2Array([p-side,p+side,p+tip]),Color(Color("78bfc9") if i%2 else Color("cfedec"),alpha))
		draw_line(p-side,p+tip,Color(PAPER,alpha),1.5,true)

func _draw() -> void:
	if _age>0.:
		_draw_break()
		return
	if work.operation=="break":return
	for i in rack.size():
		if i==held:continue
		var pos:Vector2=rack[i].label
		var label:String=work.order[i].label
		var used:bool=work.pours.any(func(p):return p.id==work.order[i].id)
		var color:=MINT if used else GOLD if hover==i else PAPER
		draw_circle(pos,16,SEA if hover==i else NAVY,true,-1,true)
		draw_circle(pos,16,color,false,2.,true)
		draw_string(face,pos+Vector2(-16,6),str(i+1),HORIZONTAL_ALIGNMENT_CENTER,32,17,color)
		if i==hover:
			var caption:=label+("   ·   Poured" if used else "   ·   Drag")
			var width:=face.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+24.
			_tag(Rect2(clampf(pos.x-width*.5,330.,1260.-width),rack[i].cap.y-57,width,38),caption,not used)
	if held>=0:
		var color:=MINT if aimed else GOLD
		if not returning:
			draw_polyline(opening,color,3.,true)
			draw_circle(cursor,5.,NAVY,true,-1,true)
			draw_circle(cursor,3.,color,true,-1,true)
		if lifted and held<rack.size():
			var shape:Dictionary=rack[held]
			for link:Array in [[shape.base,shape.body,shape.radius],[shape.body,shape.cap,shape.radius*.53]]:
				draw_line(link[0],link[1],Color(GOLD,.27),link[2]*2.,true)
				draw_circle(link[0],link[2],Color(GOLD,.24),true,-1.,true)
				draw_circle(link[1],link[2],Color(GOLD,.24),true,-1.,true)
			draw_circle(home,SLOT_RADIUS,NAVY,true,-1,true)
			draw_circle(home,SLOT_RADIUS,GOLD,false,2.,true)
			draw_string(face,home+Vector2(-16,6),str(held+1),HORIZONTAL_ALIGNMENT_CENTER,32,17,PAPER)
			if lowered_at>=0:draw_arc(home,SLOT_RADIUS,-PI*.5,-PI*.5+TAU*_progress(),36,MINT,4.,true)
		if work.camera.motion.contact>=0:
			var touch:=_local(work.camera.anchor(work.camera.motion.point))
			draw_circle(touch,14.,Color("ff9976"),false,3.,true)
			draw_circle(touch,5.,PAPER,true,-1.,true)
		if not carrying:draw_circle(_grip(),33.,MINT,false,3.,true)
		var corner:=(cursor+Vector2(-101,62)).clamp(Vector2(330,70),Vector2(1060,850))
		_tag(Rect2(corner,Vector2(202,36)),str(work.order[held].label),aimed)
	if not complete or work.keep.disabled:return
	var unticketed:bool=work.active.get("openPour",false)
	var seat:="" if unticketed else "%s  ·  Seat %d"%[work.active.tableLabel,int(work.active.seat)]
	var over:=pad_at(cursor) if dragging else 0
	for i in pads.size():
		var center:=pads[i]
		var taken:=blocked.has(i+1)
		var selected:=slot==i+1 or over==i+1
		var ink:=Color("f68f70") if taken or (slot and i+1!=slot and over==i+1) else MINT if selected else PAPER
		var radius:=_radius(i)
		draw_arc(center,radius,0,TAU,32,ink,3 if selected else 1.25,true)
		draw_circle(center,10.,NAVY,true,-1,true)
		draw_string(face,center+Vector2(-10,5),str(i+1),HORIZONTAL_ALIGNMENT_CENTER,20,14,ink)
	if guest.has_area():
		var serving:=dragging==CUP and guest.has_point(cursor)
		draw_arc(guest.get_center(),35,0,TAU,48,MINT if serving else PAPER,2,true)
		_tag(Rect2(guest.get_center()-Vector2(74,74),Vector2(148,32)),seat,serving)
	if dragging!=TICKET:
		Hand.draw(self,hand,face,dragging==CUP and Hand.hit(hand,cursor))
	if dragging==CUP:
		var draining:bool=work.camera.on_tool("sink",_world(cursor))
		_tag(Rect2(596,789,408,38),"Release to empty the glass" if draining else "Drop on your hand or a free pad",true)
	for item in [CUP,TICKET]:
		if (staged&item) or item==dragging or (item==TICKET and (unticketed or work._slots()<=0)):continue
		var center:=glass if item==CUP else ticket
		draw_arc(center,54,0,TAU,48,GOLD,2,true)
		_tag(Rect2(center+Vector2(-68,57),Vector2(136,34)),"Drag glass" if item==CUP else "Drag ticket")
	if dragging==TICKET:
		var pos:=cursor+Vector2(0,-55)
		var rect:=Rect2(pos-Vector2(82,41),Vector2(164,82))
		draw_style_box(UI.box(PAPER,Color("d6c3a3"),4,1),rect)
		draw_string(face,pos+Vector2(-77,-15),seat,HORIZONTAL_ALIGNMENT_CENTER,154,16,SEA)
		draw_dashed_line(pos-Vector2(72,6),pos+Vector2(72,-6),SEA,1,5)
		draw_string(face,pos+Vector2(-77,15),str(work.active.label),HORIZONTAL_ALIGNMENT_CENTER,154,15,NAVY)
		for x in 28:draw_line(pos+Vector2(-54+4*x,23),pos+Vector2(-54+4*x,32),NAVY,1+x%3)
