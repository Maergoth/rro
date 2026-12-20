extends "check-home-builder.gd"
const Wash=preload("res://scripts/home_laundry.gd")
var notepad:=false
func open_notes() -> void:notepad=true

func drawer_check(b:Builder,model:Node3D) -> void:
	var drawer:=model.get_node("Drawer") as MeshInstance3D
	var cam:=b.view.lens
	var prior:=cam.transform
	b.capture()
	# Stand close enough that a ray through the pull misses the cabinet.
	var pull:=drawer.get_aabb().end.z
	cam.look_at_from_position(model.to_global(Vector3(0,1.31,.74)),drawer.to_global(Vector3(0,.77,pull)))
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
	cam.look_at_from_position(model.to_global(Vector3(.1,1.31,1.13)),model.to_global(Vector3(0,.77,.21)))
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

func run() -> void:
	root.unfocusable=true
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var b:=Offline.new()
	root.add_child(b)
	var data:=fixture("estate")
	var objects:Array=data.home.layout.objects
	objects.clear()
	for i in data.furniture.size():
		var key:String=data.furniture[i].id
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
		if key in ["bed","sofa","armchair","chair"]:
			check(use.seated==item.id and b.view.lens.position.y<1.2,"Sit on "+key)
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
