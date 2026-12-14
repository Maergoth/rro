extends Control
## A guest uses the furniture's actual chair and the same dishes as the runner.
## Lock the chair for the visit. A server crossing the room must not move the camera.
const UI:=preload("res://scripts/atlas_ui.gd")
const REST:=-.335
var room
var view
var actor
var seated:=false
var at_table:=true
var switch: Button
var chair: Dictionary={}
var aim:=Transform3D.IDENTITY
var yaw:=0.
var pitch:=REST
var setting:=Node3D.new()
var plate:=MeshInstance3D.new()
var glass:=MeshInstance3D.new()
var ceiling:=MeshInstance3D.new()
var glove:=MeshInstance3D.new()
var handoff:Dictionary={}
var delivered:={"drink":-1,"food":-1}

func setup(floor_view) -> void:
	room=floor_view
	view=room.iso
	view.guest_view=self
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	switch=UI.button(self,Rect2(0,0,162,42),"",toggle,17)
	switch.set_anchors_preset(PRESET_BOTTOM_LEFT)
	switch.offset_left=16.
	switch.offset_right=178.
	switch.offset_top=-58.
	switch.offset_bottom=-16.
	switch.focus_mode=FOCUS_NONE
	UI.skin(switch,Color("102b39f0"),Color("7ed6c4"),Color("17615e"),21)
	view.room.add_child(setting)
	view.room.add_child(ceiling)
	ceiling.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ceiling.hide()
	setting.add_child(plate)
	setting.add_child(glass)
	setting.add_child(glove)
	glove.hide()
	setting.hide()
	switch.hide()
	refresh(room.snapshot)

static func _chair(view,table: String, booking: Dictionary) -> Dictionary:
	# Favour a long sight line through the dining room, with a bonus for
	# looking at the service aisle. Do not track staff after the first frame.
	var best:=-INF
	var selected:={}
	var stations: Array=view.coworkers.stations.get("pass",[])+view.coworkers.stations.get("service-station",[])
	for i in booking.entry.seats.size():
		if booking.entry.id=="banquette" and i in [1,4]:continue # between the two tables
		var seat: Dictionary=booking.entry.seats[i]
		var anchor: Transform3D=booking.model.transform*Transform3D(view.library.facing(seat),view.library.hip(seat))
		var front:=anchor.basis.z.normalized()
		var center:=Vector3(view.map_size.x*.5,0,view.map_size.y*.5)-anchor.origin
		var score:=front.dot(center.normalized())
		var distance:=9.
		for segment in view.walls:
			if segment[2]:continue # cutaway divider, below seated eye level
			var wall: Node3D=segment[0]
			var normal: Vector3=segment[1]
			var dot:=front.dot(normal)
			if dot>.5:
				var depth: float=(wall.position-anchor.origin).dot(normal)/dot
				if depth>0.:distance=minf(depth,distance)
		score+=minf(5.,distance)*.42
		for station in stations:
			var toward:Vector3=view.placed[station].position-anchor.origin
			score+=maxf(0.,front.dot(toward.normalized()))*.45
		if score>best:
			best=score
			selected={"table":table,"seat":i,"model":booking.model,"trainer":false,"meal":false}
	return selected

static func unseat(view,entry:Dictionary) -> void:
	if not entry.has("seat"):return
	var old:Dictionary=entry.seat
	if is_instance_valid(old.model) and view.diners.tables.has(old.table):
		view.diners._move_chair(view,old,0.)
	# A remote presence has no route from the chair to its entrance point.
	# Never interpolate a walking guest straight through the dining tables.
	entry.actor.position=entry.goal
	entry.actor.show()
	entry.erase("seat")

# Place the actual player rig on both sides of a visit. The guest's
# presence coordinates describe the entrance, not a second standing diner.
static func seat_players(view,data:Dictionary) -> void:
	var bookings:={}
	for party in data.get("parties",[]):
		if party.get("kind")=="player" and party.get("guestCharacterId"):
			bookings[party.guestCharacterId]=party
	var visit=data.get("visit")
	for person in data.get("presences",[]):
		var entry:Dictionary=view.actors[person.characterId]
		if person.get("kind")!="guest":
			unseat(view,entry)
			continue
		var party:Dictionary=bookings.get(person.characterId,{})
		var table:="" if party.get("state")=="waiting" else str(party.get("tableObjectId",""))
		if visit and (visit.get("partyId")==party.get("id") or (is_instance_valid(view.guest_view) and view.guest_view.room.local_id==person.characterId)):
			table="" if visit.stage in ["seating","paid","closed"] else str(visit.get("tableObjectId",""))
		var booking:Dictionary=view.diners.tables.get(table,{})
		if entry.has("seat") and (table!=entry.seat.table or not is_instance_valid(entry.seat.model) or entry.seat.model!=booking.get("model")):
			unseat(view,entry)
		if booking.is_empty() or not is_instance_valid(booking.model):continue
		if not entry.has("seat"):
			var selected:=_chair(view,table,booking)
			if selected.is_empty():continue
			entry.seat=selected
			selected.actor=entry.actor
			view.diners._move_chair(view,selected,booking.entry.seats[selected.seat].park)
		var g:Dictionary=entry.seat
		var seat:Dictionary=booking.entry.seats[g.seat]
		g.aim=booking.model.transform*Transform3D(view.library.facing(seat),view.library.hip(seat))
		g.actor.position=g.aim.origin
		g.actor.rotation.y=g.aim.basis.get_euler().y
		g.meal=int(party.get("platesOnTable",0))>0

func _leave() -> void:
	_finish_handoff()
	if is_instance_valid(actor):actor.show()
	actor=null
	chair={}
	seated=false
	setting.hide()
	switch.hide()
	_overhead()

func refresh(data: Dictionary) -> void:
	room.status_3d.hide()
	for worker in view.actors.values():
		for part in worker.actor.get_children():
			if part is Label3D:part.no_depth_test=false
	var visit=data.get("visit")
	var next:Dictionary=view.actors.get(room.local_id,{}).get("seat",{}) if visit else {}
	if seated and not is_same(chair,next):_leave()
	if next.is_empty():
		if visit and view.actors.has(room.local_id):
			view.actors[room.local_id].actor.visible=visit.stage not in ["closed","paid"]
		return
	chair=next
	actor=chair.actor
	aim=chair.aim
	var returning:=not seated
	if not seated:
		seated=true
		if room.last_sent_direction!=Vector2.ZERO:
			room.last_sent_direction=Vector2.ZERO
			room.movement_input.emit(Vector2.ZERO)
		yaw=0.
		pitch=REST
		switch.show()
		setting.show()
		_view()
	setting.transform=aim
	# An order appears only on delivery. A new order leaves the old course
	# in place until a replacement actually arrives.
	var meal: Dictionary={}
	var drink: Dictionary={}
	var arrivals:={"drink":-1,"food":-1}
	for i in visit.get("lines",[]).size():
		var line:Dictionary=visit.lines[i]
		if not line.get("delivered") or line.get("refunded"):continue
		arrivals["drink" if line.course=="drink" else "food"]=i
		if line.course=="drink":drink=line
		else:meal=line
	var center:Vector3=aim.affine_inverse()*chair.model.position
	var glass_side:=1. if center.x>.1 else -1.
	plate.visible=not meal.is_empty()
	glass.visible=not drink.is_empty()
	if plate.visible:
		if handoff.get("item")!=plate:plate.position=Vector3(0,.755,.483)
		plate.mesh=view.serving_trays.serving({"menuId":meal.get("slot",meal.id),"side":str(meal.get("sideSlot",meal.get("side","")))})
	if glass.visible:
		if handoff.get("item")!=glass:glass.position=Vector3(glass_side*.212,.755,.55)
		glass.mesh=view.serving_trays._glass(drink.get("slot",drink.id))
	# Reconnecting to a half-eaten meal or replaying the same snapshot
	# never summons a second hand. Bring a new drink from the free side.
	if not returning and at_table and absf(yaw)<.48:
		if arrivals.food>delivered.food:_deliver(plate,-glass_side)
		elif arrivals.drink>delivered.drink:_deliver(glass,glass_side)
	delivered=arrivals
	chair.meal=plate.visible
	if is_instance_valid(actor):actor.visible=not at_table
	if at_table:camera()

func _glove(drink:bool) -> ArrayMesh:
	# Fitted white service glove and cuff. Its origin is the point of
	# contact, at the rim of a plate or the grip around a tumbler.
	var art=view.serving_trays
	var key:="drink-grip" if drink else "plate-grip"
	if art.meshes.has(key):return art.meshes[key]
	art._start()
	var turn:=Vector3(0.,0.,-1.26)
	art._part("bowl",Vector3(.68,.215,0),Vector3(.089,.61,.089),"284059",turn)
	art._part("disk",Vector3(.125,.036,0),Vector3(.053,.039,.053),"eae4d0",turn)
	art._part("disk",Vector3(.17,.051,0),Vector3(.063,.004,.063),"d99d47",turn)
	art._part("ball",Vector3(.115,.056,-.049),Vector3.ONE*.009,"cb9146")
	var palm:=Vector3(.047,.042,.032) if drink else Vector3(.048,.024,.043)
	art._part("ball",Vector3(.087,.023,0),Vector3(.044,.034,.038),"ddd4bf",Vector3(0,0,.32))
	art._part("ball",Vector3(.051,.012,0),palm,"f1e8d5",Vector3(0,0,.32))
	for i in 4:
		var p:=Vector3(.009,.017*i-.02,.033) if drink else Vector3(.013,-.007,(i-1.5)*.019)
		art._part("ball",p,Vector3(.046-.002*i,.011,.011),"e6d9c8",Vector3(0,.36 if drink else 0.,.18))
	art._part("ball",Vector3(.036,.019,-.026),Vector3(.029,.018,.02),"f2e6ce")
	art._part("ball",Vector3(.003,.018,-.036 if drink else -.022),Vector3(.048,.013,.015),"fff3dd",Vector3(0,-.36,-.09))
	return art._finish(key)

func _deliver(item:MeshInstance3D,side:float) -> void:
	_finish_handoff()
	handoff={"item":item,"at":item.position,"side":side,"elapsed":0.,"down":false}
	glove.mesh=_glove(item==glass)
	glove.scale=Vector3(side,1,1)
	glove.show()
	_process(0.)

func _finish_handoff() -> void:
	if handoff:handoff.item.position=handoff.at
	glove.hide()
	handoff={}

func _process(delta:float) -> void:
	if handoff.is_empty():return
	var age:float=handoff.elapsed+delta
	handoff.elapsed=age
	var side:float=handoff.side
	var drink:bool=handoff.item==glass
	var approach:=1.-smoothstep(0.,.64,age)
	var withdraw:=smoothstep(.72,1.17,age)
	var offset:=Vector3(side*.95*approach,.18*approach+.058*sin(PI*approach),.08*approach)
	handoff.item.position=handoff.at+offset
	glove.position=handoff.item.position+Vector3(side*(.043 if drink else .147),.089 if drink else .022,0.)
	glove.position+=Vector3(side*withdraw,.22*withdraw,.035*withdraw)
	if age>=.64 and not handoff.down:
		handoff.down=true
		get_tree().call_group("rro_audio","play_effect","glass" if drink else "ceramic")
	if age>=1.17:_finish_handoff()

func hide_floor_markers() -> void:
	# The line count and inspection route are staff information. The actual
	# diners waiting in line and the inspector remain in the room.
	for g in view.diners.guests.values():
		if g.special:
			g.sign.hide()
			g.stem.hide()
	if view.diners.inspector:
		view.diners.inspector.sign.hide()
		view.diners.inspector.stem.hide()

func _overhead() -> void:
	_finish_handoff()
	ceiling.hide()
	view.lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	view.lens.keep_aspect=Camera3D.KEEP_WIDTH
	view.lens.near=.05
	view.refresh_camera()

func _ceiling() -> void:
	# A non-shadowing ceiling closes the cutaway above eye level without
	# darkening the room or hiding the floor in the overhead view.
	var half:Vector2=view.map_size*.5
	var art:=preload("res://scripts/service_props.gd").new()
	art._start()
	art._part("box",Vector3(half.x,.026,half.y),Vector3(half.x+.04,.03,half.y+.04),"ebd7af")
	for i in range(1,ceili(half.x)):
		art._part("box",Vector3(2.*i,-.028,half.y),Vector3(.053,.031,half.y),"925436")
	for lamp in view.overhead:
		var p:=Vector3(lamp.position.x,-.043,lamp.position.z)
		art._part("disk",p,Vector3(.18,.024,.18),"b57a38")
		art._part("disk",p+Vector3.DOWN*.026,Vector3(.156,.009,.156),"ffedbc")
	ceiling.mesh=art._finish("ceiling")
	ceiling.position=Vector3.UP*view.WALL_HEIGHT

func _view() -> void:
	if is_instance_valid(actor):actor.visible=not at_table
	switch.text="V    Isometric" if at_table else "V    Table view"
	switch.tooltip_text="Drag to look around. Home centers your view." if at_table else "Return to your seat."
	view.is_panning=false
	if at_table:
		if not ceiling.mesh:_ceiling()
		ceiling.show()
		camera()
	else:_overhead()

func toggle() -> void:
	if not seated or room.visits_blocked:return
	at_table=not at_table
	_view()

func camera() -> void:
	var lens:Camera3D=view.lens
	lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	lens.keep_aspect=Camera3D.KEEP_HEIGHT
	lens.fov=72.
	lens.near=.035
	lens.position=aim*Vector3(0,1.16,-.045)
	lens.rotation=Vector3(pitch,atan2(-aim.basis.z.x,-aim.basis.z.z)+yaw,0.)
	for segment in view.walls:segment[0].visible=true
	view.renderer.strokes.set_shader_parameter("key_direction",lens.basis.inverse()*view.sunlight.basis.z)

func _turn(x:float,y:float) -> void:
	yaw=clampf(yaw+x,-1.32,1.32)
	pitch=clampf(pitch+y,-1.08,.17)
	if handoff and absf(yaw)>=.48:_finish_handoff()
	camera()

func key_input(code:int) -> bool:
	if not seated:return false
	if code==KEY_V:
		toggle()
		return true
	if not at_table:return false
	match code:
		KEY_Q:_turn(.24,0)
		KEY_E:_turn(-.24,0)
		KEY_HOME:
			yaw=0.
			pitch=REST
			camera()
		_:return false
	return true

func look_input(event:InputEvent) -> bool:
	if not seated or not at_table:return false
	if event is InputEventMouseMotion and event.button_mask&(MOUSE_BUTTON_MASK_LEFT|MOUSE_BUTTON_MASK_MIDDLE):
		_turn(-event.relative.x*.004,-event.relative.y*.004)
		return true
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT:return false
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_turn(0.,.075 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -.075)
		return true
	return false
