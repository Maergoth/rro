extends "res://../../tools/three/check-bar-work.gd"
## Exercise the live projected tools, including non-uniformly scaled wells.
const Bar=preload("res://scripts/bar_camera.gd")
const Gun=preload("res://scripts/tap_camera.gd")
const Well=preload("res://scripts/bar_well.gd")
const DRINK={"drinkId":"berry","glass":"tall","color":"b02956","blendMs":0,"garnish":""}

func _sink(cam) -> void:
	var at:Vector2=cam.tool_at("sink")
	assert(Rect2(338,95,927,685).has_point(at),str(at))
	assert(cam.on_tool("sink",at))
	for key in ["rim","shaker","ice","scoop"]:
		assert(not cam.on_tool("sink",cam.tool_at(key)))
	var model:MeshInstance3D=cam.implements.model
	var ray:Array[Vector3]=cam.implements._ray(at)
	var mouth:=Well.BASIN.get_center()
	var range_to_sink:=ray[0].distance_to(mouth)
	var pieces:=[model]
	for key in ["Receipt","CocktailShaker","BlenderJar","SodaGun","WellGlass"]:
		pieces.append(model.get_node(key))
	for part:MeshInstance3D in pieces:
		var vertices:=part.mesh.get_faces()
		var tx:=Transform3D.IDENTITY if part==model else part.transform
		for i in range(0,vertices.size(),3):
			var contact=Geometry3D.ray_intersects_triangle(ray[0],ray[1],tx*vertices[i],tx*vertices[i+1],tx*vertices[i+2])
			if contact!=null:
				assert(ray[0].distance_to(contact)>range_to_sink-.0001,"%s occludes sink at %s"%[part.name,contact])

func _drain(cam:Bar) -> void:
	var tools:=cam.implements
	var at:=cam.tool_at("sink")
	cam.paint(DRINK,.83,-1,Color.WHITE,0.,false,false)
	cam.carry_glass(at)
	cam.update(.21)
	assert(cam._cup.rotation.x< -1. and cam._cup.level==5)
	cam.carry_glass(Vector2.INF)
	assert(cam._cup.transform.is_equal_approx(Transform3D(Basis.IDENTITY,cam.MAT)))
	cam.carry_glass(at)
	cam.drain_glass()
	cam.clear()
	cam.update(.22)
	assert(tools.runoff.visible and tools.emptying.level in [2,3,4])
	assert((tools.runoff.position-Vector3.UP*tools.runoff.scale.y*.5).is_equal_approx(Well.DRAIN))
	cam.update(.3)
	assert(not tools.draining and not tools.emptying.visible and not tools.runoff.visible)
	var row:=DRINK.merged({"id":"pad","slot":4,"wellId":"well","openPour":true,"seat":0})
	iso.bar_art.sync(iso,{"bar":{"ready":[row]}})
	var source:MeshInstance3D=iso.bar_art.stations.well[3]
	var layers:=source.layers
	var old:=source.transform
	cam.carry_glass(at,4)
	cam.update(.22)
	assert(source.layers==0 and cam._preview.visible and source.mesh==cam._preview.mesh)
	cam.carry_glass(Vector2.INF)
	assert(not cam._preview.visible and source.layers==layers and source.transform==old)
	cam.carry_glass(at,4)
	cam.drain_glass()
	cam.update(.22)
	assert(tools.runoff.visible and source.layers==layers and not cam._preview.visible)
	cam.update(.3)
	cam.carry_glass(at,4)
	row.id="replaced"
	iso.bar_art.sync(iso,{"bar":{"ready":[row]}})
	cam.update(.1)
	assert(not cam._preview.visible and source.layers==layers)
	iso.bar_art.sync(iso,{"bar":{"ready":[]}})

func _scoop(cam) -> void:
	var tools=cam.implements
	for key in ["ice","scoop","rim"]:
		var at:Vector2=cam.tool_at(key)
		assert(Rect2(0,0,1600,900).has_point(at))
		assert(cam.on_tool(key,at))
		assert(not cam.on_tool(key,Vector2.ZERO))
	var bowl:Vector2=cam.tool_at("scoop")
	var bin:Vector2=cam.tool_at("ice")
	var target:Vector2=cam.tool_at("rim")
	cam.carry_tool("scoop",bowl)
	assert(not tools.cargo.visible)
	cam.carry_tool("scoop",bin,true)
	assert(tools.cargo.visible and tools.scoop.position.distance_to(Well.ICE_BIN)<.15)
	cam.carry_tool("scoop",target,true)
	assert(tools.scoop.position.y>tools.opening.y)
	cam.release_tool("scoop",true)
	cam.set_ice(1)
	assert(tools.cargo.visible and not tools.cup_ice.visible)
	cam.update(.14)
	assert(tools.cargo.visible and tools.cargo.position.y<tools.scoop.position.y)
	cam.update(.18)
	assert(not tools.cargo.visible and tools.cup_ice.visible)
	cam.update(.27)
	assert(tools.scoop.position.is_equal_approx(Well.SCOOP))
	cam.set_ice(0)
	cam.carry_tool("scoop",bin,true)
	cam.release_tool("scoop")
	cam.update(.3)
	assert(not tools.cargo.visible and not tools.cup_ice.visible)

func _shake(cam:Bar) -> void:
	var tools:=cam.implements
	var grip:=cam.tool_at("shaker")
	var glass:=cam.tool_at("rim")
	assert(cam.on_tool("shaker",grip) and not cam.on_tool("rim",grip))
	cam.set_ice(1)
	cam.paint(DRINK,.85,-1,Color.WHITE,0.,false,false)
	var full:=cam._cup.level
	assert(full>0)
	cam.carry_tool("shaker",grip)
	cam.carry_tool("shaker",glass,false,.4,true)
	assert(cam._cup.level==0 and not tools.cup_ice.visible)
	var prior:=tools.shaker.position
	cam.carry_tool("shaker",glass+Vector2(65,0),false,-.43,true)
	assert(tools.shaker.position.distance_to(prior)>.04 and tools.shaker.rotation.z<0.)
	cam.carry_tool("shaker",glass,false,.07,true)
	cam.release_tool("shaker",true)
	cam.update(.13)
	assert(tools.stream.visible and tools.shaker.rotation.z>2. and cam._cup.level==0)
	cam.update(.41)
	assert(not tools.stream.visible and tools.shaker.position.is_equal_approx(Well.SHAKER))
	assert(cam._cup.level==full and tools.cup_ice.visible)
	cam.carry_tool("shaker",glass,false,.45,true)
	cam.clear()
	assert(tools.shaker.position.is_equal_approx(Well.SHAKER) and not tools.hiding_contents)

func run() -> void:
	create_timer(12.).timeout.connect(quit.bind(1))
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.add_child(current_floor)
	current_floor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	current_floor.iso=iso
	current_floor.add_child(iso)
	iso.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	iso.playable=true
	iso.set_process(false)
	iso.update_snapshot({"layout":layout(),"parties":[],"bar":{"ready":[]}})
	iso.eye_level(true)
	await process_frame
	for turn in 2:
		var model:Node3D=iso.placed.well
		model.rotation.y=turn*PI*.5
		model.scale.x=1.+.25*turn
		var bar:=Bar.new()
		assert(bar.begin(current_floor,"well",Rect2(0,0,1600,900)))
		bar.update(.6)
		bar.prepare(DRINK)
		bar.paint(DRINK,0.,-1,Color.WHITE,0.,false,false)
		_sink(bar)
		_scoop(bar)
		var frozen:=DRINK.merged({"blendMs":3000},true)
		bar.prepare(frozen)
		bar.paint(frozen,0.,-1,Color.WHITE,0.,false,false)
		for batch in [1,2]:
			bar.carry_tool("scoop",bar.tool_at("ice"),true)
			bar.carry_tool("scoop",bar.tool_at("rim"),true)
			bar.release_tool("scoop",true)
			bar.set_ice(batch)
			assert(bar._ice.filter(func(c):return c.visible).size()==4*(batch-1))
			bar.update(.55)
			assert(bar._ice.filter(func(c):return c.visible).size()==4*batch)
		bar.paint(frozen,.9,-1,Color.WHITE,0.,false,false)
		var merged:Mesh=model.get_node("WellGlass").mesh
		bar.carry_glass(bar.tool_at("sink"))
		bar.update(.23)
		assert(bar.pitcher.body.visible and not bar._jar.visible and not bar._mix.visible)
		assert(model.get_node("WellGlass").mesh!=merged and bar.pitcher.moving.size()==9)
		bar.carry_glass(Vector2.INF)
		assert(bar._jar.visible and bar._mix.visible and model.get_node("WellGlass").mesh==merged)
		bar.carry_glass(bar.tool_at("sink"))
		bar.drain_glass()
		bar.paint(frozen,0.,-1,Color.WHITE,0.,false,false)
		bar.update(.22)
		assert(not bar.implements.emptying.visible and bar.implements.runoff.visible and bar.pitcher.body.visible)
		bar.update(.5)
		assert(bar._jar.visible and not bar._mix.visible and model.get_node("WellGlass").mesh==merged)
		bar.clear()
		bar.prepare(DRINK)
		_shake(bar)
		_drain(bar)
		bar.finish()
		var gun:=Gun.new()
		gun.gun=true
		assert(gun.begin(current_floor,"well",Rect2(0,0,1600,900)))
		gun.show_ice(true)
		gun.update(.6)
		assert(gun.ice_transition==1.)
		_scoop(gun)
		gun.show_ice(false)
		gun.update(.42)
		assert(gun.ice_transition==0. and gun.tool_at("rim").is_equal_approx(gun.rim()))
		gun.placing=true
		gun.update(.45)
		_sink(gun)
		gun.pour(.8,Color("ff4400"),false)
		gun.drain_glass()
		gun.clear_ice()
		gun.update(.23)
		assert(gun.implements.runoff.visible and not gun.cup.visible)
		gun.update(.4)
		assert(not gun.implements.runoff.visible and gun.cup.visible)
		gun.finish()
		await process_frame
	root.add_child(panel)
	panel.finished=true
	panel._setup_controls()
	panel.queue_free()
	await process_frame
	print("PASS Bar and soda gun tool projection, scooping, ice, shaking, straining, sink visibility, disposal, cancellation and rotated wells")
	quit()
