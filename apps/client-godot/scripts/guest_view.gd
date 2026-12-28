extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## A guest uses the furniture's actual chair and the same dishes as the runner.
## The booking survives a walk. Only a confirmed seat transition moves the camera.
signal play_requested(object_id:String,sku:String)
const Games=preload("res://scripts/parlor_art.gd")
var games:Array[Dictionary]=[]
signal seat_requested(payload:Dictionary)
var walking:=false
var seat_button:Button
var guidance:Label
var goal:=Vector3.INF
var guide_from:=Vector3.INF
var guide_to:=Vector3.INF
var guide_label:=""
var attention:=preload("res://scripts/dining_call.gd").new()
var next_request:=0
const Walking=preload("res://scripts/local_walk.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const REST:=-.335
var room
var view
var actor
var seated:=false
var chair: Dictionary={}
var aim:=Transform3D.IDENTITY
var yaw:=0.
var pitch:=REST
var setting:=Node3D.new()
var plate:=MeshInstance3D.new()
const Glass=preload("res://scripts/table_glass.gd")
var glass:=Glass.new()
var carrier:Dictionary={}
var handoff:Dictionary={}
var face_name:=preload("res://scripts/face_hint.gd").new()
var reply:=preload("res://scripts/dining_reply.gd").new()
var delivered:={"drink":-1,"food":-1}

func setup(floor_view) -> void:
	room=floor_view
	view=room.iso
	view.guest_view=self
	mouse_filter=MOUSE_FILTER_IGNORE
	add_child(face_name)
	add_child(reply)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	view.room.add_child(setting)
	setting.add_child(plate)
	setting.add_child(glass)
	setting.hide()
	view.is_panning=false
	seat_button=UI.button(self,Rect2(0,0,180,37),"",toggle_seat)
	seat_button.name="GuestSeat"
	guidance=Label.new()
	add_child(guidance)
	guidance.set_anchors_preset(PRESET_BOTTOM_LEFT)
	guidance.offset_left=20
	guidance.offset_top=-94
	guidance.offset_bottom=-60
	guidance.offset_right=460
	guidance.add_theme_font_override("font",UI.font(720))
	guidance.add_theme_font_size_override("font_size",17)
	guidance.add_theme_constant_override("outline_size",5)
	guidance.add_theme_color_override("font_outline_color",Color("102b39"))
	guidance.mouse_filter=MOUSE_FILTER_IGNORE
	guidance.hide()
	add_child(attention)
	seat_button.focus_mode=FOCUS_NONE
	seat_button.set_anchors_preset(PRESET_BOTTOM_LEFT)
	seat_button.offset_left=18
	seat_button.offset_top=-58
	seat_button.offset_bottom=-19
	seat_button.offset_right=212
	seat_button.add_theme_font_size_override("font_size",15)
	UI.skin(seat_button,Color("211c19c9"),Color.TRANSPARENT,Color("453524"),16)
	refresh(room.snapshot)

static func _chair(view,table: String, booking: Dictionary,approaches:Array=[],excluded:=-1) -> Dictionary:
	# Favour a long sight line through the dining room, with a bonus for
	# looking at the service aisle. Do not track staff after the first frame.
	var best:=-INF
	var selected:={}
	var stations: Array=view.coworkers.stations.get("pass",[])+view.coworkers.stations.get("service-station",[])
	for i in booking.entry.seats.size():
		if i==excluded:continue
		var seat: Dictionary=booking.entry.seats[i]
		var anchor: Transform3D=booking.model.transform*Transform3D(view.library.facing(seat),view.library.hip(seat))
		var front:=anchor.basis.z.normalized()
		var center:=Vector3(view.map_size.x*.5,anchor.origin.y,view.map_size.y*.5)-anchor.origin
		var score:=front.dot(center.normalized())
		var distance:=9.
		for segment in view.walls:
			if segment[2]:continue # cutaway divider, below seated eye level
			var wall: Node3D=segment[0]
			if absf(wall.position.y-anchor.origin.y)>1.7:continue
			var normal: Vector3=segment[1]
			var dot:=front.dot(normal)
			if dot>.5:
				var depth: float=(wall.position-anchor.origin).dot(normal)/dot
				if depth>0.:distance=minf(depth,distance)
		score+=minf(5.,distance)*.42
		for station in stations:
			var toward:Vector3=view.placed[station].position-anchor.origin
			if absf(toward.y)>1.7:continue
			score+=maxf(0.,front.dot(toward.normalized()))*.45
		# Match the server's preferred approach without tracking their
		# movement or taking the camera away from a guest looking around.
		var bearing:=0.
		if approaches:
			var point:Dictionary=approaches[0]
			var local:=anchor.affine_inverse()*Vector3(point.x*.5,point.get("elevation",0.),point.y*.5)
			bearing=atan2(local.x,local.z)
			score-=absf(bearing)*6.+local.length()*.4
		if score>best:
			best=score
			selected={"table":table,"seat":i,"model":booking.model,"trainer":false,"meal":false,
				"bearing":clampf(bearing*.6,-.59,.59)}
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
	if entry.has("call_sign"):entry.call_sign.hide()
	entry.erase("seat")

# Local guests, nearby observers and a runner placing the order all need
# the same point on the tabletop, including booths and the raised bar.
static func positions(place:Dictionary) -> Dictionary:
	var reach:=float(place.get("reach",0.))
	var side:=1. if (place.aim.affine_inverse()*place.model.position).x>.1 else -1.
	var cup:=Vector3(.17,.755,reach+.04) if reach>0. else Vector3(side*.212,.755,.55)
	var plate_basis:=Basis.IDENTITY.scaled(Vector3.ONE*(.76 if reach>0. else 1.))
	return {"plate":Transform3D(plate_basis,Vector3(0,.755,reach if reach>0. else .483)),
		"drink":Transform3D(Basis.IDENTITY,cup)}

static func _select(view,table:String,booking:Dictionary,points:Array,number:int) -> Dictionary:
	var selected:=_chair(view,table,booking,points)
	# Keep the host's chair reserved across walks and presence reordering.
	if number==2 and selected:selected=_chair(view,table,booking,points,int(selected.seat))
	return selected

static func _clear_place(props:Dictionary) -> void:
	for kind in ["plate","drink"]:
		if is_instance_valid(props.get(kind)):props[kind].free()
	props.clear()

static func _visitor_places(view,data:Dictionary) -> void:
	# Keep these separate from the player rig. An absent companion can
	# still have a meal, and reconnects can arrive without any presences.
	var places:Dictionary=view.diners.visitor_places
	var seen:={}
	var visit=data.get("visit")
	for party in data.get("parties",[]):
		if party.get("kind")!="player" or party.get("state")=="waiting":continue
		var table:=str(party.get("tableObjectId",""))
		var booking:Dictionary=view.diners.tables.get(table,{})
		if not is_instance_valid(booking.get("model")):continue
		var meals:Array=party.get("servedMeals",[])
		var cups:Array=party.get("servedDrinks",[])
		var patrons:={}
		if party.get("guestCharacterId"):patrons[1]=party.guestCharacterId
		for diner in party.get("guestSeats",[]):patrons[int(diner.seat)]=diner.characterId
		for i in maxi(meals.size(),cups.size()):
			var meal=meals[i] if i<meals.size() else null
			var cup=cups[i] if i<cups.size() else null
			if not meal and not cup:continue
			var id=patrons.get(i+1)
			var place:Dictionary=view.actors.get(id,{}).get("seat",{})
			# A seated local player has interactive versions used for bites and sips.
			if place and visit and id==view.mirrors.viewer_id and visit.get("partyId")==party.id:continue
			var key:=str(party.id)+"/"+str(i)
			if not place:
				var points:Array=data.layout.get("interactionPoints",{}).get(table,[])
				place=_select(view,table,booking,points,i+1)
				if not place:continue
				var seat:Dictionary=booking.entry.seats[place.seat]
				place.reach=seat.get("reach",0.)
				place.aim=booking.model.transform*Transform3D(view.library.facing(seat),view.library.hip(seat))
			seen[key]=true
			if not places.has(key):places[key]=place.get("props",{})
			var props:Dictionary=places[key]
			var offset:=positions(place)
			if meal:
				if not is_instance_valid(props.get("plate")):
					props.plate=MeshInstance3D.new()
					view.room.add_child(props.plate)
				props.plate.transform=place.aim*offset.plate
				var signature:=hash(meal)
				if not props.plate.mesh or props.get("recipe")!=signature:
					props.plate.mesh=view.serving_trays.serving(meal)
					props.recipe=signature
			if is_instance_valid(props.get("plate")):props.plate.visible=meal!=null
			if cup:
				if not is_instance_valid(props.get("drink")):
					props.drink=Glass.new()
					view.room.add_child(props.drink)
				props.drink.transform=place.aim*offset.drink
				props.drink.rest=props.drink.transform
				props.drink.fill_with(cup.id,cup,int(data.get("serverTime",0)),view.serving_trays)
			if is_instance_valid(props.get("drink")):props.drink.visible=cup!=null
	for key in places.keys():
		if seen.has(key):continue
		_clear_place(places[key])
		places.erase(key)

# Place the actual player rig on both sides of a visit. The guest's
# presence coordinates describe the entrance, not a second standing diner.
static func seat_players(view,data:Dictionary) -> void:
	var bookings:={}
	var seat_numbers:={}
	for worker in data.get("trainingTables",[]):
		bookings[worker.characterId]=worker
	for party in data.get("parties",[]):
		if party.has("guestSeats"):
			for diner in party.guestSeats:
				bookings[diner.characterId]=party
				seat_numbers[diner.characterId]=int(diner.seat)
		elif party.get("kind")=="player" and party.get("guestCharacterId"):
			bookings[party.guestCharacterId]=party
	var visit=data.get("visit")
	for person in data.get("presences",[]):
		var entry:Dictionary=view.actors[person.characterId]
		if person.get("kind")!="guest" and not bookings.has(person.characterId):
			unseat(view,entry)
			continue
		var party:Dictionary=bookings.get(person.characterId,{})
		var table:="" if party.get("state")=="waiting" else str(party.get("tableObjectId",""))
		if visit and person.get("kind")=="guest" and (visit.get("partyId")==party.get("id") or (is_instance_valid(view.guest_view) and view.guest_view.room.local_id==person.characterId)):
			table="" if visit.stage in ["seating","paid","closed"] else str(party.get("tableObjectId",visit.get("tableObjectId","")))
		if person.get("awayFromTable",false):table=""
		var booking:Dictionary=view.diners.tables.get(table,{})
		if entry.has("seat") and (table!=entry.seat.table or not is_instance_valid(entry.seat.model) or entry.seat.model!=booking.get("model")):
			unseat(view,entry)
		if booking.is_empty() or not is_instance_valid(booking.model):continue
		if not entry.has("seat"):
			var points:Array=data.get("layout",{}).get("interactionPoints",{}).get(table,[])
			var selected:=_select(view,table,booking,points,seat_numbers.get(person.characterId,1))
			if selected.is_empty():continue
			entry.seat=selected
			selected.actor=entry.actor
			view.diners._move_chair(view,selected,booking.entry.seats[selected.seat].park)
		var g:Dictionary=entry.seat
		var seat:Dictionary=booking.entry.seats[g.seat]
		var call:Dictionary=person.get("tableCall",{})
		g.call=0 if call.has("answered") else int(call.get("level",0))
		if entry.has("call_sign"):entry.call_sign.visible=false
		if g.call and person.characterId!=view.mirrors.viewer_id:
			if not entry.has("call_sign"):
				var call_label:=Label3D.new()
				entry.actor.add_child(call_label)
				call_label.position.y=1.52/view.ACTOR_SCALE
				call_label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
				call_label.pixel_size=.0018/view.ACTOR_SCALE
				call_label.font=UI.font(735)
				call_label.font_size=35
				call_label.outline_size=9
				entry.call_sign=call_label
			var badge:Label3D=entry.call_sign
			badge.text=["","Wave","Excuse me","Need help!"][g.call]
			badge.modulate=preload("res://scripts/dining_call.gd").COLORS[g.call-1]
			badge.show()
		g.reach=seat.get("reach",0.)
		g.aim=booking.model.transform*Transform3D(view.library.facing(seat),view.library.hip(seat))
		g.actor.position=g.aim.origin
		g.actor.rotation.y=g.aim.basis.get_euler().y
		g.meal=int(party.get("platesOnTable",0))>0
		if party.get("kind")=="player":
			var index:=int(seat_numbers.get(person.characterId,1))-1
			var place_key:=str(party.id)+"/"+str(index)
			g.props=view.diners.visitor_places.get(place_key,g.get("props",{}))
			g.table_meal=party.servedMeals[index] if index<party.get("servedMeals",[]).size() else null
			if party.has("servedMeals"):g.meal=g.table_meal!=null
	_visitor_places(view,data)

func _leave() -> void:
	_finish_handoff()
	reply.reset()
	reply.last_turn=""
	carrier={}
	if is_instance_valid(actor):actor.show()
	actor=null
	chair={}
	seated=false
	setting.hide()
	yaw=0.
	pitch=REST

func refresh(data: Dictionary) -> void:
	for worker in view.actors.values():
		for part in worker.actor.get_children():
			if part is Label3D:part.no_depth_test=false
	var visit=data.get("visit")
	var next:Dictionary=view.actors.get(room.local_id,{}).get("seat",{}) if visit else {}
	games.clear()
	if visit and visit.get("awayFromTable",false):
		for obj in data.layout.get("objects",[]):
			if obj.definitionId not in Games.SIZES or not view.placed.has(obj.id):continue
			var model:Node3D=view.placed[obj.id]
			var dimensions:Array=Games.SIZES[obj.definitionId]
			var extent:=Vector3(dimensions[0]*.5,dimensions[2],dimensions[1]*.5)
			var bounds:AABB=model.transform*AABB(Vector3(-extent.x*.5,0,-extent.z*.5),extent)
			games.append({"id":obj.id,"sku":obj.definitionId,"bounds":bounds})
	var was_walking:=walking
	walking=bool(visit and visit.get("awayFromTable",false))
	var points:Array=data.layout.get("interactionPoints",{}).get(visit.get("tableObjectId",""),[]) if walking else []
	var target:=Vector3.INF
	if points and data.layout.get("site",{}).get("upper",[]):
		var at:Dictionary=points[0]
		target=Vector3(at.x*.5,at.get("elevation",0.),at.y*.5)
	if goal!=target:
		goal=target
		guide_from=Vector3.INF
		guidance.hide()
	if seated and not is_same(chair,next):
		_leave()
	if walking and not was_walking:
		room.look_yaw=view.lens.rotation.y
		pitch=-.12
	seat_button.visible=visit!=null and visit.get("stage","") not in ["seating","paid","closed"]
	var signal_state:Dictionary=room.local_actor.get("tableCall",{})
	attention.sync(seat_button.visible and not walking,signal_state)
	if seat_button.visible:seat_button.text=("Sit at %s"%visit.get("tableLabel","table") if walking else "Stand up")+Bindings.hint("    [F]")
	if next.is_empty():
		if view.actors.has(room.local_id):view.actors[room.local_id].actor.hide()
		camera()
		return
	chair=next
	reply.listen(view,visit,int(data.serverTime))
	if signal_state.has("answered") and not visit.get("takingOrder",false):
		var response:="What can I help you with?"
		if visit.stage=="waiting" and visit.lines:
			response="I’ll check on your "+str(visit.lines.back().label).to_lower()+"."
		elif visit.stage=="settling":response="I’ll check on the bill."
		if visit.get("serverSlotId"):reply._say(view,visit,response,"call/"+str(signal_state.at))
	actor=chair.actor
	aim=chair.aim
	var returning:=not seated
	if not seated:
		seated=true
		if room.last_sent_direction!=Vector2.ZERO:
			room.last_sent_direction=Vector2.ZERO
			room.movement_input.emit(Vector2.ZERO)
		yaw=chair.get("bearing",0.)
		pitch=REST
		setting.show()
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
	# A runner can set down one plate and return with the rest. Show the
	# physical plate immediately. Only a settled visit line enables bites.
	if not meal and chair.get("table_meal"):meal=chair.table_meal
	var offset:=positions(chair)
	plate.visible=not meal.is_empty()
	glass.visible=not drink.is_empty()
	if plate.visible:
		if handoff.get("item")!=plate:plate.transform=offset.plate
		plate.mesh=view.serving_trays.serving(meal)
	if glass.visible:
		if handoff.get("item")!=glass:glass.position=offset.drink.origin
		# Use the served glass's timeline even after a reconnect. The diner’s
		# actual delivered line remains the source of their recipe.
		var details:=drink
		for party in data.get("parties",[]):
			if party.id!=visit.get("partyId"):continue
			var nearest:=INF
			for cup in party.get("servedDrinks",[]):
				if not cup or cup.id!=drink.id or cup.servedAt<drink.get("orderedAt",0):continue
				# Completion is stamped at the input, the visit receipt on
				# the following server tick. Match the closest delivery.
				var gap:=absf(float(cup.servedAt)-float(drink.get("deliveredAt",0)))
				if gap<nearest:
					details=drink.merged(cup)
					nearest=gap
			break
		glass.fill_with(drink.id,details,int(data.get("serverTime",0)),view.serving_trays)
	# Use the previous frame's tray. The server removes its contents in
	# the very snapshot that confirms the handoff.
	if not returning:
		if arrivals.food>delivered.food:_deliver(plate)
		elif arrivals.drink>delivered.drink:_deliver(glass)
	carrier={}
	if visit.get("serverPresent"):
		var worker:Dictionary=view.coworkers.crew.get(visit.get("serverSlotId",""),
			view.actors.get(visit.get("serverCharacterId",""),{}))
		var tray:MeshInstance3D=worker.get("serving")
		if is_instance_valid(tray) and tray.name=="ServingTray" and tray.get_child_count():
			carrier={"actor":worker.actor,"item":tray.get_child(0),"from":tray.get_child(0).global_position}
	delivered=arrivals
	chair.meal=plate.visible
	if is_instance_valid(actor):actor.hide()
	camera()

func _deliver(item:MeshInstance3D) -> void:
	_finish_handoff()
	var end:=item.position
	# If the runner wasn't visible (or the player rejoined), just settle
	# the dish at its own place. Never bring a prop through a wall or seat.
	var start:=end+Vector3.UP*.042
	var runner=carrier.get("actor")
	if is_instance_valid(runner) and runner.is_visible_in_tree() and view.lens.is_position_in_frustum(carrier.from):
		var tray:=setting.to_local(carrier.from)
		if tray.distance_to(end)<1.1 and runner.global_position.distance_to(item.global_position)<1.8:
			start=tray
			handoff.runner=runner
			handoff.side="_L" if runner.to_local(item.global_position).x>0. else "_R"
	handoff.merge({"item":item,"at":end,"from":start,"elapsed":0.,"duration":.58 if handoff.has("runner") else .2})
	item.position=start

func _finish_handoff() -> void:
	if handoff:handoff.item.position=handoff.at
	handoff={}

func toggle_seat() -> void:
	var visit:Dictionary=room.snapshot.get("visit",{})
	if room.visits_blocked or not seat_button.visible or not visit or Time.get_ticks_msec()<next_request:return
	if room.last_sent_direction!=Vector2.ZERO:
		room.movement_input.emit(Vector2.ZERO)
		room.last_sent_direction=Vector2.ZERO
	next_request=Time.get_ticks_msec()+550
	seat_requested.emit({"partyId":visit.partyId,"seated":walking})

# Give a direction to the next turn, not a straight line through floors.
# Reuse the shared aisle graph, recomputing only after a step or a new goal.
func _guide(point:Vector2) -> void:
	if not goal.is_finite():return
	var pos:=Vector3(point.x,room.motion.elevation,point.y)
	guidance.visible=pos.distance_squared_to(goal)>1.
	if not guidance.visible:return
	if pos.distance_squared_to(guide_from)>.12:
		guide_from=pos
		guide_to=goal
		var route:Array[Vector3]=view.diners.aisle_path(pos,goal)
		var previous:=pos
		var distance:=0.
		for waypoint in route:
			distance+=previous.distance_to(waypoint)
			if distance<1.1 or guide_to==goal:guide_to=waypoint
			previous=waypoint
		guide_label="Floor %d   ·   %d m"%[1+roundi(goal.y/3.),maxi(1,ceili(distance))]
	var local:=(guide_to-pos).rotated(Vector3.UP,-room.look_yaw)
	var index:=posmod(roundi(atan2(local.x,-local.z)*4./PI),8)
	guidance.text=["↑","↗","→","↘","↓","↙","←","↖"][index]+"   "+guide_label

func _process(delta:float) -> void:
	if walking:
		var point:Vector2=room.motion.eye_point(room.step_time,delta)*.5
		view.lens.position=Vector3(point.x,room.motion.elevation+Walking.EYE,point.y)
		_guide(point)
	if not room.visits_blocked and get_viewport().gui_get_hovered_control()==room and (not is_instance_valid(room.guest_menu) or room.guest_menu.hover_page<0):
		face_name.track(room,get_local_mouse_position())
	else:face_name.hide()
	if carrier and is_instance_valid(carrier.item):carrier.from=carrier.item.global_position
	if handoff.is_empty():return
	handoff.elapsed+=delta
	var t:=smoothstep(0.,handoff.duration,handoff.elapsed)
	var item:MeshInstance3D=handoff.item
	item.position=handoff.from.lerp(handoff.at,t)
	if is_instance_valid(handoff.get("runner")):
		item.position.y+=.055*sin(PI*t)
		# Drive the actual rig. Its arm solver limits reach at a wide table.
		var worker=handoff.runner
		var side:=1. if handoff.side=="_L" else -1.
		var contact:=Vector3(.043*side,.08,0.) if item==glass else Vector3(.132*side,.012,0.)
		worker.grip(handoff.side,worker.to_local(item.global_position)+contact/view.ACTOR_SCALE,Vector3(-.04*side,-.01,.07))
	if t>=1.:
		get_tree().call_group("rro_audio","play_effect","glass" if item==glass else "ceramic")
		_finish_handoff()

func hide_floor_markers() -> void:
	# The line count and inspection route are staff information. The actual
	# diners waiting in line and the inspector remain in the room.
	for g in view.diners.guests.values():
		if g.special:
			g.sign.hide()
			if g.has("stem"):g.stem.hide()
	if view.diners.inspector:
		view.diners.inspector.sign.hide()
		view.diners.inspector.stem.hide()

func camera() -> void:
	var lens:Camera3D=view.lens
	view.eye_level(true)
	Walking.standing_lens(lens)
	if walking:
		var pos:Vector2=room.motion.position*.5
		lens.position=Vector3(pos.x,room.motion.elevation+Walking.EYE,pos.y)
		lens.rotation=Vector3(pitch,room.look_yaw,0.)
	elif seated:
		lens.position=aim*Vector3(0,Walking.DINING_EYE,-.045)
		lens.rotation=Vector3(pitch,atan2(-aim.basis.z.x,-aim.basis.z.z)+yaw,0.)
	else:
		# Look into the restaurant from the guest's position while waiting.
		var point:Vector2=room.motion.position*.5
		var toward:Vector2=view.map_size*.5-point
		lens.position=Vector3(point.x,room.motion.elevation+Walking.EYE,point.y)
		lens.rotation=Vector3(pitch,atan2(-toward.x,-toward.y)+yaw,0.)
	view.renderer.strokes.set_shader_parameter("key_direction",lens.basis.inverse()*view.sunlight.basis.z)

func _turn(x:float,y:float) -> void:
	if walking:room.look_yaw=wrapf(room.look_yaw+x,-PI,PI)
	else:yaw=clampf(yaw+x,-1.32,1.32)
	pitch=clampf(pitch+y,-1.25,.94 if walking else .17)
	camera()

func key_input(code:int) -> bool:
	match code:
		KEY_R:attention.toggle()
		KEY_F:toggle_seat()
		KEY_Q:_turn(.24,0)
		KEY_E:_turn(-.24,0)
		KEY_HOME:
			yaw=0.
			pitch=REST
			camera()
		_:return false
	return true

func cabinet(pixel:Vector2) -> Dictionary:
	if not walking or room.visits_blocked or games.is_empty():return {}
	pixel*=Vector2(view.viewport_3d.size)/view.size.max(Vector2.ONE)
	var origin:Vector3=view.lens.project_ray_origin(pixel)
	var ray:Vector3=view.lens.project_ray_normal(pixel)
	var closest:=2.25
	var choice:Dictionary={}
	var level:=roundi(room.motion.elevation/3.)
	var upper:Array=room.layout.get("site",{}).get("upper",[])
	var deck:Dictionary=upper[level-1] if level>0 and level<=upper.size() else room.layout
	for item in games:
		if absf(item.bounds.position.y-room.motion.elevation)>=.5:continue
		var hit=item.bounds.intersects_ray(origin,ray)
		if hit==null or origin.distance_to(hit)>closest:continue
		if not face_name.clear_line(room.motion.position,Vector2(hit.x,hit.z)*2.,deck.get("walls",[])):continue
		closest=origin.distance_to(hit)
		choice=item
	return choice

func look_input(event:InputEvent) -> bool:
	if walking and event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		var item:=cabinet(event.position)
		if item:
			play_requested.emit(item.id,item.sku)
			return true
	if event is InputEventMouseMotion and event.button_mask&(MOUSE_BUTTON_MASK_LEFT|MOUSE_BUTTON_MASK_MIDDLE):
		_turn(-event.relative.x*.004,-event.relative.y*.004)
		return true
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT:return false
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_turn(0.,.075 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -.075)
		return true
	return false
