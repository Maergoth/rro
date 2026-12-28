extends SceneTree
## node tools/three/coworker-fixture.mjs --interiors [--render]
var room:=preload("res://scripts/iso_room.gd").new()
var tools:=preload("res://scripts/floor_equipment.gd").new()
const Video=preload("res://scripts/video_settings.gd")
var materials:=""

func _initialize() -> void:
	root.unfocusable=true
	root.gui_disable_input=true
	var args:=OS.get_cmdline_user_args()
	if "--materials" in args:
		materials=args[args.find("--materials")+1]
		DirAccess.make_dir_recursive_absolute(materials)
	create_timer(90. if materials else 22.).timeout.connect(quit.bind(1))
	run.call_deferred()

func shot(tag:String,from:Vector3,toward:Vector3) -> void:
	if DisplayServer.get_name()=="headless":return
	room.lens.position=from
	room.lens.look_at(toward)
	room.renderer.strokes.set_shader_parameter("key_direction",room.lens.basis.inverse()*room.sunlight.basis.z)
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw
	var folder:=materials if materials else ProjectSettings.globalize_path("res://../../run/models")
	assert(room.viewport_3d.get_texture().get_image().save_png(folder.path_join("interior-"+tag+".png"))==OK)

func run() -> void:
	if materials:
		if DisplayServer.get_name()!="headless":root.position=Vector2i(-25000,-25000)
		root.unfocusable=true
		Video.read_preferences(ConfigFile.new(),root)
		Video.reset_appearance()
		Video.preset("Ultra")
		Video.apply_quality(root)
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0])).active
	# Use the opening layout with staff and guests removed to inspect work surfaces.
	var diners:Array=data.parties
	data.presences=[]
	data.dutySlots=[]
	data.parties=[]
	data.layout.crewPositions=[]
	room.playable=true
	root.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var initial:=hash(data.layout)
	room.update_snapshot(data)
	tools.sync(room,data)
	room.eye_level(true)
	tools.perspective(room,true)
	assert(hash(data.layout)==initial)
	var art:=room.interiors
	assert(art.high.visible and art.minute_hands.size()==1 and art.receipts.size()==7)
	assert(art.meshes.has("Fountain") and art.meshes.has("HostSign") and art.meshes.has("Extractor"))
	for item in ["Fountain","Extractor","TicketRail"]:
		var mesh:ArrayMesh=art.meshes[item]
		assert(mesh.get_surface_count()==1 and mesh.surface_get_material(0)==art.fixture_paint)
		var uvs:PackedVector2Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		assert(uvs.has(Vector2(art.Finish.ALLOY,0.)) and uvs.has(Vector2(art.Finish.PLAIN,0.)))
	var pictures:=0
	for key in art.PRINTS:
		if art.meshes.has(key):pictures+=1
	assert(pictures>=2 and art.meshes.has("Setting-table-four"))
	art.service({"shift":{"service":{"localTime":"16:30"}},"parties":[{"id":"p","tableLabel":"T4"}],
		"tasks":[{"activityId":"cook-heat-control","partyId":"p","id":"order"}]})
	assert(art.minute_hands[0].basis.y.is_equal_approx(Vector3.DOWN))
	assert(art.receipts[0].visible and art.receipts[0].get_child(0).text=="T4" and not art.receipts[1].visible)
	art.service({"pass":[{"taskId":"plate","table":"T4"}],"tasks":[{"id":"plate","challengeKind":"tray","phaseIndex":1}]})
	assert(not art.receipts[0].visible)
	room.eye_level(false)
	assert(not art.high.visible)
	room.eye_level(true)
	assert(art.high.visible and art.high.has_node("CofferedCeiling"))
	art.service(data)
	room.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	room.lens.keep_aspect=Camera3D.KEEP_HEIGHT
	room.lens.fov=73.
	room.lens.near=.035
	for span in room.walls:assert(span[0].visible)
	if DisplayServer.get_name()!="headless":
		for i in 6:await process_frame
		room.viewport_3d.size=Vector2i(1920,1080)
		room.viewport_3d.msaa_3d=Viewport.MSAA_4X
	await shot("dining",Vector3(6.48,1.31,2.15),Vector3(1.41,.95,5.3))
	await shot("kitchen",Vector3(8.95,1.31,4.25),Vector3(10.2,1.02,1.3))
	await shot("table",Vector3(3.12,1.31,2.04),Vector3(2.52,.97,.58))
	await shot("service",Vector3(8.47,1.31,6.72),Vector3(7.92,.99,5.51))
	await shot("host",Vector3(.94,1.31,.33),Vector3(.48,.893,1.25))
	art.service({"pass":[{"taskId":"one","table":"T3"},{"taskId":"two","table":"T4"},{"taskId":"three","table":"T8"}]})
	await shot("pass",Vector3(8.1,1.31,4.27),Vector3(8.25,.97,3.28))
	data.tasks=[]
	data.parties=diners
	for party in diners:
		party.state="dining"
		party.servicePhase="server-two-bite-check"
		party.platesOnTable=party.size
		party.servedMeals=[{"menuId":"house","side":"Fries","omitTomato":true},{"menuId":"special","side":"Salad"}]
		party.drinksServed=true
		party.servedDrinkId="lime"
	room.update_snapshot(data)
	for i in 260:room._process(.08)
	var seated:=0
	for g in room.diners.guests.values():
		if g.sit==1.:
			assert(g.plate.visible and g.cup.visible)
			assert(g.plate.mesh==room.serving_trays.serving(diners[0].servedMeals[g.seat]))
			seated+=1
	assert(seated>=2)
	await shot("served",Vector3(2.85,1.31,2.12),Vector3(2.5,.94,.9))
	if materials:await well(data)
	print("Verified interiors on a live opening layout, ",art.meshes.size()," unique meshes, reactive ticket rail and local clock.")
	room.queue_free()
	await process_frame
	quit()

# Use the existing restaurant camera, sky and lamp positions. Replace one
# dining table with a mounted bar for this material comparison only.
func well(data:Dictionary) -> void:
	var layout:Dictionary=data.layout.duplicate(true)
	layout.objects=layout.objects.filter(func(o):return o.x!=9 or o.y!=5)
	layout.objects.append({"id":"service-well","definitionId":"bar-well","x":9,"y":5,"rotation":0})
	room.stage(layout,data.restaurant)
	room.eye_level(true)
	var panel:=room.placed["service-well"] as MeshInstance3D
	var cocktail:={"glass":"tall","drinkId":"berry-cooler","color":"e06c80","garnish":"Mint","iceScoops":1}
	var pickup=panel.get_node("Pickup1")
	pickup.fill_bar(cocktail,6,room.serving_trays)
	pickup.show()
	var floor_view=preload("res://scripts/restaurant_floor.gd").new()
	floor_view.iso=room
	var camera:=preload("res://scripts/bar_camera.gd").new()
	assert(camera.begin(floor_view,"service-well",Rect2(Vector2.ZERO,room.size)))
	camera.update(.5)
	camera.set_ice(1)
	camera.paint(cocktail,.66,-1,Color.WHITE,0.,false,false)
	assert(camera._shell.is_visible_in_tree() and camera.implements.cup_ice.visible)
	for span in room.walls:
		if panel.to_local(span[0].global_position).z<-.5:assert(span[0].visible)
	var pose:=room.lens.global_transform
	await shot("bar",pose.origin,pose.origin-pose.basis.z)
	room.lens.near=.035
	await shot("ice",panel.to_global(Vector3(-.59,1.32,.64)),panel.to_global(Vector3(-.56,1.01,.076)))
	await shot("drink",panel.to_global(Vector3(.078,1.20,.47)),panel.to_global(Vector3(.04,1.038,.16)))
	camera.finish()
	for span in room.walls:assert(span[0].visible)
	floor_view.iso=null
	floor_view.free()
