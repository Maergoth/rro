extends Node
## Local activities belong to the visit. They never edit the purchased layout.
const Water=preload("res://scripts/home_water.gd")
const Bath=preload("res://scripts/home_bath.gd")
const ACTIONS:={
	"bath":"Run bath",
	"bed":"Lie down","chair":"Sit down","armchair":"Sit down","sofa":"Relax",
	"nightstand":"Switch bedside light","floor-lamp":"Switch lamp","desk":"Use home computer",
	"tv":"Turn on TV","wardrobe":"Open wardrobe","dresser":"Open drawer","bookcase":"Read a recipe",
	"fridge":"Take ingredients","range":"Make an omelet","plants":"Pick herbs",
	"table-two":"Set the table","coffee-table":"Pour coffee","washer":"Start a wash",
	"counter":"Pour coffee","island":"Set the island","vanity":"Run tap","counter-sink":"Run tap",
	"rug":"Reverse the carpet","kilim":"Reverse the kilim","runner":"Reverse the runner",
	"shower":"Run shower","sink":"Run tap","toilet":"Flush"
}
const RECIPES:=[
	"Herb omelet  ·  Take eggs from the fridge, pick herbs and cook at the range.",
	"French toast  ·  Soak thick slices in egg and milk. Toast both sides in butter.",
	"Herb butter  ·  Fold chopped herbs and lemon zest into soft butter."
]
const TALK:=[
	["I put fresh eggs in the fridge. Help yourself.","How did your last shift go?","Stay for a bit. There’s always a seat here."],
	["Leave the keys by the door when you get in.","The herbs by the window are ready to pick.","Remember to take a break between shifts."]
]
var builder
var view
var district
var regional:=false
var current:Dictionary
var recipe:=0
var conversation:={}
var eggs:=false
var herbs:=false
var meal:=""
var breakfast:=preload("res://scripts/breakfast.gd").new()
var pantry:Dictionary
var address:Dictionary
var ordering:=false
var choice:=0
var dish:="omelet"
var cooked:Dictionary
var plating:Node3D
var seated:=""
var sitting_at:Vector2
var standing_look:=Vector2.ZERO
var level:=-1
var shades:={}
var dishes:={}

# Street rooms share these physical fittings with the builder. Their parent
# viewport is dormant, so only active effects may process while mounted.
func mount_region(host,room) -> void:
	regional=true
	builder=host
	district=host.district
	view=room
	name="ResidentActions"
	room.add_child(self)
	set_process(false)

func setup(screen) -> void:
	builder=screen
	view=builder.view
	var city=builder.game.get("city") if is_instance_valid(builder.game) else null
	if is_instance_valid(city) and city.connected:district=city.district
	if view.saved_shades:
		shades=view.saved_shades
		view.saved_shades={}
		level=builder.draft.level

# Keep one kitchen for the entire address. A refrigerator upstairs and a
# range downstairs use the same shopping order and the same meal.
func kitchen_at(host,room,home:Dictionary) -> void:
	regional=true
	builder=host
	view=room
	if address!=home:
		address=home
		pantry={}
		eggs=false
		herbs=false
		cooked={}
		meal=""
		dishes.clear()
		if is_instance_valid(plating):plating.queue_free()
		plating=null
		choice=0
	if cooked and not meal and not is_instance_valid(plating):
		meal=cooked.name
		dishes.clear()

func say(text:String) -> void:
	if regional:builder.tell(text)
	else:builder.say(text)

func update_pantry(action:="view",model:Node3D=null) -> void:
	if ordering or (not regional and (not builder.session or builder.guest)):return
	ordering=true
	var body:={"action":action,"revision":pantry.get("revision",0),
		"recipe":dish,"herbs":herbs,"fixture":str(model.name) if model else ""}
	if regional:body.merge(address)
	else:body.visitId=builder.session.visit_id
	builder.game.api.post_json("/v1/character/household",body,_pantry_ready.bind(action,model,address))

# Leaving the room can unload the kitchen before its initial stock reply.
func _pantry_ready(ok:bool,data:Dictionary,_code:int,action:String,model,origin:Dictionary={}) -> void:
	ordering=false
	if not is_inside_tree():return
	if regional and (origin!=address or not builder.connected):return
	if not ok:
		say(data.get("error",{}).get("message","Check your supplies."))
		if action!="view":
			eggs=false
			update_pantry()
		return
	pantry=data
	if action=="eat" or not data.has("meal"):
		if is_instance_valid(plating):
			plating.queue_free()
			dishes.erase(str(plating.get_parent().name))
		plating=null
		cooked={}
		meal=""
	if action=="eat":
		sound("cutlery")
		say("Breakfast   ·   +%d rested XP"%data.earned if data.earned else "Finished breakfast. Rested XP is full or on cooldown.")
	elif action=="cook" and is_instance_valid(model) and (regional or not builder.building):
		cook(model,data.meal)
	elif data.has("meal") and not is_instance_valid(plating):
		cooked=data.meal
		meal=cooked.name
		say("Take your "+meal+" to a table.")
	elif data.expired or data.stale:say("Expired food cleared from the kitchen.")
	if not regional and builder.looking:builder.aim()

func scroll(step:int) -> void:
	if activity(str(current.get("definitionId","")))=="tv":
		var screen=view.furnishings.get_node_or_null(str(current.id)+"/InUse/Screen")
		if screen:
			screen.tune(step)
			sound("select")
		return
	if seated or not pantry or activity(str(current.get("definitionId","")))!="fridge" or ordering:return
	choice=posmod(choice+step,pantry.recipes.size())
	sound("page")
	if not regional:builder.aim()

func take_ingredients() -> void:
	if regional or builder.session:
		if not regional and builder.guest:
			say("Ask the resident to make breakfast.")
			return
		if ordering:return
		if not pantry:
			say("Checking the fridge…")
			update_pantry()
			return
		if cooked:
			say("Finish your "+str(cooked.name)+" first.")
			return
		var plate:Dictionary=pantry.recipes[choice]
		var missing:=PackedStringArray()
		for key in plate.uses:
			if not pantry.lots.any(func(lot):return lot.key==key):
				for item in pantry.catalog:
					if item.key==key:missing.append(item.name)
		if missing:
			if regional:update_pantry()
			say("Needed   ·   "+", ".join(missing))
			return
		dish=plate.id
	eggs=true
	say("Ingredients ready. Cook at the range.")
	sound("door")

func cook(model:Node3D,plate:Dictionary) -> void:
	cooked=plate
	var pan:=new_effect(model)
	plating=pan
	pan.set_meta("meal",plate.name)
	# Aim the handle out of the mini range, clear of adjacent appliances.
	var single:=model.has_meta("single_burner")
	pan.position=Vector3(0,float(model.get_meta("top"))+.003,0. if single else .222)
	if single:pan.rotation.y=-PI*.5
	breakfast.serve(pan,plate.id,true,plate.name.to_lower().begins_with("herb"))
	if not regional:builder.timeout=0
	eggs=false
	herbs=false
	sound("sizzle")

func clear_target() -> void:
	current={}

func _process(_dt:float) -> void:
	if not is_instance_valid(view):return
	# An edit or floor change can unload a plate before the resident eats.
	# The meal still exists on the server and can be served on another table.
	if builder.session and cooked and not meal and not is_instance_valid(plating):
		meal=cooked.name
		dishes.clear()
		if builder.looking:builder.aim()
	if level!=builder.draft.level or (builder.building and (seated or shades)):
		level=builder.draft.level
		reset_room()
	if seated:
		if builder.building or not builder.looking or view.motion.position!=sitting_at or not view.targets.has(seated):
			stand()

func reset_room() -> void:
	if seated:stand()
	for blind in shades.values():
		if is_instance_valid(blind):blind.queue_free()
	shades.clear()
	view.shades_changed(shades)

func share_bath(pose:Dictionary) -> void:
	if not seated:return
	var tub:=view.furnishings.get_node_or_null(seated) as Node3D
	if not tub or not tub.has_meta("basin") or not tub.has_node("InUse"):return
	# Send only a pose, just as for the wardrobe. A visitor reconstructs
	# the water line and posture from their own copy of the furniture.
	pose.activity="bath"
	pose.x=tub.position.x*2.
	pose.y=tub.position.z*2.
	pose.yaw=tub.rotation.y-PI*.5

func stand() -> void:
	if seated:
		var bath:=view.furnishings.get_node_or_null(seated+"/InUse") as Bath
		if bath:
			bath.drain()
			sound("tap")
	seated=""
	view.seated_eye=Vector3.ZERO
	view.yaw=standing_look.x
	view.pitch=standing_look.y
	if view.eye_view:view.eye_camera()

func aim(target:Dictionary,pixel:Vector2) -> String:
	current=target
	if seated and view.furnishings.get_node_or_null(seated+"/InUse") is Bath:return "Step out and drain"
	if seated:return "Stand up   ·   Wheel to change channel" if activity(str(current.get("definitionId","")))=="tv" and view.furnishings.has_node(str(current.id)+"/InUse") else "Stand up"
	if not target:current=surface(pixel)
	if not current:return ""
	if current.kind=="parent":return "Talk to "+str(current.name)
	if current.kind!="furniture":return current.get("prompt","")
	var key:=activity(current.definitionId)
	if key=="bed" and builder.session:
		return "Rest   ·   House key needed to move in" if builder.admission=="invite" else "Sleep here   ·   Set spawn"
	if key in ParlorArt.SIZES:return "Play or watch   ·   "+ParlorArt.TITLES[key]
	if key=="wardrobe" and not builder.closet.can_use():return "Resident’s wardrobe"
	if key=="bath" and view.occupied_baths.has(str(current.id)):return "Bath in use"
	var node:Node3D=view.furnishings.get_node_or_null(str(current.id))
	if node and node.has_node("InUse"):
		if cooked and node.get_node("InUse")==plating:
			return ("Take " if key=="range" else "Eat ")+str(cooked.name).to_lower()
		if key=="toilet":return ""
		if key=="bath":return node.get_node("InUse").hint()
		if key=="washer":return node.get_node("InUse/Cycle").hint()
		return {"wardrobe":"Close wardrobe","dresser":"Close drawer","tv":"Turn off TV   ·   Wheel to change channel",
			"table-two":"Clear the table","coffee-table":"Finish coffee","shower":"Stop shower",
			"sink":"Stop tap","range":"Take omelet"}.get(key,ACTIONS.get(key,""))
	if key=="desk" and builder.guest:return "Resident’s computer"
	if regional and key in ["fridge","range","table-two","coffee-table"]:
		if ordering:return "Checking kitchen…"
		if not pantry:return "Check the fridge" if key=="fridge" else "Check household supplies"
		if key=="range" and not eggs:return "Get ingredients from the fridge"
	if key=="fridge" and pantry:
		if not regional:return "Take ingredients   ·   "+str(pantry.recipes[choice].name)+"   ·   Wheel to browse"
		if cooked:return "Finish your "+str(cooked.name).to_lower()+" first"
		var plate:Dictionary=pantry.recipes[choice]
		var servings:=999
		for ingredient in plate.uses:
			var portions:=0
			for pack in pantry.lots:
				if pack.key==ingredient:portions+=int(pack.portions)
			servings=mini(servings,portions)
		return "%s   ·   %d left   ·   Wheel to browse   ·   %s"%[plate.name,servings,"Take ingredients" if servings else "Check shortages"]
	if key=="range" and eggs and pantry:
		for item in pantry.recipes:
			if item.id==dish:return "Cook "+str(item.name)
	if key in ["table-two","coffee-table"] and meal:return "Serve "+meal
	return ACTIONS.get(current.definitionId,ACTIONS.get(key,""))

# Resolve the shell behind an empty crosshair. Use the same half-metre
# scale as HomeRoom, including partitions, and never reach through a wall.
func surface(pixel:Vector2) -> Dictionary:
	var uv:=pixel*Vector2(view.viewport_3d.size)/Vector2(view.size).max(Vector2.ONE)
	var origin:Vector3=view.room.to_local(view.lens.project_ray_origin(uv))
	var ray:Vector3=(view.room.global_basis.inverse()*view.lens.project_ray_normal(uv)).normalized()
	var distance:=2.65
	var result:={}
	if absf(ray.y)>.001:
		var t:float=((view.WALL_HEIGHT if ray.y>0 else 0.)-origin.y)/ray.y
		if t>0. and t<distance:
			distance=t
			if ray.y>0:result={"kind":"lights","prompt":"Switch ceiling lights"}
			else:result={"kind":"floor","point":origin+t*ray}
	var i:=0
	for wall in builder.draft.plan.walls:
		if wall.openingType=="door":continue
		var hit:Variant=view.barriers[i].intersects_ray(origin,ray)
		i+=1
		if hit==null or origin.distance_to(hit)>=distance:continue
		distance=origin.distance_to(hit)
		result={"kind":"wall","style":wall.wallStyleId}
		if wall.openingType=="window" and hit.y>.83 and hit.y<2.32:
			result={"kind":"window","id":str(i),"wall":wall,"prompt":"Raise blind" if shades.has(str(i)) else "Lower blind"}
	var rocker:Dictionary=view.switches.hit(origin,ray,distance)
	return rocker if rocker else result

func sound(effect:String) -> void:
	if builder.game is Node and is_instance_valid(builder.game.get("sound")):builder.game.sound.play_effect(effect)

func use() -> void:
	if builder.building or builder.touring or not builder.looking:return
	if seated:
		stand()
		builder.aim()
		return
	if not current:return
	match current.kind:
		"parent":
			var lines:Array=TALK[0 if current.id=="parent-0" else 1]
			var index:int=conversation.get(current.id,0)
			say("%s   “%s”"%[current.name,lines[index%lines.size()]])
			conversation[current.id]=index+1
		"furniture":interact()
		"window":blind()
		"lights":
			var on:bool=not view.ceiling_on
			view.switch_lights(on,shades)
			sound("tap")
			say("Lights on" if on else "Lights off")
		"switch":
			if not view.switches.circuits.has(current.tile):return
			var on:bool=view.toggle_lights(current.tile)
			sound("tap")
			say("Lights on" if on else "Lights off")
		"floor":
			var cell:=Vector2i(floori(current.point.x*2.),floori(current.point.z*2.))
			for tile in builder.draft.plan.cells:
				if tile.x==cell.x and tile.y==cell.y:
					var surface:="Bare slab" if builder.draft.level else "Bare earth"
					say(surface+"   ·   Build → Floors to finish it." if tile.get("unfinished",false) else str(tile.surfaceId).replace("-"," ").capitalize())
					break
		"wall":say(str(current.style).replace("-"," ").capitalize())
	if builder.looking:builder.aim()

func blind() -> void:
	sound("page")
	if shades.has(current.id):
		shades[current.id].queue_free()
		shades.erase(current.id)
		view.shades_changed(shades)
		return
	var wall:Dictionary=current.wall
	var shade:=Node3D.new()
	view.room.add_child(shade)
	shades[current.id]=shade
	var normal:Vector2=({"east":Vector2.LEFT,"west":Vector2.RIGHT,"north":Vector2.DOWN,"south":Vector2.UP})[wall.edge]
	shade.set_meta("bay",Vector2i(wall.x*2+1-normal.x,wall.y*2+1-normal.y))
	view.shades_changed(shades)
	var pos:Vector2=Vector2(wall.x+.5,wall.y+.5)*.5-normal*.177
	shade.position=Vector3(pos.x,2.28,pos.y)
	if normal.x:shade.rotation.y=PI*.5
	box(shade,Vector3(0,-.714,0),Vector3(.497,1.43,.022),"dac59c")
	box(shade,Vector3(0,-1.43,0),Vector3(.499,.05,.04),"704235")
	shade.scale.y=.03
	shade.create_tween().tween_property(shade,"scale:y",1.,.28)

func box(parent:Node3D,point:Vector3,extent:Vector3,color:String) -> MeshInstance3D:
	var inst:=MeshInstance3D.new()
	var cube:=BoxMesh.new()
	cube.size=extent
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color(color)
	mat.roughness=1.
	cube.material=mat
	inst.mesh=cube
	parent.add_child(inst)
	inst.position=point
	return inst

func new_effect(model:Node3D) -> Node3D:
	var obj:=Node3D.new()
	obj.name="InUse"
	if regional:obj.process_mode=Node.PROCESS_MODE_PAUSABLE
	model.add_child(obj)
	obj.scale=Vector3.ONE/model.scale
	return obj

const ParlorArt=preload("res://scripts/parlor_art.gd")

func activity(id:String) -> String:
	return action_for(id,view.draft.catalog.get(id,{}))

static func action_for(id:String,definition:Dictionary) -> String:
	var action:String=definition.get("action","")
	if definition.get("category") in ParlorArt.SIZES:return definition.category
	if action:return action
	match id:
		"vanity","counter-sink":return "sink"
		"counter":return "coffee-table"
		"island":return "table-two"
	return id

func interact() -> void:
	var id:String=current.id
	var kind:=activity(current.definitionId)
	var model:Node3D=view.furnishings.get_node_or_null(id)
	if not model:return
	var old:=model.get_node_or_null("InUse")
	if kind=="bath":
		if view.occupied_baths.has(id):
			say("Someone is using this bath.")
			return
		if not old:
			var bath:=Bath.new()
			bath.name="InUse"
			model.add_child(bath)
			bath.changed.connect(func():
				if builder.looking and not builder.building:builder.aim())
			bath.run(model.get_meta("basin"))
			sound("tap")
		elif old.draining:return
		elif not old.full:
			old.drain()
			sound("tap")
		else:
			seated=id
			sitting_at=view.motion.position
			standing_look=Vector2(view.yaw,view.pitch)
			var lengthwise:=model.basis.x.normalized()
			view.seated_eye=model.position-lengthwise*old.basin.r.x*.49+Vector3.UP*(old.basin.height+.34)
			view.yaw=atan2(-lengthwise.x,-lengthwise.z)
			view.pitch=-.43
			view.eye_camera()
			sound("chair")
			say("Click or move to step out and drain the bath.")
		return
	if kind in ["rug","runner","kilim"]:
		var def:Dictionary=view.draft.catalog[current.definitionId]
		var reverse:=not bool(model.get_meta("reverse",false))
		model.set_meta("reverse",reverse)
		var carpet:=model as MeshInstance3D
		if def.get("family",""):carpet.mesh=view.art.collection_mesh(def,reverse)
		else:carpet.mesh=view.art.carpet_mesh(kind,float(def.width)*.5-.044,float(def.height)*.5-.044,reverse)
		sound("page")
		say("Showing the reverse weave." if reverse else "Original weave restored.")
		return
	if kind in ["range","fridge","table-two","coffee-table"]:
		if ordering:return
		if regional and not pantry:
			update_pantry()
			return
	if kind in ParlorArt.SIZES:
		if builder.touring or not builder.session or not builder.session.visit_id:
			say("Play during a home visit.")
			return
		var looking:bool=builder.looking
		builder.unlock()
		builder.hud.hide()
		var parlor:=preload("res://scripts/parlor.gd").new()
		builder.dialog=parlor
		builder.add_child(parlor)
		parlor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		parlor.closed.connect(func():
			builder.dialog=null
			if looking:builder.capture()
			if not builder.looking:builder.hud.show())
		parlor.enter(builder.game,{"visitId":builder.session.visit_id,"objectId":id,"sku":kind})
		return
	if kind=="wardrobe":
		if not builder.closet.can_use():
			if not builder.guest:say("Use the wardrobe where you sleep, or sleep here to move back in.")
			elif builder.admission=="key":say("Sleep in a bed here to move in and use this wardrobe.")
			else:say("You need a house key and a bed here to use this wardrobe.")
			return
		builder.closet.toggle(model)
		return
	if kind=="dresser":
		# Capture the destination before freeing the open-state marker.
		var destination:=0. if old else .322
		var previous:Tween=model.get_meta("motion") if model.has_meta("motion") else null
		if previous:previous.kill()
		var slide:=model.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		if regional:slide.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		model.set_meta("motion",slide)
		if old:old.free()
		else:new_effect(model)
		slide.tween_property(model.get_node("Drawer"),"position:z",destination,.32)
		slide.finished.connect(func():
			if not regional and builder.looking and not builder.building:builder.aim())
		sound("rack_slide")
		return
	if old:
		if kind=="toilet":return
		if kind=="washer":
			old.get_node("Cycle").toggle()
			return
		if kind in ["table-two","coffee-table"] and old==plating and cooked and (regional or builder.session):
			update_pantry("eat",model)
			return
		if kind=="range":
			plating=null
			meal=old.get_meta("meal")
			say("Take your "+meal.to_lower()+" to a table.")
		elif kind=="table-two":
			say("Finished "+str(dishes.get(id,"breakfast"))+".")
			dishes.erase(id)
		model.remove_child(old)
		old.queue_free()
		if kind in ["floor-lamp","nightstand"]:view.rebound()
		sound("ceramic" if kind in ["coffee-table","table-two","range"] else "tap")
		return
	match kind:
		"bed","sofa","armchair","chair":
			seated=id
			sitting_at=view.motion.position
			standing_look=Vector2(view.yaw,view.pitch)
			# Keep the walkable return point outside the furniture collider.
			var bed:=kind=="bed"
			var forward:=model.basis.z.normalized()
			var cushion:=float(model.get_meta("seat_height",.41))
			var eyes:float=float(model.get_meta("eye_height",.92)) if bed else cushion+preload("res://scripts/world_scale.gd").SEATED_RISE
			view.seated_eye=model.position+forward*float(model.get_meta("eye_z",-.4 if bed else .08))+Vector3.UP*eyes
			view.yaw=atan2(-forward.x,-forward.z)
			view.pitch=.62 if bed else -.12
			view.eye_camera()
			sound("chair")
			say("Click or move to get up.")
			if bed and builder.session and builder.admission!="invite":builder.session.sleep_here(id)
		"floor-lamp","nightstand":
			var light:=OmniLight3D.new()
			light.name="Bulb"
			# Light passes through the shade. Keep the bulb and metal socket
			# from casting a shadow over their own emitter.
			light.shadow_caster_mask&=~view.LAMP_HOUSING
			new_effect(model).add_child(light)
			light.position=model.get_meta("light_point",Vector3.UP*(1.43 if kind=="floor-lamp" else .85))
			light.light_color=model.get_meta("light_tint",Color("ffd782"))
			light.omni_range=3.
			light.light_energy=2.25
			view.rebound()
			sound("tap")
		"tv":
			var screen:=preload("res://scripts/home_tv.gd").new()
			new_effect(model).add_child(screen)
			screen.setup(self)
			screen.position=model.get_meta("screen_center",screen.position)
			screen.scale=Vector3.ONE*float(model.get_meta("screen_scale",1.))
			sound("tap")
		"desk":
			if builder.guest:say("Only the resident can sign in here.")
			elif builder.session:builder.read_local("desk")
			else:
				builder.unlock()
				builder.game.open_notes()
		"bookcase":
			say(RECIPES[recipe%RECIPES.size()])
			recipe+=1
			sound("page")
		"plants":
			herbs=true
			say("Picked fresh herbs for breakfast.")
			sound("chop")
		"fridge":take_ingredients()
		"range":
			if not eggs:
				say("Get ingredients from the refrigerator first.")
				return
			if regional or builder.session:update_pantry("cook",model)
			else:cook(model,{"name":"herb omelet" if herbs else "omelet","id":"omelet"})
		"table-two","coffee-table":
			var table:=new_effect(model)
			table.position.y=float(model.get_meta("top"))+.001
			if meal:
				# Placing the dish ends the carry prompt immediately, including
				# when the player sits and plates it before the notice expires.
				if regional:builder.tell("",0.)
				else:builder.timeout=0
				plating=table
				dishes[id]=meal
				breakfast.serve(table,cooked.id,false,meal.to_lower().begins_with("herb"))
				meal=""
			elif kind=="table-two":
				breakfast.serve(table,"",false)
				dishes[id]="the place setting"
			else:breakfast.serve(table,"coffee",false)
			sound("ceramic")
		"washer":
			var cycle:=preload("res://scripts/home_laundry.gd").new()
			new_effect(model).add_child(cycle)
			cycle.start(self)
		"sink","toilet","shower":
			if kind=="shower" and builder.session and not builder.closet.shower(model):return
			var water:=new_effect(model)
			if kind=="toilet":Water.flush(water)
			else:Water.run_tap(water,kind=="shower")
			if builder.game is Node and is_instance_valid(builder.game.get("sound")):
				builder.game.sound.spatial("splash" if kind=="toilet" else "handwash",water,Vector3.UP*.57,.42)
			water.tree_exited.connect(refresh_hint.bind(id),CONNECT_DEFERRED)

func refresh_hint(id:String) -> void:
	if not regional and is_inside_tree() and builder.looking and not builder.building and current.get("id")==id:builder.aim()
