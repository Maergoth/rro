extends Node
## Interactions use the currently mounted furniture and street camera. The last
## walkable position stays in the movement solver while the player lies down.
const Bindings=preload("res://scripts/control_bindings.gd")
const Session=preload("res://scripts/home_session.gd")
const Scale=preload("res://scripts/world_scale.gd")
const Peers=preload("res://scripts/street_players.gd")
const Interactions=preload("res://scripts/home_interactions.gd")
const KITCHEN:=["fridge","range","plants","table-two","coffee-table"]
const Bath=preload("res://scripts/home_bath.gd")
const Water=preload("res://scripts/home_water.gd")
const Privacy=preload("res://scripts/home_privacy.gd")
var kitchen:=Interactions.new()
var closet:=preload("res://scripts/home_closet.gd").new()
var city
var visit:Dictionary={}
var resting:=false
var bed:Node3D
var seated:=false
var seat:Node3D
var last_confirmed:=0
var look_origin:=Vector2.ZERO
var look_delta:=Vector2.ZERO
var saving:=false
var focus:Tween
var rising:=false
var parlor:Control
const RISE_TIME:=.46

func setup(host) -> void:
	city=host
	add_child(kitchen)
	kitchen.set_process(false)
	closet.street=self
	add_child(closet)
	closet.set_process(false)

func target() -> Dictionary:
	if city.driving() or city.stops.refuel.busy_hands():return {}
	for tour in city.district.tours.values():
		if tour.resident and tour.bounds.has_point(city.player) and tour.contains(city.player,city.district.gallery):
			if not accessible(tour.resident):return {}
			var item:Dictionary=tour.furnishing(city.camera,city.district.gallery,str(seat.name) if seated and is_instance_valid(seat) else "")
			if item.get("kind") in KITCHEN and city.game.bootstrap.character.id!=tour.resident.ownerId:return {}
			return item
	return {}

func accessible(info:Dictionary) -> bool:
	for home:Dictionary in city.homes:
		if home.siteId==info.siteId and home.ownerId==info.ownerId and home.version==info.version:
			return home.accessible
	return false

func controls(piece:Dictionary) -> Interactions:
	if piece.kind in KITCHEN:
		kitchen.kitchen_at(city,piece.room,piece.visit.merged({"journey":city.journey}))
		return kitchen
	var actions:=piece.room.get_node_or_null("ResidentActions") as Interactions
	if not actions:
		actions=Interactions.new()
		actions.mount_region(city,piece.room)
	return actions

func tune(step:int) -> bool:
	var piece:=target()
	if piece.get("kind")=="fridge":
		var fridge:=controls(piece)
		if not fridge.pantry:return false
		fridge.current=piece.item
		fridge.scroll(step)
		return true
	if piece.get("kind")!="tv" or not piece.model.has_node("InUse/Screen"):return false
	var actions:=controls(piece)
	actions.current=piece.item
	actions.scroll(step)
	var screen=piece.model.get_node("InUse/Screen")
	city.tell("Channel %d   ·   %s"%[screen.station+1,screen.channels[screen.station]])
	return true

func valid() -> bool:
	if not city.connected or not visit or city.visiting()!=visit.siteId:return false
	if seated and (not is_instance_valid(seat) or not seat.is_inside_tree() or Time.get_ticks_msec()-last_confirmed>7000):return false
	if closet.activity=="shower" and (not is_instance_valid(closet.cabinet) or Time.get_ticks_msec()-last_confirmed>7000):return false
	if resting and (not is_instance_valid(bed) or not bed.is_inside_tree()):return false
	return accessible(visit)

func sound(key:String) -> void:
	if is_instance_valid(city.game.get("sound")):city.game.sound.play_effect(key)

func active() -> bool:
	return resting or seated or closet.active or rising

func hint() -> String:
	if rising:return ""
	if saving:return "Saving your wake-up point…"
	if closet.active:return closet.prompt
	if seated and is_instance_valid(seat) and seat.has_meta("basin"):return "Click or move to step out and drain"
	if seated:
		var item:=target()
		if item.get("kind")=="tv":return "Wheel to change channel   ·   Click or move to get up"
		if meal_target(item):return Bindings.hint("E    "+kitchen.aim(item.item,Vector2.ZERO)+"   ·   Move to stand")
	if resting or seated:return "Click or move to get up"
	var piece:=target()
	if not piece:return ""
	if piece.kind in ["bath","shower"] and washing_here(piece.model):
		return "Bath in use" if piece.kind=="bath" else "Shower in use"
	if piece.kind=="bed":return Bindings.hint("E    Sleep here and set wake-up point")
	if piece.kind=="wardrobe":return Bindings.hint("E    Open wardrobe")
	if piece.kind in ["chair","sofa","armchair"]:return Bindings.hint("E    Sit down")
	return Bindings.hint("E    "+controls(piece).aim(piece.item,Vector2.ZERO))

func meal_target(item:Dictionary) -> bool:
	if not seated or not is_instance_valid(seat) or seat.has_meta("basin") or item.get("kind") not in ["table-two","coffee-table"]:return false
	var actions:=controls(item)
	var plate:Node=item.model.get_node_or_null("InUse")
	return (not plate and not actions.meal.is_empty()) or (plate!=null and plate==actions.plating and not actions.cooked.is_empty())

func request_seat(body:Dictionary) -> void:
	var piece:=target()
	var kind:=str(piece.get("kind",""))
	if kind=="bath":
		var basin:=piece.model.get_node_or_null("InUse") as Bath
		if not basin or not basin.full or basin.draining:return
	if kind in ["chair","sofa","armchair","shower","bath"]:
		body.takeSeat=true
		body.homePose={"kind":kind if kind in ["bath","shower"] else "sit","objectId":str(piece.model.name)}

func received(data:Dictionary) -> void:
	if not seated and closet.activity!="shower":return
	var fixture:=seat if seated else closet.cabinet
	if is_instance_valid(fixture) and data.get("seatedObject")==str(fixture.name):
		last_confirmed=Time.get_ticks_msec()
	else:
		close()
		city.tell("That fixture is no longer available.")

func use(confirmed:String) -> void:
	if saving or closet.pending:
		city.tell("Finishing your last action…")
		return
	var piece:=target()
	if not piece:
		city.tell("Move closer and look directly at the furniture.")
		return
	visit=piece.visit.merged({"journey":city.journey})
	if not valid():return
	if piece.kind in Interactions.ParlorArt.SIZES:
		if is_instance_valid(parlor):return
		city.release()
		parlor=preload("res://scripts/parlor.gd").new()
		city.add_child(parlor)
		parlor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		parlor.closed.connect(end_game,CONNECT_ONE_SHOT)
		parlor.enter(city.game,visit.merged({"objectId":piece.item.id,"sku":piece.kind}))
		return
	if piece.kind=="wardrobe":
		closet.room=piece.room
		closet.toggle(piece.model)
		return
	if piece.kind in ["bath","shower"]:
		wash(piece,confirmed)
		return
	if piece.kind in ["chair","sofa","armchair"]:
		if confirmed!=str(piece.model.name):
			city.tell("That seat is taken. Try another one.")
			return
		seat=piece.model
		last_confirmed=Time.get_ticks_msec()
		seated=true
		recline(seat,false)
		return
	if piece.kind!="bed":
		var actions:=controls(piece)
		actions.current=piece.item
		actions.interact()
		return
	bed=piece.model
	saving=true
	send(visit.merged({"action":"sleep","bedId":str(bed.name)}),slept)

# The temporary actor belongs to the peer, so a disconnect or room swap
# releases this hint even if the ordinary end-of-wash event never arrives.
func washing_here(model:Node3D) -> bool:
	return is_instance_id_valid(model.get_meta("bather",0))

func wash(piece:Dictionary,confirmed:String) -> void:
	var model:Node3D=piece.model
	# Starting the tap is local. A second fill must not run under an
	# occupied bath, even before the player tries to sit down.
	if not confirmed and washing_here(model):
		city.tell("That fixture is in use.")
		return
	if piece.kind=="bath":
		var bath:=model.get_node_or_null("InUse") as Bath
		if not bath:
			bath=Bath.new()
			bath.name="InUse"
			bath.process_mode=Node.PROCESS_MODE_PAUSABLE
			model.add_child(bath)
			bath.run(model.get_meta("basin"))
			sound("tap")
			return
		if bath.draining:return
		if not bath.full:
			bath.drain()
			sound("tap")
			return
	if confirmed!=str(model.name):
		city.tell("That fixture is in use.")
		return
	last_confirmed=Time.get_ticks_msec()
	if piece.kind=="shower":
		closet.room=piece.room
		if not closet.shower(model):return
		var jets:=controls(piece).new_effect(model)
		Water.mount(jets,true)
		if is_instance_valid(city.game.get("sound")):city.game.sound.fixture("shower",jets)
		return
	seat=model
	seated=true
	var basin:Dictionary=seat.get_meta("basin")
	var along:=seat.global_basis.x.normalized()
	var eyes:=seat.global_position-along*float(basin.r.x)*.49+Vector3.UP*(float(basin.height)+.34)
	focus_view(eyes,Vector2(atan2(-along.x,-along.z),-.43))

func send(request:Dictionary,callback:Callable) -> void:
	city.game.api.post_json(Session.PATH,request,callback)

func slept(ok:bool,data:Dictionary,_code:int) -> void:
	saving=false
	if not is_inside_tree() or not city.connected:return
	if not ok:
		city.tell(data.get("error",{}).get("message","Couldn’t set your wake-up point."))
		return
	var profile:Dictionary=city.game.bootstrap.character
	profile.attributes=data.attributes
	if profile.has("styleShop"):profile.styleShop.wardrobe=data.wardrobe
	city.tell("You’ll wake up beside this bed.")
	if not valid() or not is_instance_valid(bed) or bed.is_queued_for_deletion() or city.blocked():return
	resting=true
	recline(bed,true)

func recline(model:Node3D,lying:bool) -> void:
	var forward:=model.global_basis.z.normalized()
	var height:float=float(model.get_meta("eye_height",.92)) if lying else float(model.get_meta("seat_height",.41))+Scale.SEATED_RISE
	var eyes:Vector3=model.global_position+forward*float(model.get_meta("eye_z",-.4 if lying else .08))+Vector3.UP*height
	focus_view(eyes,Vector2(atan2(-forward.x,-forward.z),.62 if lying else -.12))

func focus_view(eyes:Vector3,angles:Vector2) -> void:
	look_origin=angles
	look_delta=Vector2.ZERO
	var look:=Basis(Vector3.UP,look_origin.x)*Basis(Vector3.RIGHT,look_origin.y)
	focus=create_tween().set_trans(Tween.TRANS_SINE)
	focus.tween_property(city.camera,"global_transform",Transform3D(look,eyes),.3)
	sound("splash" if seated and seat.has_meta("basin") else "linen" if resting else "chair")

func end_game() -> void:
	parlor=null
	visit={}
	city.capture()

func rise(standing:Transform3D,fov:float) -> void:
	if rising:return
	if focus:focus.kill()
	rising=true
	city.elapsed=city.REPORT
	focus=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT).set_parallel()
	focus.tween_property(city.camera,"global_transform",standing,RISE_TIME)
	focus.tween_property(city.camera,"fov",fov,RISE_TIME)
	focus.finished.connect(func():
		rising=false
		if city.connected:city.update_camera())

func close() -> void:
	if rising:return
	if focus:focus.kill()
	if closet.active:closet.close()
	if seated and is_instance_valid(seat) and seat.has_meta("basin"):
		var bath:=seat.get_node_or_null("InUse") as Bath
		if bath:bath.drain()
		sound("splash")
	elif seated:sound("chair")
	elif resting:sound("linen")
	if resting or seated:
		resting=false
		seated=false
		# Send the standing pose on the next free frame.
		city.elapsed=city.REPORT
		seat=null
		bed=null
		rise(city.standing_camera(),city.camera.fov)
	visit={}

func handle(event:InputEvent) -> void:
	if rising:return
	if closet.active:
		closet.handle(event)
		return
	if seated and ((event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT) or (event is InputEventKey and event.pressed and not event.echo and Bindings.code(event)==KEY_E)):
		var table:=target()
		if meal_target(table):
			kitchen.current=table.item
			kitchen.interact()
			return
	if seated and event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		tune(1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1)
	elif event is InputEventMouseMotion and not focus.is_running():
		look_delta=(look_delta-event.relative*.0032).clamp(Vector2(-1.6,-1.1),Vector2(1.6,1.1))
		var aim:=look_origin+look_delta
		city.camera.rotation=Vector3(clampf(aim.y,-1.34,1.34),aim.x,0.)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:close()
	elif event is InputEventKey and event.pressed and not event.echo and Bindings.code(event) in [KEY_ESCAPE,KEY_E,KEY_W,KEY_A,KEY_S,KEY_D]:close()

func share_pose(body:Dictionary) -> void:
	if not active() or not valid():return
	if resting:body.homePose={"kind":"rest","objectId":str(bed.name)}
	elif seated:body.homePose={"kind":"bath" if seat.has_meta("basin") else "sit","objectId":str(seat.name)}
	elif closet.activity in ["change","shower"] and is_instance_valid(closet.cabinet):
		body.homePose={"kind":closet.activity,"objectId":str(closet.cabinet.name)}

# A wash uses a temporary actor, leaving the shared pedestrian outfit intact.
# Keep it parented to the peer so unloading the street also releases its water.
func end_wash(g:Dictionary) -> void:
	if not g.has("washing"):return
	var former:Dictionary=g.washing
	if is_instance_valid(former.actor):former.actor.free()
	g.body.show()
	# Indoor viewers normally see no street labels. Don't flash one
	# between a peer standing up and the next presence report.
	if g.has("tag"):g.tag.visible=former.get("show_tag",false)
	g.erase("washing")

func show_wash(g:Dictionary,room,model:Node3D,shower:bool,dt:float) -> void:
	if g.has("washing") and g.washing.model!=model:end_wash(g)
	if not g.has("washing"):
		var profile:={"creator":g.style,"name":"","x":0,"y":0}
		var actor:Node3D=room.staff(profile,[])
		actor.reparent(g.node,false)
		var cover:=Privacy.new()
		cover.begin(room,actor,profile,shower)
		if shower:
			actor.position.y=.126
			var jets:=Node3D.new()
			actor.add_child(jets)
			jets.scale=Vector3.ONE/Scale.ACTOR
			jets.position.y=-.126/Scale.ACTOR
			Water.mount(jets,true)
		else:
			cover.soak(model.get_meta("basin"),Scale.ACTOR)
		g.washing={"actor":actor,"model":model,"cover":cover}
		model.set_meta("bather",actor.get_instance_id())
		g.body.hide()
		if g.has("tag"):
			g.washing.show_tag=g.tag.visible
			g.tag.hide()
	g.washing.cover.animate(city.camera,dt)

# Resolve the pose against this viewer's own mounted room. Never accept
# another camera transform or move a visitor's collision point.
func show_peer(g:Dictionary,dt:float) -> bool:
	var pose:Dictionary=g.home_pose
	if g.has("washing") and pose.kind not in ["bath","shower"]:end_wash(g)
	for tour in city.district.tours.values():
		if not tour.resident or not tour.contains(city.player,city.district.gallery):continue
		# A report for the previous room can arrive after the viewer crosses
		# a landing. Identical starter flats can reuse object IDs.
		if not tour.contains(g.target,g.target_height) or absf(g.target_height-city.district.gallery)>.5:continue
		var floor_index:=roundi((city.district.gallery-tour.base)/tour.HEIGHT)
		if floor_index<0 or floor_index>=tour.rooms.size():continue
		var room=tour.rooms[floor_index]
		if not is_instance_valid(room) or room.is_queued_for_deletion():continue
		var piece=room.placements.get(pose.objectId)
		if not piece or not is_instance_valid(piece.model):continue
		var category:String=room.draft.catalog[piece.definition].category
		var model:Node3D=piece.model
		var root:Node3D=g.node
		var frame:=model.global_transform.orthonormalized()
		var actor=g.body
		match pose.kind:
			"bath","shower":
				var kind:=Interactions.action_for(piece.definition,room.draft.catalog[piece.definition])
				if kind!=pose.kind:return false
				if kind=="bath" and model.has_node("InUse"):
					model.get_node("InUse").free()
				root.global_transform=frame if kind=="shower" else frame.rotated_local(Vector3.UP,PI*.5)
				show_wash(g,room,model,kind=="shower",dt)
			"sit":
				if category not in ["chair","sofa","armchair"]:return false
				root.global_transform=frame.translated_local(Vector3(0.,0.,float(model.get_meta("eye_z",.08))))
				Peers.sit(actor,float(model.get_meta("seat_height",.41)))
			"rest":
				if category!="bed":return false
				var y:=float(model.get_meta("eye_height",.92))-.11
				var z:float=float(model.get_meta("eye_z",-.4))+Scale.EYE
				root.global_transform=frame.translated_local(Vector3(0.,y,z)).rotated_local(Vector3.RIGHT,-PI*.5)
				actor.pose(0,0.)
			"change":
				if category!="wardrobe":return false
				root.global_transform=frame.translated_local(Vector3(0.,0.,.54))
				# Peers keep the confirmed outfit on while adjusting it.
				g.fitting_time=float(g.get("fitting_time",0.))+dt
				var wave:=sin(float(g.fitting_time)*5.9)
				actor.pose(0,0.)
				for side:float in [-1.,1.]:
					actor.grip("_R" if side<0 else "_L",Vector3(.105*side,1.18+side*.123*wave,.224),Vector3(-side,.2,.12))
			_:return false
		return true
	return false
