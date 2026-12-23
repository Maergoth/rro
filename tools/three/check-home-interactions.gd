extends "check-home-builder.gd"
const Wash=preload("res://scripts/home_laundry.gd")
const Water=preload("res://scripts/home_water.gd")
const Bath=preload("res://scripts/home_bath.gd")
var notepad:=false
func open_notes() -> void:notepad=true

func drawer_check(b:Builder,model:Node3D) -> void:
	var drawer:=model.get_node("Drawer") as MeshInstance3D
	var cam:=b.view.lens
	var prior:=cam.transform
	b.capture()
	# Stand close enough that a ray through the pull misses the cabinet.
	var pull:=drawer.get_aabb().end.z
	cam.look_at_from_position(model.to_global(Vector3(0,LocalWalk.EYE,.74)),drawer.to_global(Vector3(0,.77,pull)))
	b.aim()
	check(b.action_hint=="Close drawer","Open drawer front is outside the interaction target")
	var click:=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	for down in [true,false]:
		click.pressed=down
		root.push_input(click,true)
	(model.get_meta("motion") as Tween).custom_step(.45)
	check(not model.has_node("InUse") and is_zero_approx(drawer.position.z),"Drawer did not retract when closed")
	check(b.interactions.current.get("id")!=str(model.name),"Stale target where the open drawer used to be")
	cam.look_at_from_position(model.to_global(Vector3(.1,LocalWalk.EYE,1.13)),model.to_global(Vector3(0,.77,.21)))
	b.aim()
	check(b.action_hint=="Open drawer","Dresser prompt did not reset")
	press(b,KEY_E)
	(model.get_meta("motion") as Tween).custom_step(.12)
	check(drawer.position.z>0. and drawer.position.z<.31,"Drawer did not start reopening")
	press(b,KEY_F)
	(model.get_meta("motion") as Tween).custom_step(.45)
	check(not model.has_node("InUse") and is_zero_approx(drawer.position.z),"Reversing a partial slide stuck the drawer open")
	await shot("dresser-closed")
	cam.transform=prior

func washer_check(b:Builder,item:Dictionary) -> void:
	var model:=b.view.furnishings.get_node(item.id) as Node3D
	var glass:=model.get_node("Glass") as MeshInstance3D
	var cycle:=model.get_node("InUse/Cycle") as Wash
	var target:=item.merged({"kind":"furniture"})
	var cam:=b.view.lens
	var prior:=cam.transform
	cam.look_at_from_position(model.to_global(Vector3(.26,.81,1.47)),model.to_global(Vector3(0,.514,.36)))
	var use:=b.interactions
	check(use.aim(target,b.pointer)=="Pause wash" and not model.get_node("Towels").visible,"Wash did not start")
	cycle._process(3.)
	await shot("washer")
	use.aim(target,b.pointer)
	use.use()
	var at:=cycle.time
	check(not cycle.is_processing() and use.aim(target,b.pointer)=="Resume wash","Pause washer")
	await process_frame
	check(cycle.time==at,"Paused wash advanced")
	use.use()
	check(cycle.is_processing(),"Resume washer")
	cycle._process(6.)
	check(cycle.stage==2,"Rinse stage")
	cycle._process(6.)
	check(cycle.stage==3,"Spin stage")
	await shot("spin")
	cycle._process(6.)
	check(not cycle.is_processing() and use.aim(target,b.pointer)=="Collect laundry","Wash ended")
	await shot("clean")
	use.aim(target,b.pointer)
	use.use()
	check(not model.has_node("InUse") and not glass.material_override and model.get_node("Towels").visible,"Remove laundry")
	await shot("empty")
	cam.transform=prior

func water_check(b:Builder,item:Dictionary) -> void:
	var model:=b.view.furnishings.get_node(item.id) as Node3D
	var effect:=model.get_node("InUse")
	var target:=item.merged({"kind":"furniture"})
	var fixture_id:String=item.definitionId
	var cam:=b.view.lens
	var prior:=cam.transform
	var eye:=Vector3(.14,.94,.442)
	var look:=Vector3(.048,.35,.078)
	if fixture_id in ["sink","counter-sink","vanity"]:
		eye=Vector3(.26,1.34,.61)
		look=Vector3(0,.98,0.)
	elif fixture_id=="shower":
		eye=Vector3(.14,1.32,1.62)
		look=Vector3(0,1.,0.)
	cam.look_at_from_position(model.position+eye,model.position+look)
	if fixture_id=="toilet":
		var pool:=model.get_node("Pool") as MeshInstance3D
		var rest:=pool.position.y
		var cycle:=get_processed_tweens().back() as Tween
		cycle.pause()
		b.interactions.aim(target,b.pointer)
		b.interactions.use()
		check(effect==model.get_node("InUse"),"Double-click interrupted the flush")
		cycle.custom_step(.85)
		check(pool.position.y>rest and pool.material_override.get_shader_parameter("spin")>.95,"Missing initial swirl")
		await shot("swirl")
		cycle.custom_step(1.37)
		check(pool.position.y<rest-.08,"Water failed to drain")
		await shot("drain")
		cycle.custom_step(1.5)
		await process_frame
		check(not model.has_node("InUse") and not pool.material_override and is_equal_approx(pool.position.y,rest),"Flush did not refill and reset")
		await shot("refill")
	else:
		check(effect.get_child_count()==2 and effect.get_child(0) is MultiMeshInstance3D,"Missing jet or splash for "+fixture_id)
		await shot(fixture_id)
		check(b.interactions.aim(target,b.pointer).begins_with("Stop"),"No stop prompt for "+fixture_id)
		b.interactions.use()
		check(not model.has_node("InUse"),"Running water did not turn off")
	cam.transform=prior

# Probe the actual mesh. A solid lid over a sink, or an ornament higher than
# the table surface, can leave a valid interaction floating in mid-air.
func hit_distance(faces:PackedVector3Array,from:Vector3,direction:Vector3) -> float:
	var nearest:=INF
	for i in range(0,faces.size(),3):
		var hit:Variant=Geometry3D.ray_intersects_triangle(from,direction,faces[i],faces[i+1],faces[i+2])
		if hit!=null:nearest=minf(nearest,from.distance_to(hit))
	return nearest

func appliance_cycle(b:Builder,model:MeshInstance3D,faces:PackedVector3Array) -> bool:
	var cycle:=model.get_node_or_null("InUse/Cycle") as Wash
	var glass:=model.get_node_or_null("Glass") as MeshInstance3D
	var towels:=model.get_node_or_null("Towels") as MeshInstance3D
	if not cycle or not glass or not towels or towels.visible or not glass.material_override:return false
	for surface in [cycle.panel.position,glass.position]:
		if hit_distance(faces,surface+Vector3.BACK*.3,Vector3.FORWARD)<.301:return false
	cycle._process(3.)
	press(b,KEY_F)
	if not cycle.paused or b.action_hint!="Resume wash":return false
	press(b,KEY_E)
	if cycle.paused:return false
	cycle._process(18.)
	if b.action_hint!="Collect laundry":return false
	press(b,KEY_F)
	return not model.has_node("InUse") and towels.visible and not glass.material_override

func use_design(b:Builder,item:Dictionary,model:MeshInstance3D,faces:PackedVector3Array) -> bool:
	var use:=b.interactions
	var view:=b.view
	var key:String=item.definitionId
	var def:Dictionary=b.draft.catalog[key]
	# Stand on the local +Z side. The real crosshair and both action
	# keys must still work after turning a model on the half-tile grid.
	var depth:=float(def.height)*.25+.58
	var eye:=model.to_global(Vector3(0,LocalWalk.EYE,depth))
	view.motion.position=Vector2(eye.x,eye.z)*2.
	view.yaw=model.rotation.y
	view.pitch=atan2(float(model.get_meta("top"))*.45-eye.y,depth)
	view.eye_camera()
	b.aim()
	var hint:=b.action_hint
	if use.current.get("id")!=item.id or hint.is_empty():return false
	var original:=model.mesh
	var recipe:=use.recipe
	var ambient:=view.lens.environment.ambient_light_energy
	use.herbs=false
	use.eggs=false
	if def.action=="range":
		press(b,KEY_E)
		if model.has_node("InUse") or not b.notice.begins_with("Get ingredients"):return false
		use.take_ingredients()
	if def.action=="desk":notepad=false
	if def.action=="tv":use.pantry={"recipes":[{"name":"Omelet"}]}
	press(b,KEY_E)
	var effect:=model.get_node_or_null("InUse") as Node3D
	match def.action:
		"bed","sofa","armchair","chair":
			var local:=model.to_local(view.lens.global_position)
			check(use.seated==item.id and b.action_hint.begins_with("Stand up"),"Missing seated state on "+key)
			check(is_zero_approx(local.x) and absf(local.z)<depth-.58 and local.y>.6 and local.y<LocalWalk.EYE,"Eye outside "+key)
			if def.action=="bed" or model.has_meta("eye_height"):
				var mount:=Vector3(0,model.get_meta("eye_height",0.),model.get_meta("eye_z",0.))
				check(local.is_equal_approx(mount),"Incorrect camera mount on "+key)
			else:
				var seat:float=model.get_meta("seat_height")
				check(is_equal_approx(local.y-seat,LocalWalk.ScaleGuide.SEATED_RISE),"Camera missed cushion on "+key)
			check(view.seated_eye==view.lens.position,"Camera missed seated mount on "+key)
		"rug":
			check(model.get_meta("reverse",false) and model.mesh!=original,"Missing reverse weave on "+key)
			check(hash(model.mesh.surface_get_arrays(0))!=hash(original.surface_get_arrays(0)),"Identical carpet faces on "+key)
		"plants":return use.herbs and b.notice.begins_with("Picked")
		"bookcase":return use.recipe==recipe+1 and b.notice==use.RECIPES[recipe%use.RECIPES.size()]
		"floor-lamp","nightstand":
			if not effect or effect.get_child_count()!=1:return false
			var bulb:=effect.get_child(0) as OmniLight3D
			if not bulb or not model.has_meta("light_point") or not model.has_meta("light_tint"):return false
			check(bulb.position==model.get_meta("light_point") and model.get_aabb().has_point(bulb.position),"Misplaced bulb on "+key)
			check(bulb.light_color==model.get_meta("light_tint") and bulb.light_energy>0.,"Unlit lamp on "+key)
			check_shade(model,key,true)
			check((model.layers&bulb.shadow_caster_mask)==0 and (model.layers&view.lens.cull_mask)!=0,"Shade blocks its bulb or became invisible on "+key)
			var index:=view.ray_lights.find(bulb)*view.hardware.Effect.LIGHT_FLOATS
			check(view.lens.environment.ambient_light_energy>ambient and index>=0,"Missing ambient contribution on "+key)
			check(view.hardware.collect_lights(view) and index>=0 and view.hardware.lamps[index+7]==-1.,"Missing omnidirectional lighting on "+key)
			press(b,KEY_F)
			check_shade(model,key,false)
			return not model.has_node("InUse") and not view.ray_lights.has(bulb) and \
				is_equal_approx(view.lens.environment.ambient_light_energy,ambient) and view.hardware.collect_lights(view)
		"sink":
			if not effect or effect.get_child_count()!=2 or b.action_hint!="Stop tap":return false
			var nozzle:=Water.TAP-Vector3.UP*.001
			check(absf(hit_distance(faces,nozzle,Vector3.UP)-.001)<.0001,"Disconnected nozzle on "+key)
			check(absf(nozzle.y-hit_distance(faces,nozzle,Vector3.DOWN)-.737)<.002,"Blocked drain on "+key)
		"coffee-table","table-two":
			if not effect or effect.get_child_count()!=1 or not effect.get_child(0) is MeshInstance3D:return false
			check(b.action_hint==("Finish coffee" if def.action=="coffee-table" else "Clear the table"),"Missing clear prompt on "+key)
			for x in [-.25,.001,.208]:
				var at:=effect.position+Vector3(x,.05,.003)
				check(absf(hit_distance(faces,at,Vector3.DOWN)-.051)<.004,"Unsupported place setting on "+key)
		"range":
			if not effect or use.plating!=effect or use.eggs or effect.get_meta("meal","")!="omelet":return false
			if def.get("compact",false):
				check(is_zero_approx(effect.position.z) and effect.basis.x.is_equal_approx(Vector3.BACK),"Mini skillet should face the cook")
			# Four supports must meet the bottom of the served skillet.
			for i in 4:
				var at:=effect.position+Vector3.RIGHT.rotated(Vector3.UP,PI*.5*i)*.112+Vector3.UP*.05
				check(absf(hit_distance(faces,at,Vector3.DOWN)-.053)<.004,"Skillet missed burner on "+key)
			press(b,KEY_F)
			check(use.meal=="omelet" and not model.has_node("InUse"),"Cannot pick up food on "+key)
			use.meal=""
			use.cooked={}
			return true
		"fridge":
			use.pantry={"recipes":[{"name":"Omelet"},{"name":"French toast"}]}
			use.choice=0
			use.scroll(1)
			check(use.choice==1 and b.action_hint.contains("French toast"),"Recipe browsing failed on "+key)
			use.choice=0
			use.pantry={}
			return use.eggs
		"washer":return appliance_cycle(b,model,faces)
		"desk":
			b.capture()
			return notepad and b.looking
		"wardrobe","dresser":
			if not effect or not model.has_meta("motion"):return false
			(model.get_meta("motion") as Tween).custom_step(.55)
			if def.action=="wardrobe":
				check(model.get_node("Hinge1").rotation.y>1.4 and effect.get_child_count()>0,"Cannot open "+key)
			else:check(model.get_node("Drawer").position.z>.31,"Drawer stuck in "+key)
		"tv":
			var screen:=model.get_node_or_null("InUse/Screen") as MeshInstance3D
			if not screen or not model.has_meta("screen_center") or not model.has_meta("screen_scale"):return false
			check(screen.position==model.get_meta("screen_center") and is_equal_approx(screen.scale.x,model.get_meta("screen_scale")),"Wrong display mount on "+key)
			var channel:int=screen.get("station")
			use.scroll(1)
			check(screen.get("station")!=channel,"Channel change failed on "+key)
			use.pantry={}
		"toilet":
			var pool:=model.get_node_or_null("Pool") as MeshInstance3D
			if not pool or not effect or not pool.material_override:return false
			var flush:=get_processed_tweens().back() as Tween
			flush.custom_step(.85)
			if pool.position.y<=Water.LEVEL:return false
			flush.custom_step(Water.FLUSH_TIME)
			return not pool.material_override and is_equal_approx(pool.position.y,Water.LEVEL)
		"shower":
			if not effect or effect.get_child_count()!=2 or b.action_hint!="Stop shower":return false
		"bath":
			var bath:=effect as Bath
			if not bath or not bath.pool.mesh or not b.action_hint.contains("Click to drain"):return false
			var start:=bath.pool.position.y
			bath.animation.custom_step(1.)
			if bath.pool.position.y<=start or bath.full or not bath.tap.visible:return false
			press(b,KEY_F)
			if not bath.draining or bath.tap.visible or not b.action_hint.begins_with("Draining"):return false
			bath.animation.custom_step(2.)
			if model.has_node("InUse") or b.action_hint!=hint:return false
			press(b,KEY_E)
			bath=model.get_node("InUse")
			bath.animation.custom_step(4.2)
			if not bath.full or bath.tap.visible or b.action_hint!="Soak in bath":return false
			press(b,KEY_F)
			if use.seated!=item.id or not b.action_hint.begins_with("Step out"):return false
			var local:=model.to_local(view.lens.global_position)
			check(local.x<0. and local.y>bath.pool.position.y and absf(local.z)<.02,"Bath camera outside "+key)
			var peer:={"id":"visitor","displayName":"Ari","appearance":{}}
			use.share_bath(peer)
			check(peer.get("activity")=="bath","Soaking is visible to other players")
			press(b,KEY_E)
			if use.seated or not bath.draining:return false
			bath.animation.custom_step(3.)
			view.occupants([peer],"me")
			check(view.occupied_baths.has(item.id) and view.actors.has("visitor"),"Find the matching bath for "+key)
			if view.actors.has("visitor"):
				var seen:Dictionary=view.actors.visitor
				seen.private_pose.animate(view.lens,.1)
				check(seen.private_pose.seat.y>0 and seen.actor.rig.has_node("Mannequin"),"Seated visitor for "+key)
			peer.x=-1.
			view.occupants([peer],"me")
			check(not view.occupied_baths and not view.actors.has("visitor"),"Retire stale bath pose for "+key)
			return not model.has_node("InUse") and b.action_hint==hint and view.lens.global_position.is_equal_approx(eye)
		"pool-table","dart-board","pinball":
			return hint.begins_with("Play or watch") and b.notice.contains("home visit")
		_:return false
	press(b,KEY_F)
	if def.action in ["wardrobe","dresser"]:
		(model.get_meta("motion") as Tween).custom_step(.55)
		if def.action=="dresser" and not is_zero_approx(model.get_node("Drawer").position.z):return false
		if def.action=="wardrobe" and not is_zero_approx(model.get_node("Hinge1").rotation.y):return false
	return not use.seated and view.lens.global_position.is_equal_approx(eye) and \
		not model.has_node("InUse") and model.mesh==original and b.action_hint==hint

func check_shade(model:MeshInstance3D,key:String,powered:bool) -> void:
	var shell:=model.get_node_or_null("Shade") as MeshInstance3D
	check(shell!=null and shell.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Missing transmissive shell on "+key)
	if not shell:return
	var lit:=shell.get_active_material(0) as ShaderMaterial
	check(lit.shader==preload("res://scripts/lamp_shade.gdshader") and lit.get_shader_parameter("power")==float(powered),"Shade state on "+key)
	check(lit.get_shader_parameter("bulb")==model.get_meta("light_point") and lit.get_shader_parameter("tint")==model.get_meta("light_tint"),"Wrong tint or centre on "+key)
	check(model.get_meta("top")>=shell.get_aabb().end.y and shell.mesh.get_surface_count()==1,"Lamp exceeds interaction target on "+key)
	check(lit.get_shader_parameter("fabric")==(key in ["floor-lamp","nightstand","orchard-lamp","sakura-lantern","royale-arc"]),"Wrong shade finish on "+key)
	if lit.get_shader_parameter("fabric"):
		var paint:=model.mesh.surface_get_material(0) as ShaderMaterial
		check(lit.get_shader_parameter("woven")==paint.get_shader_parameter("woven") and lit.get_shader_parameter("quality")==paint.get_shader_parameter("quality"),"Missing fabric detail on "+key)
	if powered:
		check(shell.mesh.surface_get_material(0).get_shader_parameter("power")==0.,"Power leaked to another copy of "+key)

func collection_check(b:Builder) -> int:
	# The estate can only hold 80 items. Rotate one owned piece at a time
	# through the same empty room and undo each move back to storage.
	var data:=fixture("estate")
	var designs:Array=data.furniture.filter(func(def):return not def.get("family","").is_empty())
	var groups:={}
	var draft:=b.draft
	# Walkthrough mode delays the catalog until the editor is first opened.
	b.prepare_catalog()
	b.catalog.switch("Furniture")
	for def in designs:
		var exclusive:bool=def.rarity in ["purple","orange"]
		check(def.auctionOnly==(def.rarity=="purple") and def.rewardOnly==(def.rarity=="orange"),"Incorrect source for "+def.id)
		if def.collection:check(exclusive==(def.collection in ["royale","glacier","solstice"]),"Wrong set grade on "+def.id)
		check(b.catalog.cards.has(def.id) and b.catalog.cards[def.id].disabled==exclusive,"Catalog availability on "+def.id)
		check(draft.purchase_issue(def.id,false).is_empty()!=exclusive,"Direct purchase rule for "+def.id)
		var base:Dictionary=draft.catalog.get("rug" if def.carpet else def.category,def)
		var stat_ok:bool=def.stat in ["luck","charisma","stamina"] if def.carpet else def.stat==base.stat
		var ratio:=.5 if def.get("compact",false) else 1.
		check(stat_ok and is_equal_approx(def.bonus,base.bonus*ratio) and def.action==b.interactions.activity(base.id),"Inconsistent category on "+def.id)
		if def.get("compact",false):
			check(def.width==1 and def.height==1 and b.catalog.cards[def.id].tooltip_text.contains("Half the stat bonus"),"Missing compact guidance on "+def.id)
		if def.collection:groups[def.collection]=groups.get(def.collection,0)+1
	check(groups=={"harbor":10,"orchard":10,"foundry":10,"sakura":10,"metro":10,
		"royale":10,"solstice":10,"glacier":10},"Incomplete collections. Refresh the housing fixtures.")
	var grades:={}
	for def in data.furniture:
		if def.category=="range" and not def.get("compact",false):grades[def.rarity]=grades.get(def.rarity,0)+1
	check(designs.filter(func(def):return def.get("compact",false)).size()==4,"Missing compact appliances. Refresh housing fixtures.")
	check(grades=={"green":5,"blue":5,"purple":3,"orange":1},"Stove tiers are incomplete")
	var base_boxes:=0
	var geometry:={}
	for i in designs.size():
		if i%100==0:
			# Keep each batch within the real home inventory limit.
			data.inventory.clear()
			for row in designs.slice(i,i+100):
				data.inventory.append({"id":"owned-"+row.id,"definitionId":row.id})
			draft.setup(data)
			b.view.refresh()
			b.catalog.switch("Storage")
			base_boxes=draft.collision().boxes.size()
		var def:Dictionary=designs[i]
		var key:String=def.id
		check(b.catalog.cards.has(key) and not b.catalog.cards[key].disabled,"Missing stored piece "+key)
		var item:=draft.candidate(key,"owned-"+key)
		item.rotation=90*(i%4)
		item.x=3.5
		item.y=2.5
		check(draft.placement_issue(item).is_empty(),"Cannot place owned "+key)
		b.view.hold(item)
		var preview:=(b.view.ghost as MeshInstance3D).mesh
		b.view.clear_ghost()
		draft.move(item)
		b.view.refresh()
		var model:=b.view.furnishings.get_node_or_null(item.id) as MeshInstance3D
		check(model and model.is_visible_in_tree() and model.mesh and model.mesh==preview,"Missing or inconsistent preview for "+key)
		if model and model.mesh:
			var faces:=model.mesh.get_faces()
			var signature:=[hash(faces)]
			for child in model.get_children():
				if child is MeshInstance3D:signature.append(hash(child.mesh.get_faces()))
			var shape:=hash(signature)
			check(not geometry.has(shape),"Duplicate geometry for %s and %s"%[key,geometry.get(shape,"")])
			geometry[shape]=key
			check(model.mesh.get_surface_count()==1 and faces.size()>0,"Missing or unbatched mesh for "+key)
			check(model.mesh.surface_get_material(0)==b.view.art.paint,"Room finish missing on "+key)
			var box:=model.transform*model.get_aabb()
			var target:AABB=b.view.targets[item.id]
			check(box.is_finite() and target.grow(.012).encloses(box) and absf(box.position.y)<.012,"Outside footprint or off floor for %s %s"%[key,box])
			check(box.size.x>.1 and box.size.z>.1 and box.size.y>(.001 if def.carpet else .1) and box.end.y<b.view.WALL_HEIGHT,"Invalid dimensions for "+key)
			check(b.view.motion.map.boxes.size()==base_boxes+int(not def.carpet),"Wrong walking collision on "+key)
			check(use_design(b,item,model,faces),"Interaction or reset failed for "+key)
		draft.history(false)
		check(not draft.dirty() and draft.costs==0 and draft.stored.has(item.id),"Storage or cost changed for "+key)
	b.view.refresh()
	check(geometry.size()==designs.size(),"Missing designs from the geometry check")
	return geometry.size()

func run() -> void:
	root.unfocusable=true
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var b:=Offline.new()
	root.add_child(b)
	var data:=fixture("estate")
	var objects:Array=data.home.layout.objects
	objects.clear()
	for def in data.furniture:
		if def.get("family",""):continue
		var i:=objects.size()
		var key:String=def.id
		objects.append({"id":"item-"+key,"definitionId":key,"rotation":0,"x":(i%6)*3,"y":floori(i/6.)*3})
	b.setup(self,data,false)
	await process_frame
	check(not b.building and b.looking,"Use mode on entry")
	if DisplayServer.get_name()!="headless":
		for i in 6:await RenderingServer.frame_post_draw
		var faucet:Dictionary=objects.filter(func(obj):return obj.definitionId=="sink").front()
		for i in 3:
			await process_frame
			b.capture()
			b.interactions.aim(faucet.merged({"kind":"furniture"}),b.pointer)
			var start:=Time.get_ticks_usec()
			var count:=preload("res://scripts/room_loading.gd").pipeline_count()
			b.interactions.use()
			var click:=Time.get_ticks_usec()-start
			await RenderingServer.frame_post_draw
			print("Tap %d click %.3f ms, frame %.3f ms, new pipelines %d"%[i,click*.001,(Time.get_ticks_usec()-start)*.001,preload("res://scripts/room_loading.gd").pipeline_count()-count])
			b.capture()
			b.interactions.aim(faucet.merged({"kind":"furniture"}),b.pointer)
			b.interactions.use()
	var use:=b.interactions
	var order:=["toilet","shower","sink","bed","sofa","armchair","chair","bookcase","fridge","plants","range","range",
		"table-two","coffee-table","wardrobe","dresser","floor-lamp","nightstand","tv","washer",
		"rug","runner","kilim","counter","counter-sink","island","vanity","desk"]
	for key in order:
		var item:Dictionary=objects.filter(func(obj):return obj.definitionId==key).front()
		var label:=use.aim(item.merged({"kind":"furniture"}),b.pointer)
		check(not label.is_empty(),"Missing hint "+key)
		var eye:=b.view.lens.position
		use.use()
		if key in ["floor-lamp","nightstand"]:
			var lamp:=b.view.furnishings.get_node(item.id) as MeshInstance3D
			check_shade(lamp,key,true)
			use.aim(item.merged({"kind":"furniture"}),b.pointer)
			use.use()
			check_shade(lamp,key,false)
			use.aim(item.merged({"kind":"furniture"}),b.pointer)
			use.use()
		if key in ["bed","sofa","armchair","chair"]:
			var expected:=.92 if key=="bed" else (.41 if key=="chair" else .456)+LocalWalk.ScaleGuide.SEATED_RISE
			check(use.seated==item.id and is_equal_approx(b.view.lens.position.y,expected),"Sit on "+key)
			b.view.look(Vector2(35.,25.))
			check(b.view.lens.position==b.view.seated_eye,"Stay seated while looking around")
			b.click(true)
			check(b.view.lens.position==eye and not use.seated,"Stand beside "+key)
		elif key=="bookcase":check(use.recipe==1,"Read recipe")
		elif key=="fridge":check(use.eggs,"Take eggs")
		elif key=="plants":check(use.herbs,"Pick herbs")
		elif key in ["rug","runner","kilim"]:
			var model:=b.view.furnishings.get_node(item.id) as MeshInstance3D
			var original:=model.mesh
			check(model.get_meta("reverse",false),"Carpet did not reverse")
			use.aim(item.merged({"kind":"furniture"}),b.pointer)
			use.use()
			check(model.mesh!=original and not model.get_meta("reverse",false),"Carpet did not restore weave")
		elif key!="desk" and not (key=="range" and use.meal):
			check(b.view.furnishings.get_node(item.id).has_node("InUse"),"No effect for "+key)
			if key in ["sink","counter-sink","vanity","toilet","shower"]:await water_check(b,item)
			if key=="washer":await washer_check(b,item)
			if key in ["dresser","wardrobe","nightstand"]:
				var model:=b.view.furnishings.get_node(item.id) as Node3D
				var cam:=b.view.lens
				var prior:=cam.transform
				if key!="nightstand":
					use.use()
					use.use()
					var tween:=model.get_meta("motion") as Tween
					tween.custom_step(.6)
					if key=="dresser":check(model.get_node("Drawer").position.z>.31,"Physical drawer travel")
					else:check(model.get_node("Hinge1").rotation.y>1.4,"Wardrobe hinge")
				var high:bool=key=="wardrobe"
				cam.look_at_from_position(model.to_global(Vector3(.43,1.56,2.23 if high else 1.18)),model.to_global(Vector3(0,1. if high else .86 if key=="dresser" else .51,.11)))
				await shot(key)
				cam.transform=prior
				if key=="dresser":await drawer_check(b,model)
	check(notepad and use.dishes.get("item-table-two")=="herb omelet","Notes and breakfast")
	check(not b.draft.dirty() and not b.draft.costs,"Interaction changed layout or budget")
	b.capture()
	if DisplayServer.get_name()=="headless":
		var designs:=collection_check(b)
		check(designs>=203,"Refresh the housing fixtures to include all new furniture models")
		if not errors:print("Passed all %d collection and standalone furniture checks."%designs)
	use.aim({"id":"parent-0","kind":"parent","name":"Mom"},b.pointer)
	use.use()
	check(b.notice.begins_with("Mom"),"Parent dialogue")
	b.start_build()
	use.use()
	check(use.conversation["parent-0"]==1,"Still using objects during build")
	b.queue_free()
	await process_frame
	if not errors:print("Passed 27 furniture uses, breakfast, parents and edit isolation.")
	quit(int(not errors.is_empty()))
