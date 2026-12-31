extends SceneTree
## Verify the physical well and six glass profiles. Render with -- --icon
## to refresh the inventory thumbnail from this same model.
const Art=preload("res://scripts/bar_well.gd")
const Glass=preload("res://scripts/table_glass.gd")
var art:=Art.new()
var lens:=Camera3D.new()
var serving_trays:=preload("res://scripts/service_props.gd").new()

func _initialize() -> void:
	run.call_deferred()

func capture(at:Vector3,target:Vector3,span:float,file:String) -> void:
	lens.size=span
	lens.position=at
	lens.look_at(target)
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var image:=lens.get_viewport().get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	var path:=ProjectSettings.globalize_path(file)
	if file.ends_with("/bar-well.png"):
		image.resize(544,408,Image.INTERPOLATE_BILINEAR)
	assert(image.save_png(path)==OK)

func check_optics(model:Node3D) -> void:
	var optics=preload("res://scripts/bar_optics.gd")
	var profiles_of_glass=preload("res://scripts/bar_glass.gd")
	for shape in profiles_of_glass.SHAPES:
		var shell:ArrayMesh=profiles_of_glass.shell(shape)
		assert(shell==profiles_of_glass.shell(shape) and shell.surface_get_material(0)==optics.glass())
		assert(absf(shell.get_aabb().end.y-profiles_of_glass.SHAPES[shape].back().x)<.001)
	assert(not profiles_of_glass.shell("mug"))
	var paint:ShaderMaterial=optics.coat()
	for level in [0,1,2,3,0,2]:
		optics.refresh(level)
		assert(paint.get_shader_parameter("detail")==level)
		assert((paint.get_shader_parameter("steel_page")!=null)==(level>0))
		assert((paint.get_shader_parameter("oak_page")!=null)==(level>0))
		assert((paint.get_shader_parameter("chilled_page")!=null)==(level>=2))
	optics.refresh(int(Engine.get_meta("rro_video",{}).get("surfaces",2)))
	var glass:MeshInstance3D=model.get_node("WellGlass")
	var ice:MeshInstance3D=model.get_node("IceCubes")
	for mesh in [glass.mesh,ice.mesh,optics.ice_chip()]:
		assert(mesh.get_surface_count()==1 and mesh.surface_get_material(0)==(optics.glass() if mesh==glass.mesh else optics.ice()))
		assert(optics.glass().transparency==BaseMaterial3D.TRANSPARENCY_ALPHA)
		var arrays:Array=mesh.surface_get_arrays(0)
		var low:=1.
		var high:=0.
		for c:Color in arrays[Mesh.ARRAY_COLOR]:
			low=minf(low,c.a)
			high=maxf(high,c.a)
		assert(low<.5 and high<1. and high-low>.2)
		var p:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		if mesh==ice.mesh:
			for n in normals:assert(absf(n.length()-1.)<.002)
		var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		for i in range(0,indices.size(),3):
			var a:=indices[i]
			var b:=indices[i+1]
			var d:=indices[i+2]
			assert((p[d]-p[a]).cross(p[b]-p[a]).dot(normals[a]+normals[b]+normals[d])>0.)
	assert(ice.mesh==art._cubes(36))
	var bounds:=ice.mesh.get_aabb()
	assert(is_equal_approx(bounds.position.y,.024) and bounds.end.y<.11)
	var full:=ice.mesh.surface_get_arrays(0)
	for count in range(35,0,-1):
		art._ice_state(model,{"remaining":count})
		assert(ice.visible and ice.mesh.surface_get_material(0)==optics.ice())
		var stock:=ice.mesh.surface_get_arrays(0)
		for slot in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_INDEX]:
			assert(stock[slot]==full[slot].slice(0,full[slot].size()*count/36))
	art._ice_state(model,{"remaining":0})
	assert(not ice.visible)
	art._ice_state(model,{"remaining":36})
	assert(ice.visible and ice.mesh==art._cubes(36))
	var profiles:={}
	for i in 7:
		var bottle:MeshInstance3D=model.get_node("Bottle%d"%i)
		assert(bottle.mesh==art._bottle(i) and bottle.mesh.get_surface_count()==1)
		assert(bottle.mesh.surface_get_material(0)==optics.coat())
		assert(is_equal_approx(bottle.mesh.get_aabb().end.y,.31))
		var data:Array=bottle.mesh.surface_get_arrays(0)
		var uv:PackedVector2Array=data[Mesh.ARRAY_TEX_UV]
		assert(uv.has(optics.GLASS) and uv.has(optics.METAL) and uv.has(optics.PAPER))
		var body:=0.
		for pt:Vector3 in data[Mesh.ARRAY_VERTEX]:
			if pt.y>.16 and pt.y<.2:body=maxf(body,Vector2(pt.x,pt.z).length())
		profiles[roundi(body*10000)]=true
	assert(profiles.size()>=4)
	# The mesh cache must retain the actual ice election on rail, tray
	# and table. Ice follows the liquid as a guest takes a sip.
	var beverage:={"id":"pop","glass":"tall","color":"9a4530","garnish":""}
	var vessel:=Glass.new()
	model.add_child(vessel)
	vessel.fill_bar(beverage,6,serving_trays)
	var plain:=vessel.mesh
	beverage.iceScoops=1
	vessel.fill_bar(beverage,6,serving_trays)
	var iced:=vessel.mesh
	assert(iced!=plain and iced.get_surface_count()==1 and iced.surface_get_array_len(0)>plain.surface_get_array_len(0))
	assert(preload("res://scripts/bar_glass.gd").make(serving_trays,beverage,6)==iced)
	beverage.merge({"servedAt":1000,"emptyAt":61000})
	vessel.fill_with("pop",beverage,31000,serving_trays)
	assert(vessel.level==3 and vessel.mesh!=iced)
	beverage.iceScoops=2
	vessel.fill_bar(beverage,6,serving_trays)
	assert(vessel.mesh.surface_get_array_len(0)>iced.surface_get_array_len(0))
	beverage.modifiers=["no ice"]
	vessel.fill_bar(beverage,6,serving_trays)
	assert(vessel.mesh.surface_get_array_len(0)==plain.surface_get_array_len(0))
	vessel.free()
	var camera:=preload("res://scripts/bar_camera.gd").new()
	camera._install(model)
	camera.set_ice(2)
	var jar:MeshInstance3D=model.get_node("BlenderJar")
	var closed:=jar.mesh
	var recipe:={"blendMs":1000,"color":"ffad35"}
	camera.paint(recipe,.7,-1,Color.WHITE,0.,false,false)
	assert(jar.mesh==art._jar(false) and glass.visible and camera._mix.visible)
	for chip in camera._ice:assert(chip.visible and chip.mesh==optics.ice_chip())
	camera.paint(recipe,.7,-1,Color.WHITE,.5,true,false)
	assert(jar.mesh==closed and glass.visible)
	camera.paint(recipe,.7,-1,Color.WHITE,0.,false,false)
	camera.clear()
	assert(jar.mesh==closed and not camera._mix.visible)
	camera._rig.free()

func run() -> void:
	var stage:=Node3D.new()
	root.add_child(stage)
	stage.add_child(lens)
	var model:=art.place(stage,Vector3.ZERO)
	assert(Art.BOTTLE_PAD.end.z+.005 < Art.MIX_PAD.position.z)
	assert(Art.MIX_PAD.end.z < .5 and Art.MIX_PAD.size.z >= .38)
	art.stations["west"]=model.get_meta("rail")
	assert(model.has_node("BlenderJar") and model.has_node("MixGlass"))
	for i in 7:assert(model.has_node("Bottle%d"%i))
	check_optics(model)
	var shots:=DisplayServer.get_name()!="headless"
	if shots:
		var target:=SubViewport.new()
		target.size=Vector2i(1088,816)
		target.transparent_bg=true
		target.msaa_3d=Viewport.MSAA_4X
		target.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		root.add_child(target)
		stage.reparent(target)
		lens.projection=Camera3D.PROJECTION_ORTHOGONAL
		lens.current=true
		var light:=DirectionalLight3D.new()
		stage.add_child(light)
		light.rotation_degrees=Vector3(-46,-35,0)
		light.light_energy=1.16
		var world:=Environment.new()
		world.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
		world.ambient_light_color=Color.WHITE
		world.ambient_light_energy=.68
		lens.environment=world
		if "--icon" in OS.get_cmdline_user_args():
			await capture(Vector3(1.5,3.3,4.),Vector3(0,.65,0),2.02,"res://assets/objects/generated/bar-well.png")
	var on_rail:=[]
	for i in 6:
		var d:={"glass":["pint","coupe","wine","hurricane","tall","rocks"][i],"wellId":"west",
			"color":["e3a727","e26e62","ac2242","ffb12a","fc8ec2","a85d26"][i],"slot":i+1,
			"garnish":["","Orange","","Lime","Cherry","Mint"][i],"drinkId":["lager","citrus-sour","red-wine","island","berry-shake","ginger-mule"][i]}
		if i<4:on_rail.append(d)
		var cup:=Glass.new()
		model.add_child(cup)
		cup.fill_bar(d,6,serving_trays)
		var full:=cup.mesh
		assert(full and full.get_surface_count()==1 and cup.level==6)
		var served:={"id":d.drinkId,"glass":d.glass,"garnish":d.garnish,"color":d.color,
			"servedAt":1000,"emptyAt":61000,"modifiers":[]}
		cup.fill_with(served.id,served,1000,serving_trays)
		assert(cup.mesh==full)
		cup.fill_with(served.id,served,31000,serving_trays)
		assert(cup.level==3 and cup.mesh!=full and cup.next_sip>31000)
		var palm:=cup.raise_to(Transform3D.IDENTITY,Vector3(.04,.38,-.20),1.)
		assert(palm.is_finite() and palm.y>0 and cup.lifted)
		cup.set_down()
		assert(not cup.lifted and cup.transform==cup.rest)
		cup.fill_bar(d,6,serving_trays)
		assert(cup.mesh==full)
		cup.free()
	for i in 4:on_rail.append(on_rail[i].merged({"slot":i+5},true))
	for i in 8:
		on_rail[i].label="Cherry cola"
		on_rail[i].tableLabel="T%d"%(i+1)
		on_rail[i].seat=i+2
		on_rail[i].id="ticket%d"%i
	art.sync(self,{"bar":{"ready":on_rail}})
	assert(art.stations.west.size()==8)
	for i in 8:
		var at:Vector3=art.stations.west[i].position
		assert(art.stations.west[i].get_node("PassSlip/Seat").text=="Cherry cola\nT%d · Seat %d"%[i+1,i+2])
		if i:assert(at.x<art.stations.west[i-1].position.x)
		assert(is_equal_approx(at.z,-.406 if i%2==0 else -.278))
	for cup in art.stations.west:assert(cup.visible and cup.mesh)
	if shots:
		var path:="res://../../run/models/"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
		await capture(Vector3(-1.55,2.63,3.4),Vector3(0,.64,0),1.93,path+"bar-front.png")
		await capture(Vector3(.64,1.85,-3.4),Vector3(0,.72,0),1.79,path+"bar-pickup.png")
	art.sync(self,{"bar":{"ready":[on_rail[2]]}})
	for i in 8:assert(art.stations.west[i].visible==(i==2))
	art.sync(self,{})
	for cup in art.stations.west:assert(not cup.visible)
	if not shots:
		check_stage(on_rail)
		check_relief()
	print("PASS Bar station pivots, numbered pickup slots, mixed profiles, changing fill and seated sips")
	quit()

func check_stage(drinks:Array) -> void:
	var view:=preload("res://scripts/iso_room.gd").new()
	root.add_child(view)
	var cells:=[]
	for y in 12:
		for x in 12:cells.append({"x":x,"y":y,"surfaceId":"oak-plank"})
	var unit:={"id":"west","definitionId":"bar-well","x":4,"y":5,"rotation":0}
	var room:={"width":12,"height":12,"cells":cells,"walls":[],"objects":[unit],
		"entrance":{"x":2.5,"y":.5,"edge":"north"},"lot":{"area":"City","width":12,"height":12}}
	for turn in 4:
		unit.rotation=turn*90
		view.update_snapshot({"layout":room,"parties":[],"bar":{"ready":drinks}})
		var counter:Node3D=view.placed.west
		assert(counter.basis.z.is_equal_approx([Vector3.BACK,Vector3.LEFT,Vector3.FORWARD,Vector3.RIGHT][turn]))
		assert(counter.get_node("Pickup8").visible)
	room.objects.clear()
	view.stage(room)
	assert(view.bar_art.stations.is_empty())
	view.free()

func check_relief() -> void:
	var manager:=preload("res://scripts/guest_care.gd").new()
	root.add_child(manager)
	manager.pane=Control.new()
	manager.add_child(manager.pane)
	manager.current={"roleId":"server","homeRoleId":"server","name":"Sam","level":4,"busy":false}
	manager.staff({})
	assert(not manager.actions.has("bartender"))
	manager.staff({"bartender":3})
	assert(manager.actions.size()==6 and not manager.actions.bartender.disabled)
	manager.current.busy=true
	manager.staff({"bartender":3})
	assert(manager.actions.bartender.disabled)
	manager.current.merge({"busy":false,"coverLevel":4,"rarity":"epic","symbol":"wave","bonusActive":true,
		"stamina":8,"dexterity":12,"charisma":9,"intelligence":9},true)
	manager.staff({"bartender":1})
	var shown:=func(part:String):return manager.pane.get_children().any(func(n):return n is Label and part in n.text)
	assert(shown.call("Wave   +2 dexterity") and shown.call("Dexterity  12") and shown.call("Covers other jobs at level 4"))
	manager.current.erase("symbol")
	manager.current.merge({"rarity":"legendary","legend":"quick","onBreak":true,"busy":true},true)
	manager.staff({"bartender":1})
	assert(manager.actions.cook.disabled and shown.call("On break") and shown.call("Quick   +4 dexterity"))
	manager.free()
