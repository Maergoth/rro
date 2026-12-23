extends Node
const Bindings=preload("res://scripts/control_bindings.gd")
## Owner-only rail storage and temporary fitting and shower poses.
## Browsing never touches the network. Durable changes use the live visit ID.
const Rail=preload("res://scripts/home_rail.gd")
const Privacy=preload("res://scripts/home_privacy.gd")
var builder
var room
var active:=false
var pending:=false
var cabinet:Node3D
var rail:Rail
var wardrobe:Dictionary
var catalog:Dictionary
var packed:=false
var items:Array=[]
var at:=0
var index:=0
var activity:=""
var subject:Node3D
var cover:Privacy
var duration:=0.
var distance:=1.6
var lens_start:Transform3D
var focus:Tween
var prompt:=""

func setup(screen) -> void:
	builder=screen
	room=screen.view
	set_process(false)

func toggle(model:Node3D) -> void:
	if model.has_node("InUse"):
		if active:close()
		else:doors(model,false)
		return
	if not builder.session:
		# Detached builder/test rooms have no inventory or persistent occupant.
		doors(model,true)
		Rail.new().build(room,model.get_node("InUse"))
		return
	if pending or not begin(model):return
	doors(model,true)
	rail=Rail.new()
	rail.build(room,model.get_node("InUse"))
	catalog.clear()
	for item in builder.game.bootstrap.character.styleShop.catalog:
		if item.kind=="clothes":catalog[item.id]=item
	aim_at(.987)
	submit("open")

func doors(model:Node3D,open:bool) -> void:
	if model.has_meta("motion"):(model.get_meta("motion") as Tween).kill()
	if open:builder.interactions.new_effect(model)
	elif model.has_node("InUse"):
		# A wardrobe reply and Escape can land in the same frame. Detach the
		# rail immediately, then release its materials after pending updates.
		var old:=model.get_node("InUse")
		model.remove_child(old)
		old.queue_free()
	var slide:=model.create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	model.set_meta("motion",slide)
	# The centre pulls pivot, then retract into side pockets. Both leaves
	# stay within the original footprint even beside a chair or partition.
	for side in [-1,1]:
		var door:=model.get_node("Hinge"+str(side)) as Node3D
		slide.tween_property(door,"rotation:y",side*PI*.5 if open else 0.,.44)
		slide.tween_property(door,"position",Vector3(side*.386,0,-.189) if open else Vector3(side*.438,0,.211),.44)
	builder.interactions.sound("rack_slide")

func begin(model:Node3D) -> bool:
	cabinet=model
	var origin:=model.position+Vector3.UP
	var direction:=model.basis.z.normalized()
	distance=minf(1.74,room._obstruction(origin,direction)-.08)
	for key in room.targets:
		if key==str(model.name):continue
		var bounds:AABB=room.targets[key]
		var hit:Variant=bounds.grow(.05).intersects_ray(origin,direction)
		if hit!=null:distance=minf(distance,origin.distance_to(hit)-.04)
	if distance<.88:
		builder.say("Leave a little space in front to stand here.")
		return false
	lens_start=room.lens.global_transform
	active=true
	set_process(true)
	builder.timeout=0
	builder.stage.queue_redraw()
	return true

func aim_at(y:float) -> void:
	if focus:focus.kill()
	var offset:=.54 if activity=="change" else 0. if activity=="shower" else .232
	var target:=cabinet.to_global(Vector3(0,y,offset))
	var eye:=cabinet.to_global(Vector3(0,y+.04,distance))
	var shot:=Transform3D(Basis.IDENTITY,eye).looking_at(target)
	focus=create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	focus.tween_property(room.lens,"global_transform",shot,.28)
	var half_height:=.91 if activity=="change" else 1.11
	focus.tween_property(room.lens,"fov",clampf(rad_to_deg(2.*atan(half_height/(distance-offset))),58.,114.),.28)

func shower(model:Node3D) -> bool:
	if not begin(model):return false
	private_pose("shower",builder.game.bootstrap.character.appearance)
	prompt="Click to finish showering"
	return true

func private_pose(kind:String,profile:Dictionary) -> void:
	activity=kind
	duration=0.
	subject=person(profile)
	cover=Privacy.new()
	cover.begin(room,subject,profile,kind=="shower")
	cover.animate(room.lens,0.)
	aim_at(1.018 if kind=="shower" else .746)
	builder.session.until_sync=0.

func person(profile:Dictionary) -> Node3D:
	var actor:Node3D=room.staff(profile.merged({"x":0,"y":0,"name":""}),[])
	var offset:=Vector3(0,.126,0) if activity=="shower" else Vector3(0,0,.54)
	actor.position=cabinet.position+cabinet.basis*offset
	actor.rotation.y=cabinet.rotation.y
	return actor

func share_pose(pose:Dictionary) -> void:
	if not active or not cover or not is_instance_valid(subject):return
	pose.activity=activity
	pose.x=subject.position.x*2.
	pose.y=subject.position.z*2.
	pose.yaw=subject.rotation.y-PI

func _process(dt:float) -> void:
	if not active:return
	if not is_instance_valid(cabinet) or not cabinet.has_node("InUse") or not builder.looking or builder.building:
		close()
		return
	if not activity:
		if rail:rail.next_load()
		return
	duration+=dt
	if cover:
		cover.animate(room.lens,dt)
		if activity=="change" and duration>=1.26:
			subject.free()
			subject=person(wardrobe.appearance)
			cover=null
			builder.session.until_sync=0.
	else:
		subject.pose(0,0.,1.,sin(duration*3.))
		subject.react("proud",duration-1.26)
		if duration>=2.74:
			subject.free()
			activity=""
			rail.row.show()
			aim_at(.987)
			refresh(wardrobe,items[at])
			builder.session.until_sync=0.

func close() -> void:
	if not active:return
	active=false
	set_process(false)
	if focus:focus.kill()
	if is_instance_valid(room) and is_instance_valid(room.lens):
		room.lens.global_transform=lens_start
		room.lens.fov=73.
	if is_instance_valid(subject):subject.free()
	cover=null
	if is_instance_valid(cabinet):
		if activity=="shower":
			if cabinet.has_node("InUse"):cabinet.get_node("InUse").free()
		else:doors(cabinet,false)
	if builder.session:builder.session.until_sync=0.
	index+=1
	rail=null
	activity=""
	items=[]
	packed=false
	prompt=""
	if builder.looking and builder.is_inside_tree():builder.aim()

func submit(operation:String) -> void:
	if pending:return
	var session=builder.session
	var pos:Vector2=room.motion.position
	var request:={"action":"wardrobe","operation":operation,"ownerId":session.owner_id,"visitId":session.visit_id,
		"wardrobeId":str(cabinet.name),"version":builder.draft.state.version,"floor":builder.draft.level,
		"x":pos.x,"y":pos.y,"yaw":room.yaw}
	if operation!="open":
		request.itemId=items[at]
		request.revision=wardrobe.draftRevision
	pending=true
	prompt="Opening…" if operation=="open" else "One moment…"
	session.api.post_json(session.PATH,request,reply.bind(operation,index,request.get("itemId","")))

func reply(ok:bool,result:Dictionary,_status:int,operation:String,serial:int,key:String) -> void:
	pending=false
	if not is_inside_tree() or not builder.session.visit_id:return
	if ok:
		builder.game.bootstrap.character.appearance=result.appearance
		builder.game.bootstrap.character.draftRevision=result.draftRevision
	if not active or serial!=index:return
	if not ok:
		close()
		builder.say(result.get("error",{}).get("message","Couldn’t open the wardrobe."))
		return
	wardrobe=result
	if operation in ["equip","unequip"]:
		rail.row.hide()
		prompt=""
		builder.interactions.sound("rack_slide")
		private_pose("change",result.appearance)
		return
	packed=operation=="pack"
	rail.set_contents(result.slots,catalog,result.appearance)
	refresh(result,key)

func refresh(result:Dictionary,key:String="") -> void:
	var hanging:Array=result.slots.filter(func(k):return k and catalog.has(k))
	if not hanging:packed=true
	if not result.packed:packed=false
	items=result.packed.filter(func(k):return catalog.has(k)) if packed else hanging
	at=maxi(0,items.find(key))
	present()

func wearing(item:Dictionary) -> bool:
	var look:Variant=wardrobe.appearance.creator
	return look is Dictionary and int(look.get(item.field,0))==int(item.value)

func free_slot() -> bool:
	return "" in wardrobe.slots

func present(direction:=1) -> void:
	if not items:
		rail.show_piece("","Six hangers","Empty",0)
		prompt="Find clothes in the newspaper or on your phone     ·     Esc   Close"
		return
	var key:String=items[at]
	var item:Dictionary=catalog[key]
	var filled:int=wardrobe.slots.size()-wardrobe.slots.count("")
	var tag:="Packed   %d / %d"%[at+1,items.size()] if packed else "Rail   %d / 6"%filled
	rail.show_piece(key,item.label,tag+"    ·    "+str(item.effect),direction)
	var use:="Click   Hang" if packed else "Click   Wear" if not wearing(item) else "Click   Return to basics"
	if packed and not free_slot():use="Rail full"
	var hints:=PackedStringArray()
	if items.size()>1:hints.append("Wheel   Browse")
	hints.append(use)
	if not packed:hints.append(Bindings.hint("R   Pack"))
	if wardrobe.packed and filled:hints.append("Tab   Rail" if packed else "Tab   Suitcase")
	hints.append("Esc   Close")
	prompt="     ·     ".join(hints)

func handle(event:InputEvent) -> void:
	var key:int=KEY_NONE
	if event is InputEventKey and event.pressed and not event.echo:key=Bindings.code(event)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:key=KEY_F
			MOUSE_BUTTON_RIGHT:key=KEY_ESCAPE
			MOUSE_BUTTON_WHEEL_UP:key=KEY_LEFT
			MOUSE_BUTTON_WHEEL_DOWN:key=KEY_RIGHT
	if key==KEY_ESCAPE or key in [KEY_W,KEY_S,KEY_A,KEY_D] or (activity=="shower" and key in [KEY_F,KEY_E]):
		close()
		return
	if activity or pending or not items:return
	match key:
		KEY_LEFT,KEY_RIGHT:
			if items.size()<2:return
			var delta:=1 if key==KEY_RIGHT else -1
			at=posmod(at+delta,items.size())
			present(delta)
			builder.interactions.sound("page")
		KEY_TAB:
			packed=not packed
			refresh(wardrobe)
		KEY_R:
			if not packed:submit("pack")
		KEY_F,KEY_E,KEY_ENTER:
			if not packed:submit("unequip" if wearing(catalog[items[at]]) else "equip")
			elif free_slot():submit("hang")
