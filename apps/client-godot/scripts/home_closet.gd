extends Node
const Bindings=preload("res://scripts/control_bindings.gd")
## Personal storage for residents and temporary fitting and shower poses.
## Browsing never touches the network. Durable changes use the live visit ID.
const UI=preload("res://scripts/atlas_ui.gd")
const Rail=preload("res://scripts/home_rail.gd")
const Privacy=preload("res://scripts/home_privacy.gd")
var builder
var street
var start_fov:=73.
var room
var active:=false
var pending:=false
var cabinet:Node3D
var rail:Rail
var wardrobe:Dictionary
var catalog:Dictionary
var packed:=false
var sale_key:=""
var items:Array=[]
var at:=0
var index:=0
var activity:=""
var subject:Node3D
var cover:Privacy
var duration:=0.
var distance:=1.6
var framing:=Vector2.DOWN
var lens_start:Transform3D
var focus:Tween
var prompt:=""

func setup(screen) -> void:
	builder=screen
	room=screen.view
	set_process(false)

func lens() -> Camera3D:
	return street.city.camera if street else room.lens

func sound(key:String) -> void:
	if street:street.sound(key)
	else:builder.interactions.sound(key)

func say(message:String) -> void:
	if street:street.city.tell(message)
	else:builder.say(message)

func sync_pose() -> void:
	if street:street.city.elapsed=street.city.REPORT
	elif builder and builder.session:builder.session.until_sync=0.

func can_use() -> bool:
	if street:return street.valid()
	if not builder.session:return not builder.guest
	return builder.session.is_resident and builder.admission in ["owner","key"]

func toggle(model:Node3D) -> void:
	if model.has_node("InUse"):
		if active:close()
		else:doors(model,false)
		return
	if not street and not builder.session:
		# Detached builder/test rooms have no inventory or persistent occupant.
		doors(model,true)
		Rail.new().build(room,model.get_node("InUse"))
		return
	if pending or not can_use() or not begin(model):return
	doors(model,true)
	rail=Rail.new()
	rail.build(room,model.get_node("InUse"))
	catalog.clear()
	var state:Dictionary=street.city.game.bootstrap if street else builder.game.bootstrap
	for item in state.character.styleShop.catalog:
		if item.kind=="clothes":catalog[item.id]=item
	aim_at(.987)
	submit("open")

func doors(model:Node3D,open:bool) -> void:
	if model.has_meta("motion"):(model.get_meta("motion") as Tween).kill()
	if open:
		var effect:=Node3D.new()
		effect.name="InUse"
		model.add_child(effect)
		effect.scale=Vector3.ONE/model.scale
	elif model.has_node("InUse"):
		# A wardrobe reply and Escape can land in the same frame. Detach the
		# rail immediately, then release its materials after pending updates.
		var old:=model.get_node("InUse")
		model.remove_child(old)
		old.queue_free()
	var slide:=model.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	model.set_meta("motion",slide)
	# The centre pulls pivot, then retract into side pockets. Both leaves
	# stay within the original footprint even beside a chair or partition.
	for side in [-1,1]:
		var door:=model.get_node("Hinge"+str(side)) as Node3D
		slide.tween_property(door,"rotation:y",side*PI*.5 if open else 0.,.44)
		slide.tween_property(door,"position",Vector3(side*.386,0,-.189) if open else Vector3(side*.438,0,.211),.44)
	sound("rack_slide")

func clearance(model:Node3D,shot:Vector2) -> float:
	var origin:=model.position+Vector3.UP
	var direction:=(model.basis.z*shot.y+model.basis.x*shot.x).normalized()
	var clear:=minf(1.74,room._obstruction(origin,direction)-.08)
	for key in room.targets:
		if key==str(model.name):continue
		var bounds:AABB=room.targets[key]
		var hit:Variant=bounds.grow(.05).intersects_ray(origin,direction)
		if hit!=null:clear=minf(clear,origin.distance_to(hit)-.04)
	return clear

func begin(model:Node3D,showering:=false) -> bool:
	cabinet=model
	framing=Vector2.DOWN
	distance=clearance(model,framing)
	# A vanity can reach the centreline in a small bathroom. Aim slightly
	# across the stall from the open side, testing the whole sightline.
	# Wardrobes still need standing space directly in front of the doors.
	if showering and distance<.88:
		for side:float in [-.25,.25,-.4,.4]:
			var shot:=Vector2(side,1.).normalized()
			var space:=clearance(model,shot)
			if space>distance:
				framing=shot
				distance=space
			if distance>=.88:break
	if distance<.88:
		say("Leave a little space in front to stand here.")
		return false
	lens_start=lens().global_transform
	start_fov=lens().fov
	active=true
	set_process(true)
	if builder:
		builder.timeout=0
		builder.stage.queue_redraw()
	return true

func aim_at(y:float) -> void:
	if focus:focus.kill()
	var offset:=.54 if activity=="change" else 0. if activity=="shower" else .232
	var target:=cabinet.to_global(Vector3(0,y,offset))
	var eye:=cabinet.to_global(Vector3(framing.x*distance,y+.04,framing.y*distance))
	var shot:=Transform3D(Basis.IDENTITY,eye).looking_at(target)
	focus=create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	focus.tween_property(lens(),"global_transform",shot,.28)
	var half_height:=.91 if activity=="change" else 1.11
	focus.tween_property(lens(),"fov",clampf(rad_to_deg(2.*atan(half_height/(distance-offset))),58.,114.),.28)

func shower(model:Node3D) -> bool:
	if not begin(model,true):return false
	var game=street.city.game if street else builder.game
	private_pose("shower",game.bootstrap.character.appearance)
	prompt="Click to finish showering"
	return true

func private_pose(kind:String,profile:Dictionary) -> void:
	activity=kind
	duration=0.
	subject=person(profile)
	cover=Privacy.new()
	cover.begin(room,subject,profile,kind=="shower")
	cover.animate(lens(),0.)
	aim_at(1.018 if kind=="shower" else .746)
	sync_pose()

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
	if not is_instance_valid(cabinet) or not cabinet.has_node("InUse") or (street and not street.valid()) or (builder and (not builder.looking or builder.building)):
		close()
		return
	if not activity:
		if rail:rail.next_load()
		return
	duration+=dt
	if cover:
		cover.animate(lens(),dt)
		if activity=="change" and duration>=1.26:
			subject.free()
			subject=person(wardrobe.appearance)
			cover=null
			sync_pose()
	else:
		subject.pose(0,0.,1.,sin(duration*3.))
		subject.react("proud",duration-1.26)
		if duration>=2.74:
			subject.free()
			activity=""
			rail.row.show()
			aim_at(.987)
			refresh(wardrobe,items[at])
			sync_pose()

func close() -> void:
	if not active:return
	active=false
	set_process(false)
	if focus:focus.kill()
	if (street or is_instance_valid(room)) and is_instance_valid(lens()):
		var camera:=lens()
		if street:street.rise(lens_start,start_fov)
		else:
			camera.global_transform=lens_start
			camera.fov=start_fov
	if is_instance_valid(subject):subject.free()
	cover=null
	if is_instance_valid(cabinet):
		if activity=="shower":
			if cabinet.has_node("InUse"):cabinet.get_node("InUse").free()
		else:doors(cabinet,false)
	sync_pose()
	index+=1
	rail=null
	activity=""
	items=[]
	packed=false
	sale_key=""
	prompt=""
	if builder and builder.looking and builder.is_inside_tree():builder.aim()

func submit(operation:String) -> void:
	if pending or not can_use():return
	var request:={"action":"wardrobe","operation":operation,"wardrobeId":str(cabinet.name)}
	if street:request.merge(street.visit)
	else:
		var session=builder.session
		var pos:Vector2=room.motion.position
		request.merge({"ownerId":session.owner_id,"visitId":session.visit_id,
			"version":builder.draft.state.version,"floor":builder.draft.level,
			"x":pos.x,"y":pos.y,"yaw":room.yaw})
	if operation!="open":
		request.itemId=items[at]
		request.revision=wardrobe.draftRevision
	pending=true
	sale_key=""
	prompt="Opening…" if operation=="open" else "One moment…"
	var callback:=reply.bind(operation,index,request.get("itemId",""))
	if street:street.send(request,callback)
	else:builder.session.api.post_json(builder.session.PATH,request,callback)

func reply(ok:bool,result:Dictionary,_status:int,operation:String,serial:int,key:String) -> void:
	pending=false
	if not is_inside_tree() or (builder and (not builder.session or not builder.session.visit_id)):return
	if active and street and not street.valid():close()
	var open:=active and serial==index
	if not ok:
		if open:close()
		if open or operation=="sell":say(result.get("error",{}).get("message","Couldn’t update the wardrobe."))
		return
	# A player can close the doors while an order is in flight. Apply the
	# receipt to their character, but never reopen the rail or restart a pose.
	var state:Dictionary=street.city.game.bootstrap if street else builder.game.bootstrap
	for field in ["appearance","draftRevision","cashCents","styleShop"]:
		if result.has(field):state.character[field]=result[field]
	if result.has("cashCents"):
		if state.has("inventory"):state.inventory.cashCents=result.cashCents
		if builder and not builder.guest:
			builder.draft.state.cashCents=result.cashCents
			builder.update_controls()
	if operation!="open":sync_pose()
	if operation=="sell":
		say("Sold %s for %s   ·   %s available"%[catalog[key].label,UI.money(result.saleCents),UI.money(result.cashCents)])
	if not open:return
	wardrobe=result
	if operation in ["equip","unequip"]:
		rail.row.hide()
		prompt=""
		sound("rack_slide")
		private_pose("change",result.appearance)
		return
	if operation=="pack":
		packed=true
		say("Packed   ·   Suitcase items still use wardrobe space.")
	elif operation in ["open","hang"]:packed=false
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
	var usage:Dictionary=wardrobe.get("styleShop",{}).get("wardrobe",{})
	var space:="    ·    %d/%d owned"%[usage.used,usage.capacity] if usage else ""
	if not items:
		rail.show_piece("","Six hangers","Empty"+space,0)
		prompt="Find clothes in the newspaper or on your phone     ·     Esc   Close"
		return
	var key:String=items[at]
	var item:Dictionary=catalog[key]
	var filled:int=wardrobe.slots.size()-wardrobe.slots.count("")
	var tag:="Packed   %d / %d"%[at+1,items.size()] if packed else "Rail   %d / 6"%filled
	rail.show_piece(key,item.label,tag+space+"    ·    "+str(item.effect),direction)
	var worn:=wearing(item)
	var use:="Click   Return to basics" if worn else "Click   Wear"
	if packed and not worn:use="Click   Hang" if free_slot() else "Rail full"
	var hints:=PackedStringArray()
	if items.size()>1:hints.append("Wheel   Browse")
	hints.append(use)
	if not packed and not worn:hints.append(Bindings.hint("R   Pack"))
	var prices:Dictionary=wardrobe.get("styleShop",{}).get("resaleCents",{})
	if not worn and prices.has(key):hints.append(Bindings.hint("X   Sell ")+UI.money(prices[key]))
	if wardrobe.packed and filled:hints.append("Tab   Rail" if packed else "Tab   Suitcase")
	hints.append("Esc   Close")
	prompt="   ·   ".join(hints)

func handle(event:InputEvent) -> void:
	var key:int=KEY_NONE
	if event is InputEventKey and event.pressed and not event.echo:key=Bindings.code(event)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:key=KEY_F
			MOUSE_BUTTON_RIGHT:key=KEY_ESCAPE
			MOUSE_BUTTON_WHEEL_UP:key=KEY_LEFT
			MOUSE_BUTTON_WHEEL_DOWN:key=KEY_RIGHT
	if key==KEY_NONE:return
	if builder:builder.timeout=0
	if sale_key and key not in [KEY_W,KEY_S,KEY_A,KEY_D]:
		if key==KEY_ESCAPE:
			sale_key=""
			present()
		elif key in [KEY_F,KEY_E,KEY_ENTER] and items[at]==sale_key:submit("sell")
		return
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
			sound("page")
		KEY_TAB:
			packed=not packed
			refresh(wardrobe)
		KEY_R:
			if not packed and not wearing(catalog[items[at]]):submit("pack")
		KEY_X:
			var id:String=items[at]
			var prices:Dictionary=wardrobe.get("styleShop",{}).get("resaleCents",{})
			if wearing(catalog[id]) or not prices.has(id):return
			sale_key=id
			prompt="Sell %s for %s?   ·   Click or Enter   Confirm   ·   Esc   Cancel"%[catalog[id].label,UI.money(prices[id])]
		KEY_F,KEY_E,KEY_ENTER:
			if wearing(catalog[items[at]]):submit("unequip")
			elif not packed:submit("equip")
			elif free_slot():submit("hang")
