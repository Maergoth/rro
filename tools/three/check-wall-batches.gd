extends SceneTree
## Compare per-panel transforms in service and cutaway modes. Headless
## Godot discards MultiMesh buffers, so translation needs a real renderer.
const Panels=preload("res://scripts/wall_tiles.gd")
var room:=preload("res://scripts/iso_room.gd").new()
var edges:Array=[]

func _initialize() -> void:
	run.call_deferred()

func capture(batched:bool) -> Dictionary:
	var panels=Panels.new() if batched else null
	room.place_walls(edges,{},panels)
	if panels:panels.build(room)
	var result:={"surfaces":0,"pieces":{},"large":0,"passages":room.passages.size(),"pivots":[]}
	for span in room.walls:result.pivots.append(span[0].transform)
	for eye in [false,true]:
		room.eye_view=eye
		room._update_eye_fixtures()
		var pieces:=[]
		for span in room.walls:
			var wall:Node3D=span[0]
			for kind in ["MeshInstance3D","MultiMeshInstance3D"]:
				for part in wall.find_children("*",kind,true,false):
					var mesh:Mesh
					var transforms:=[]
					if part is MultiMeshInstance3D:
						mesh=part.multimesh.mesh
						var n:int=part.multimesh.instance_count
						assert(n>1 and n<=6)
						for i in n:transforms.append(part.global_transform*part.multimesh.get_instance_transform(i))
						if n>result.large:result.large=n
					else:
						mesh=part.mesh
						transforms.append(part.global_transform)
					if eye:result.surfaces+=mesh.get_surface_count()
					for pose:Transform3D in transforms:
						if DisplayServer.get_name()=="headless":pose.origin=Vector3.ZERO
						pieces.append([pose,span[1],span[2],mesh.get_surface_count(),mesh.get_aabb()])
		result.pieces[eye]=pieces
	room.walls.clear()
	room.passages.clear()
	for child in room.dressing.get_children():child.free()
	return result

func check(original:Dictionary,batched:Dictionary) -> void:
	assert(original.passages==batched.passages and original.passages>0)
	assert(original.pivots==batched.pivots)
	for eye in [false,true]:
		var remaining:Array=original.pieces[eye].duplicate()
		for piece in batched.pieces[eye]:
			var match_at:=remaining.find_custom(func(prior):
				return prior[0].is_equal_approx(piece[0]) and prior[1]==piece[1] and prior[2]==piece[2] and prior[3]==piece[3] and prior[4]==piece[4])
			assert(match_at>=0,"Wall transform changed at "+str(piece[0]))
			remaining.remove_at(match_at)
		assert(remaining.is_empty())

func check_occlusion() -> void:
	room.map_size=Vector2(36.,25.)
	var panels:=Panels.new()
	room.place_walls(edges,{},panels)
	assert(is_instance_valid(room.wall_occluder))
	var vertices:PackedVector3Array=room.wall_occluder.occluder.get_vertices()
	# One north wall, two spans each side of the door and window,
	# and the two outside walls. The inside glass wall stays clear.
	assert(vertices.size()==7*4)
	for i in range(0,vertices.size(),4):
		var a:=vertices[i]
		var b:=vertices[i+2]
		assert(a.y>0. and b.y<room.WALL_HEIGHT)
		if is_equal_approx(a.z,b.z):
			if a.z==3.:assert(b.x<4.2 or a.x>5.3)
			if a.z==7.:assert(b.x<1.5 or a.x>2.)
		else:assert(a.x==0. or a.x==9.)
	for on in [false,true,false]:
		room.eye_level(on)
		assert(room.viewport_3d.use_occlusion_culling==on)

func run() -> void:
	create_timer(12.).timeout.connect(quit.bind(1))
	root.add_child(room)
	room.playable=true
	room.map_size=Vector2(9.,7.)
	for x in 18:
		edges.append({"x":x,"y":0,"edge":"north","wallStyleId":"painted-plaster","openingType":"solid"})
		edges.append({"x":x,"y":5,"edge":"south","wallStyleId":"subway-tile","openingType":"door" if x==9 else "solid"})
		edges.append({"x":x,"y":13,"edge":"south","wallStyleId":"oak-panel","openingType":"window" if x==3 else "solid"})
	for z in 14:
		edges.append({"x":0,"y":z,"edge":"west","wallStyleId":"exposed-brick","openingType":"solid"})
		edges.append({"x":17,"y":z,"edge":"east","wallStyleId":"painted-plaster","openingType":"solid"})
		edges.append({"x":5,"y":z,"edge":"east","wallStyleId":"glass-partition","openingType":"solid"})
	var original:=capture(false)
	var batched:=capture(true)
	check(original,batched)
	assert(batched.large==6 and batched.surfaces<original.surfaces*.6)
	var limit:=int(ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object",8))
	for i in limit+1:room._downlight(Vector3(1.25,2.45,.01),Color.WHITE,.5,.6,50.)
	var crowded:=capture(true)
	check(original,crowded)
	assert(crowded.surfaces>batched.surfaces)
	assert(not is_instance_valid(room.wall_occluder))
	check_occlusion()
	print("Original wall surfaces %d, grouped %d, crowded light fallback %d. Service and cutaway pivots verified."%[original.surfaces,batched.surfaces,crowded.surfaces])
	quit()
