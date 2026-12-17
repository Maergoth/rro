extends SceneTree
## node tools/three/coworker-fixture.mjs --scale [--render]
## Read the real shift map, including the two-cell service opening.
var view:=preload("res://scripts/iso_room.gd").new()

func _initialize() -> void:
	root.unfocusable=true
	run.call_deferred()

func capture(file: String,angle: float,center: Vector3,zoom: float) -> void:
	view.angle=angle
	view.zoom=zoom
	view.pan=center-Vector3(view.map_size.x*.5,view.focus.y,view.map_size.y*.5)
	view.refresh_camera()
	view._see_through()
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if OS.has_environment("RRO_HUD_CAPTURE_DIR"):folder=OS.get_environment("RRO_HUD_CAPTURE_DIR")
	assert(view.viewport_3d.get_texture().get_image().save_png(folder.path_join(file+".png"))==OK)

# Mesh bounds at rest exclude the enlarged head and hair. Measure the actual
# skinned vertices against the floor under the actor in this pose.
func height(actor: Node3D) -> float:
	var maximum:=0.
	var minimum:=INF
	for part: MeshInstance3D in actor.find_children("*","MeshInstance3D",true,false):
		if not part.skin or not part.visible:continue
		var rig: Skeleton3D=part.get_node(part.skeleton)
		var bones: Array[Transform3D]=[]
		for i in part.skin.get_bind_count():
			var bone:=rig.find_bone(part.skin.get_bind_name(i))
			if bone<0:bone=part.skin.get_bind_bone(i)
			bones.append(rig.global_transform*rig.get_bone_global_pose(bone)*part.skin.get_bind_pose(i))
		for i in part.mesh.get_surface_count():
			var arrays:=part.mesh.surface_get_arrays(i)
			var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var joints: PackedInt32Array=arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
			for j in vertices.size():
				var y:=0.
				for k in 4:
					var b:=j*4+k
					if weights[b]>0.:y+=weights[b]*(bones[joints[b]]*vertices[j]).y
				maximum=maxf(maximum,y-actor.global_position.y)
				minimum=minf(minimum,y-actor.global_position.y)
	assert(absf(minimum)<.025,"Shoes above/below floor: "+str(minimum))
	return maximum

func portal(center: Vector3,min_width: float) -> void:
	var found:=false
	for segment in view.walls:
		var node: Node3D=segment[0]
		if not node.position.is_equal_approx(center):continue
		found=true
		var width:=INF
		var clearance:=INF
		for part: MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
			var local:=node.global_transform.affine_inverse()*part.global_transform
			var faces:=part.mesh.get_faces()
			for i in range(0,faces.size(),3):
				var left:=INF
				var right:=-INF
				var low:=INF
				var high:=-INF
				for j in 3:
					var p: Vector3=(local*faces[i+j])*node.scale
					left=minf(left,p.x)
					right=maxf(right,p.x)
					low=minf(low,p.y)
					high=maxf(high,p.y)
				if high<=.05:continue # Brass threshold and floor stripes.
				if left<=0. and right>=0.:
					clearance=minf(clearance,low)
				elif low<1.7:width=minf(width,minf(absf(left),absf(right))*2.)
		print("Portal ",center," clear width ",width," height ",clearance)
		assert(width>=min_width and width<1.8)
		assert(clearance>2.05 and clearance<2.35)
	assert(found,"Unaligned or split door "+str(center))

func check_tiles(cells:Array) -> void:
	var nodes:=view.dressing.get_node("FloorTiles").get_children()
	var at:={}
	var material_mesh:={}
	var total:=0
	var rendered:=DisplayServer.get_name()!="headless"
	for cell in cells:at[Vector2i(cell.x,cell.y)]=cell.surfaceId
	assert(nodes.size()<cells.size()/2.)
	for node in nodes:
		var grouped:=node is MultiMeshInstance3D
		var mesh:Mesh=node.multimesh.mesh if grouped else node.mesh
		var count:int=node.multimesh.instance_count if grouped else 1
		total+=count
		# The dummy renderer does not keep the per-instance transform buffer.
		if not rendered:
			material_mesh[mesh.get_instance_id()]=mesh
			continue
		for i in count:
			var local:Transform3D=node.multimesh.get_instance_transform(i) if grouped else node.transform
			var area:=local*mesh.get_aabb()
			assert(area.size.is_equal_approx(Vector3(.5,.038,.5)) and is_zero_approx(area.end.y))
			var cell:=Vector2i(floori(area.position.x*2.+.001),floori(area.position.z*2.+.001))
			assert(at.has(cell),"Repeated or misplaced cell "+str(cell))
			var finish:String=at[cell]
			if material_mesh.has(finish):assert(material_mesh[finish]==mesh)
			else:material_mesh[finish]=mesh
			at.erase(cell)
	assert(total==cells.size() and material_mesh.size()>1)
	if rendered:assert(at.is_empty())
	# Quality changes must still update every patch of the same finish.
	view.library.relief.refresh(0)
	for mesh in material_mesh.values():assert(mesh.surface_get_material(0) is StandardMaterial3D)
	view.library.refresh_surfaces()
	# An extreme cluster of lamps over a single cell must not compete for
	# light slots with a neighbouring patch.
	var crowd:Array[AABB]=[]
	for i in 9:crowd.append(AABB(Vector3(.1,-.5,.1),Vector3(.2,1.,.2)))
	var test:=Node3D.new()
	var points:=[]
	for i in 4:points.append(Vector3(.25+i*.5,0.,.25))
	preload("res://scripts/floor_tiles.gd")._patch(test,material_mesh.values()[0],Transform3D.IDENTITY,points,crowd,8)
	assert(test.get_child_count()==3 and test.get_child(0) is MeshInstance3D)
	assert(test.get_child(0).position==points[0] and test.get_child(2).multimesh.instance_count==2)
	test.free()
	print("Verified ",cells.size()," cells in ",nodes.size()," floor batches")

func run() -> void:
	create_timer(20.).timeout.connect(quit.bind(1))
	var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0])).active
	view.playable=true
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var player: Dictionary=data.presences[0]
	player.x=data.layout.entrance.x
	player.y=data.layout.entrance.y
	player.directionX=0
	player.directionY=1
	player.equippedItemIds=["server-click-pen"]
	for party in data.parties:
		# The opening fixture is still waiting at the stand. Move this
		# scale check to dinner before measuring seated diners and props.
		party.state="dining"
		party.servicePhase="server-two-bite-check"
		party.platesOnTable=party.size
		party.drinksServed=true
	view.update_snapshot(data)
	check_tiles(data.layout.cells)
	view.set_process(false)
	for i in 220:view._process(.08)
	var staff: Node3D=view.actors.values()[0].actor
	var standing:=height(staff)
	print("Player height ",standing)
	assert(standing>1.4 and standing<1.55)
	assert(staff.find_child("Equip_I016_Spine",true,false)!=null)
	assert(staff.find_children("*","Label3D",false,false).is_empty())
	for worker in view.coworkers.crew.values():
		assert(worker.actor.scale.is_equal_approx(staff.scale))
	for walker in view.scenery._walkers:
		assert(walker[0].scale.is_equal_approx(staff.scale))
	var seated:=0
	for guest in view.diners.guests.values():
		assert(guest.actor.scale.is_equal_approx(staff.scale))
		if guest.sit==1.:
			seated+=1
			var top:=height(guest.actor)
			print("Seated height ",top)
			assert(top>1.12 and top<1.36)
			assert(guest.plate.visible and guest.cup.visible)
			assert(is_equal_approx(guest.plate.position.y,.755))
	assert(seated>=2)
	portal(Vector3(1.25,0,0),.75)
	portal(Vector3(7,0,4),1.10)
	await capture("room-entry",.27,staff.position+Vector3(.4,1.12,.45),.35)
	await capture("room-tables",PI*.25,staff.position+Vector3(.63,.95,.59),.31)
	player.x=14
	player.y=8
	player.directionX=-1
	player.directionY=0
	view.update_snapshot(data)
	for i in 80:view._process(.08)
	await capture("room-kitchen",PI*1.75,Vector3(7,1,4),.41)
	await capture("room-service-door",PI*.38,Vector3(7,1,4),.35)
	await capture("room-dining",PI*.25,Vector3(6,1.2,4),.86)
	await capture("room-reverse",PI*1.25,Vector3(6,1.2,4),.86)
	print("Verified room scale")
	view.queue_free()
	await process_frame
	quit()
