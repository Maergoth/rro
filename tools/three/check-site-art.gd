extends SceneTree
## Exercise the actual parcel loader, including collision envelopes, material
## tagging, repeated instances and clearance. Pass an output folder for pictures.
const Room=preload("res://scripts/iso_room.gd")
const Maps=preload("res://scripts/outdoor_surfaces.gd")
const SPAN:={"Tree":2.,"Rock":1.5,"Debris":1.25}
const KINDS:={"Tree":[0,4],"Rock":[6],"Debris":[4,5,6,9]}
var room:=Room.new()
var errors:PackedStringArray=[]
var output:=""

func _initialize() -> void:
	root.unfocusable=true
	var args:=OS.get_cmdline_user_args()
	if args and DisplayServer.get_name()!="headless":output=args[0]
	run.call_deferred()

func check(ok:bool,note:String) -> void:
	if ok:return
	push_error(note)
	errors.append(note)

func verify(ob:Dictionary) -> void:
	var model:MeshInstance3D=room.obstacles[ob.id]
	var bounds:=model.transform*model.get_aabb()
	var ext:=bounds.size
	var center:=bounds.get_center()
	check(bounds.position.y>-.029 and bounds.position.y<-.027,"Seated on grade "+ob.id)
	check(absf(center.x-ob.x)<.001 and absf(center.z-ob.z)<.001,"Original footprint centre "+ob.id)
	check(ext.x<ob.span and ext.z<ob.span and maxf(ext.x,ext.z)>ob.span*.70,"Within reserved parcel area "+ob.id)
	check(model.mesh.get_surface_count()==1 and model.get_active_material(0)==room.scenery._paint,"One district pass "+ob.id)
	var arrays:=model.mesh.surface_get_arrays(0)
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
	var tags:={}
	for c in colors:tags[roundi(c.a*255./8.)-1]=true
	check(tags.size()==KINDS[ob.kind].size(),"Correct finish count "+ob.id+" "+str(tags))
	for tag in KINDS[ob.kind]:check(tags.has(tag),"Finish %d on "%tag+ob.id)
	for i in range(0,indices.size(),3):
		var a:=indices[i]
		var b:=indices[i+1]
		var c:=indices[i+2]
		if colors[a].a!=colors[b].a or colors[a].a!=colors[c].a:
			check(false,"Mixed surface tags "+ob.id)
			break
		if (vertices[b]-vertices[a]).cross(vertices[c]-vertices[a]).length_squared()<1e-15:
			check(false,"Degenerate triangle "+ob.id)
			break
	var density:=indices.size()/(6.*(ext.x*ext.y+ext.x*ext.z+ext.y*ext.z))
	check(density>=87.65 and indices.size()<=3*5000,"Detail budget "+ob.id)
	print("%s %d triangles, %.1f triangles/m², finishes %s"%[ob.id,indices.size()/3.,density,str(tags.keys())])

func shot(label:String,from:Vector3,to:Vector3) -> void:
	if not output:return
	room.lens.look_at_from_position(from,to)
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	var frame:=room.viewport_3d.get_texture().get_image()
	check(frame.save_png(output.path_join("site-"+label+".png"))==OK,"save "+label)

func run() -> void:
	room.playable=true
	root.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.map_size=Vector2(1.,1.)
	var site:={"id":"test","width":24,"height":32,"area":"Suburbs","obstacles":[]}
	var bays:=[{"x":2,"index":0,"space":""}]
	for i in SPAN.size():
		var kind:String=SPAN.keys()[i]
		for v in 2:site.obstacles.append({"x":3.5+2.5*v,"z":3.+2*i,"kind":kind,"span":SPAN[kind],"id":kind+str(v)})
	site.obstacles.append({"x":9.5,"z":3.,"kind":"Tree","span":2.,"id":"repeat"})
	var started:=Time.get_ticks_usec()
	room.set_frontage({},bays,[],site)
	print("Lot and 7 obstructions %.2f ms"%[(Time.get_ticks_usec()-started)*.001])
	for ob in site.obstacles:verify(ob)
	var pieces:=room.obstacles.duplicate()
	check(pieces.Tree0.mesh==pieces.repeat.mesh and pieces.Tree1.mesh!=pieces.repeat.mesh,"Shared variants")
	room.set_frontage({},bays,[],site)
	check(room.obstacles.Tree0==pieces.Tree0,"Unchanged site does not reload")
	var paint:ShaderMaterial=room.scenery._paint
	for q in [0,2,3]:
		Maps.refresh(q)
		check(paint.get_shader_parameter("detail_level")==q,"Live surface quality")
		for key in ["outdoor_maps","wood_map","metal_map"]:
			check((paint.get_shader_parameter(key)!=null)==(q>0),"Map binding "+key)
	if output:
		room.eye_level(true)
		room.viewport_3d.size=Vector2i(1600,1000)
		room.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
		room.lens.keep_aspect=Camera3D.KEEP_HEIGHT
		room.lens.fov=53.
		room.lot.visible=true
		paint.set_shader_parameter("sun",Vector3(-.47,.83,.34).normalized())
		await shot("trees",Vector3(4.82,1.35,6.36),Vector3(4.7,1.34,3.))
		await shot("stone",Vector3(4.22,1.18,6.21),Vector3(3.52,.28,5.))
		await shot("rubble",Vector3(5.13,1.15,8.02),Vector3(5.92,.25,7.))
		await shot("land",Vector3(5.,5.9,10.2),Vector3(4.75,.84,5.))
	site.obstacles.clear()
	room.set_frontage({},bays,[],site)
	check(room.obstacles.is_empty() and not is_instance_valid(pieces.Tree0),"Clearing removes all parcel meshes")
	room.free()
	print("Site art checks ",errors)
	quit(0 if errors.is_empty() else 1)
