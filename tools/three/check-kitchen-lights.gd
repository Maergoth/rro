extends SceneTree
## Run headless with the staged 3D library. The first lamp is deliberately
## on the kitchen circuit so it cannot stand in for the whole room.
const Video=preload("res://scripts/video_settings.gd")
var room:=preload("res://scripts/iso_room.gd").new()
var failures:=0

func _initialize() -> void:
	create_timer(12.).timeout.connect(quit.bind(1))
	run.call_deferred()

func check(ok:bool,message:String) -> void:
	if not ok:
		push_error(message)
		failures+=1

func run() -> void:
	Video.values={"fps":60,"vsync":false,"lighting":3,"shadows":3,"reflections":0}
	room.playable=true
	root.add_child(room)
	room.set_process(false)
	room.eye_level(true)
	var layout:={"width":28,"height":15,"walls":[],"cells":[],"objects":[],
		"lightSwitch":{"x":0,"y":3,"dx":1,"dy":0},
		"floorTypes":{"quarry-tile":"kitchen","oak-plank":"dining"}}
	for x in layout.width:
		for y in layout.height:
			# Repainted dining room, with deliberately stale structural tags.
			var surface:="quarry-tile" if x>=14 else "oak-plank"
			if x==4 and y==3:surface="outdoor-paver"
			layout.cells.append({"x":x,"y":y,"roomTag":"dining","surfaceId":surface})
	for offset in [14,0]:
		for item in [["pendant-light",1,1],["range",6,5],["bar-well",3,11]]:
			layout.objects.append({"id":item[0]+str(offset),"definitionId":item[0],"x":offset+item[1],
				"y":item[2],"rotation":90 if item[0]=="range" else 0})
	room.stage(layout)
	var lights:=room.overhead.duplicate()
	var shadow:=room.shadow_owner
	check(shadow!=null and lights.size()>8,"Missing fixtures or local shadow")
	check(lights[0].position.x>7. and lights[1].position.x<7.,"Missing purchased pendants")
	for level in [0.,.4,1.,1.5,2.,0.]:
		room.preview_dimmer(level)
		check(is_equal_approx(room.interiors.dimmer.position.y,-.073+.053*level),"Switch stopped tracking")
		for lamp in lights:
			var kitchen:bool=lamp.position.x>=7.
			var expected:float=lamp.get_meta("base_energy")*(1. if kitchen else room.house_gain)
			check(is_equal_approx(lamp.light_energy,expected),"Wrong output at "+str(lamp.position))
			check(lamp.position.x!=2. or lamp.position.z!=1.5,"Outdoor paver got an automatic ceiling panel")
		check(room.overhead==lights and room.shadow_owner==shadow,"Dragging rebuilt lights or moved a shadow")
	var art:=room.interiors
	var glass_count:=0
	for node:MeshInstance3D in art.high.find_children("*","MeshInstance3D",true,false):
		var panel:bool=node.mesh==art.meshes.KitchenDiffusers
		if not panel and node.mesh not in [art.meshes.Diffusers,art.meshes.TaskLight,art.meshes.FrostedGlass]:continue
		var white:bool=node.get_active_material(0).albedo_color==Color.WHITE
		check(white==(panel or node.position.x>=7.),"Wrong visible brightness on "+node.name)
		glass_count+=1
	check(glass_count==8,"Expected two diffuser groups, two hood lights and four bar pendants")
	for offset in [14,0]:
		var strip:ShaderMaterial=room.placed["bar-well"+str(offset)].material_overlay
		check(is_equal_approx(strip.get_shader_parameter("power"),1. if offset else room.house_gain),"Counter strip on wrong circuit")
	# Inspect lamp data before it reaches the steel shader. A change in house
	# brightness must invalidate it even in an empty room.
	var trace:=room.reflections
	trace.enable(room,true)
	for level in [0.,2.,1.]:
		room.preview_dimmer(level)
		trace.update(room,.2)
		for i in 2:
			var at:Vector3=lights[i].position
			var rgb:=trace.frame.get_pixel(int(at.x*trace.GRID),int(at.z*trace.GRID)+trace.bounds.size.y)
			check(absf(rgb.r-(1. if i==0 else room.house_gain))<.005,"Stale reflection for lamp "+str(i))
	trace.disable()
	room.light_level=0
	Video.values.lighting=0
	room.refresh_lighting()
	check(not room.shadow_owner and room.overhead.all(func(l):return not l.visible),"Lowest quality enabled local lighting")
	Video.values.lighting=2
	room.refresh_lighting()
	check(is_equal_approx(lights[0].light_energy,2.15) and lights[1].light_energy<2.15,"Quality change reset the dimmer")
	layout.floorTypes["quarry-tile"]="dining"
	room.stage(layout)
	check(room.overhead[0].light_energy<2.15,"Floor finish change did not reassign the lamp")
	# The host light follows the desk in X/Z but stays on the ceiling.
	layout.objects=[{"id":"desk","definitionId":"host-stand","x":4,"y":1,"rotation":90}]
	room.stage(layout)
	check(room.interiors.pendants.size()==1 and is_equal_approx(room.interiors.pendants[0].y,2.165),"Host pendant moved with the worktop")
	layout.objects.append({"id":"owned","definitionId":"essential-acoustic-light","x":4,"y":1,"rotation":0})
	room.stage(layout)
	check(room.interiors.pendants.is_empty(),"Duplicate host pendant")
	check(room.overhead[0].position.y>1.87 and room.overhead[0].position.y<2.,"Hanging lamp at face height")
	room.queue_free()
	await process_frame
	if not failures:print("PASS Kitchen lights, bulbs, bar strips, house switch, fixture budget and floor changes")
	quit(1 if failures else 0)
