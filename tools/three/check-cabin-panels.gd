extends SceneTree
## Verify the original trim still exists for a uniform and each rider
## gets the same plain geometry with independently dyeable surfaces.
const Actor=preload("res://runtime3d/wardrobe.gd")
const Renderer=preload("res://runtime3d/look_render.gd")
const Guest=preload("res://scripts/guest_meshes.gd")
const Ride=preload("res://scripts/city_ride.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	assert(DisplayServer.get_name()=="headless")
	var renderer:=Renderer.new()
	root.add_child(renderer)
	renderer.shaders(false,false,true)
	check_warmup()
	await check_interruptions(renderer)
	await check_trim(renderer)
	var driver:=Actor.new()
	var passenger:=Actor.new()
	for player in [driver,passenger]:
		root.add_child(player)
		player.setup(renderer.load_art)
	var modules:=PackedStringArray(["tee","tee_front"])
	for name in DirAccess.get_files_at(Actor.PATH.get_base_dir()):
		if name.ends_with("_belt.bin"):modules.append(name.get_basename().trim_prefix("wear-"))
	assert(modules.size()>=12)
	var task:=Guest.OutfitImport.new(modules)
	task.prefetch(renderer)
	while not task.advance(renderer):await process_frame
	assert(driver.equip(modules) and passenger.equip(modules))
	var stripped:=0
	for id in modules:
		var path:String=Actor.PATH%Actor.SHIRT_SOURCES.get(id,id)
		var original:Node3D=renderer.wardrobe_templates[path].instantiate()
		var pieces:=original.find_children("*","MeshInstance3D",true,false)
		for i in pieces.size():
			var full:ArrayMesh=pieces[i].mesh
			var left:MeshInstance3D=driver.loaded[id][i]
			var right:MeshInstance3D=passenger.loaded[id][i]
			var plain:ArrayMesh=left.mesh
			assert(plain==right.mesh and left!=right)
			assert(plain.get_blend_shape_count()==full.get_blend_shape_count() and plain.blend_shape_mode==full.blend_shape_mode)
			for j in plain.get_blend_shape_count():assert(plain.get_blend_shape_name(j)==full.get_blend_shape_name(j))
			var kept:=0
			for j in full.get_surface_count():
				var mat:=full.surface_get_material(j)
				var trim:=["gold","leather"] if id.ends_with("_belt") else ["gold","inkblue"]
				if mat.resource_name in trim:continue
				assert(plain.surface_get_material(kept)==mat)
				assert(plain.surface_get_format(kept)==full.surface_get_format(j))
				assert(plain.surface_get_arrays(kept)==full.surface_get_arrays(j))
				assert(left.get_surface_override_material(kept)!=right.get_surface_override_material(kept))
				kept+=1
			assert(kept==plain.get_surface_count())
			if kept<full.get_surface_count():
				assert(full.get_meta(&"plain_panels")==plain)
				stripped+=1
			else:assert(plain==full)
		original.free()
	assert(stripped>=3)
	print("Checked ",modules.size()," outfit modules, ",stripped," stripped meshes and two sets of local dyes.")
	quit()

class Listener extends Node:
	var library:={}
	var heard:Array[String]=[]
	func play_effect(key:String) -> void:
		assert(library.has(key))
		heard.append(key)

func check_effects() -> void:
	const Effects=preload("res://scripts/car_audio.gd")
	var listener:=Listener.new()
	root.add_child(listener)
	listener.add_to_group("rro_audio")
	var audio:=Effects.new()
	root.add_child(audio)
	var samples:={}
	var job:=WorkerThreadPool.add_task(Effects.synthesize.bind(samples))
	var start:=Time.get_ticks_usec()
	audio.setup()
	var first:=Time.get_ticks_usec()-start
	WorkerThreadPool.wait_for_task_completion(job)
	var original:=listener.library.duplicate()
	listener.library.clear()
	start=Time.get_ticks_usec()
	Effects.install(listener.library,samples)
	var install:=Time.get_ticks_usec()-start
	var warmed:=listener.library.duplicate()
	start=Time.get_ticks_usec()
	audio.setup()
	var repeat:=Time.get_ticks_usec()-start
	assert(warmed.size()==4 and warmed==listener.library)
	for key in warmed:
		assert(warmed[key].data==original[key].data and warmed[key].mix_rate==Effects.RATE)
	audio.door(true)
	audio.click()
	audio.door(false)
	audio.last_horn=-1000
	audio.horn()
	assert(listener.heard==[Effects.OPEN,Effects.CLICK,Effects.SHUT,Effects.HORN])
	print("Vehicle effects, standalone / worker install / boarding us ",[first,install,repeat])
	audio.free()
	listener.free()

func check_warmup() -> void:
	check_effects()
	var room:=Renderer.new()
	var path:=Actor.PATH%"person"
	var template:PackedScene
	for i in 2:
		var street:=Renderer.new()
		root.add_child(street)
		street.shaders(false,false,true)
		var target:=Node3D.new()
		root.add_child(target)
		preload("res://scripts/city_play.gd")._prime_rig(target,street,room)
		if not template:template=street.wardrobe_templates[path]
		assert(street.wardrobe_templates[path]==template and room.wardrobe_templates[path]==template)
		assert(street.contours.is_empty() and target.get_child_count()==1)
		var retired:WeakRef=weakref(target.get_child(0))
		preload("res://scripts/city_play.gd")._prime_trim(target)
		var slider:MeshInstance3D=target.get_node("VentSlider")
		assert(slider.material_override.shader==preload("res://scripts/car_trim.gdshader"))
		assert(slider.mesh.surface_get_format(0)&Mesh.ARRAY_FORMAT_COLOR)
		var pane:MeshInstance3D=target.get_node("FixedPanes")
		assert(pane.mesh.surface_get_array_index_len(0)==6)
		assert(pane.material_override.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA)
		assert(pane.material_override.cull_mode==BaseMaterial3D.CULL_DISABLED)
		assert(target.get_child_count()==3)
		target.free()
		assert(not retired.get_ref() and not is_instance_valid(slider) and not is_instance_valid(pane))
		street.free()
	room.free()
	print("One shared rig template, no live preview actor, trim or glass.")

func check_interruptions(renderer) -> void:
	var city:={"vehicle_renderer":renderer,"game":{"bootstrap":{"character":{}}}}
	var ride:=Ride.new()
	for count in [0,1,2,3]:
		ride.fitting=Ride.Fitting.new(city,"driver",{})
		if count==0:assert(ride.fitting.imports.task>=0)
		while ride.fitting.index<mini(count,2):
			ride.fitting.advance(renderer)
			await process_frame
		assert(ride.fitting.take("another driver").is_empty())
		if count==3:
			var cancelled:WeakRef=weakref(ride.fitting.bodies[1])
			ride.cancel_fitting()
			assert(not cancelled.get_ref())
			continue
		var people:=ride.fitting.take("driver")
		assert(people.size()==count)
		var parts:=ride.fitting.parts
		var waiting:WeakRef=weakref(ride.fitting)
		ride.cancel_fitting()
		await process_frame
		assert(not waiting.get_ref())
		for i in people.size():
			assert(not people[i].is_inside_tree())
			root.add_child(people[i])
			assert(people[i].equip(parts[i]))
			people[i].style(Ride.Seat.Cockpit.visible_outfit({},i==1))
			assert(people[i].rig and people[i].is_visible_in_tree())
		await process_frame
		for person in people:
			person.queue_free()
		await process_frame
	print("Cancelled during decode and checked a partial and a complete transfer.")

class Peers:
	var others:={}
	var art
	func renderer():
		return art

func check_trim(renderer) -> void:
	var city:={"vehicle_renderer":renderer,"peers":Peers.new(),"camera":Camera3D.new(),"region":"us-mid-atlantic",
		"game":{"bootstrap":{"character":{"id":"passenger"}}},"player":Vector2.ZERO,"paint":ShaderMaterial.new(),"stops":{"energy":{}}}
	city.peers.art=renderer
	city.paint.set_shader_parameter("day",1.)
	var ride:=Ride.new()
	for stage in [0,1,4,6,7,8]:
		var g:={"mode":"car","vehicle":"boardwalk-surf-wagon-00","point":Vector2.RIGHT,"stopped":true,
			"size":Vector3(1.92,1.41,4.2),"appearance":{},"node":Node3D.new(),"model":Node3D.new()}
		city.peers.others.driver=g
		g.node.add_child(g.model)
		ride.fitting=Ride.Fitting.new(city,"driver",g.appearance)
		while not ride.fitting.prepared or ride.fitting.prepared.cockpit.cabin_view.build_step<stage:
			ride.prepare_step(city)
			await process_frame
		assert(ride.fitting.matches(g))
		var fitted:WeakRef=weakref(ride.fitting.prepared.cockpit)
		assert(not fitted.get_ref().is_inside_tree() and not fitted.get_ref().cabin_view.mirrors)
		assert(not city.camera.get_child_count() and g.model.visible)
		match stage:
			0:g.point=Vector2(10,10)
			1:g.stopped=false
			4:g.damage=20
			6:g.appearance={"name":"different driver"}
			7:ride.sync(city,{})
			8:
				g.model.free()
				g.model=Node3D.new()
				g.node.add_child(g.model)
		if ride.fitting:ride.prepare_step(city)
		assert(not ride.fitting and not fitted.get_ref())
		assert(not city.camera.get_child_count() and g.model.visible)
		g.node.free()
	city.camera.free()
	print("Abandoned pending cabins during a walk-away, departure, damage, outfit change, expiry and model replacement.")
