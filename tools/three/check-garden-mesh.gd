extends SceneTree
## Check the actual meshes and each view's transforms with the dummy renderer.
const Art=preload("res://scripts/exterior_art.gd")
const Garden=preload("res://scripts/garden_mesh.gd")
const PIECES:=["rock","fence","palm","planter","hedge","roses","lavender","urn"]
var errors:=[]

class Yard extends Art:
	var submitted:Dictionary
	func bake(parent:Node3D) -> void:
		# The headless backend does not keep GPU instance buffers.
		submitted=rows.duplicate()
		super.bake(parent)

func check(ok:bool,message:String) -> void:
	if not ok and not errors.has(message):
		errors.append(message)
		push_error(message)

func topology(id:String,mesh:Mesh) -> void:
	check(mesh==Garden.mesh(id),"shared resource "+id)
	var arrays:=mesh.surface_get_arrays(0)
	var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
	var palette:={}
	var lit_faces:=0
	check(vertices.size()==colors.size() and vertices.size()==normals.size(),id+" vertex data complete")
	for i in range(0,indices.size(),3):
		var a:=indices[i]
		var b:=indices[i+1]
		var c:=indices[i+2]
		var n:=(vertices[c]-vertices[a]).cross(vertices[b]-vertices[a]).normalized()
		if n.y>.35:lit_faces+=1
		check(n.is_finite() and n.dot(normals[a])>.99 and n.dot(normals[b])>.99 and n.dot(normals[c])>.99,
				id+" nondegenerate faces and clockwise winding")
	for tint in colors:
		check(tint.a==1.,id+" cannot trigger window lighting")
		palette[tint.to_rgba32()]=true
	check(lit_faces and palette.size()>=3,id+" painted highlights")

func catalog() -> void:
	var art:=Yard.new()
	for id in PIECES+["mailbox","birdbath","fountain","bistro","bench","chair","lamp","lantern","bollard","sign"]:
		var model:=art.prop(id,0,"slate")
		var bounds:AABB=model.get_meta("bounds")
		check(bounds.position.y>=-.001 and bounds.size.y>.46,id+" grounded")
		if id!="palm":check(bounds.size.x<=1.001 and bounds.size.z<=1.001,id+" stays in a cell")
		for batch in model.get_children():
			check(batch is MultiMeshInstance3D and batch.material_override==art.surface,id+" keeps street shader")
			check(not batch.multimesh.mesh is SphereMesh,id+" original silhouette")
		model.free()
		var rotated:=art.prop(id,90,"ocean")
		var turned:AABB=rotated.get_meta("bounds")
		check(is_equal_approx(bounds.size.x,turned.size.z) and is_equal_approx(bounds.size.z,turned.size.x),id+" thumbnail bounds rotate")
		rotated.free()
	art.prop("rock",0,"slate").free()
	var slate:=art.submitted
	art.prop("rock",0,"berry").free()
	check(slate["garden/outcrop"]!=art.submitted["garden/outcrop"] and slate["garden/scree"]==art.submitted["garden/scree"],
			"Paint changes stone and preserves foliage")
	art.free()

func stress() -> void:
	var landscape:={"objects":[],"cells":[{"x":1,"y":3,"surfaceId":"grass"},{"x":2,"y":3,"surfaceId":"stone"}]}
	for i in 96:
		landscape.objects.append({"definitionId":PIECES[i%PIECES.size()],"colorId":"slate","rotation":90*(i%4),
				"x":14+i%12,"y":-8+floori(i/12.)})
	var shell:={"width":24,"height":20,"levels":[{"windows":[[4,5,17,18],[6,7,12],[2,3,4,18,19,20],[7,8]]}]}
	var home:={"kind":"home","x":10,"facing":1,"snapshot":shell,"exterior":landscape,"parcelShape":"block"}
	var studio:=Yard.new()
	var street:=Yard.new()
	studio.setup(home)
	street.setup(home.merged({"street":true}))
	var batches:=0
	var pieces:=0
	var triangles:=0
	for id:String in studio.submitted:
		if not id.begins_with("garden/"):continue
		check(studio.submitted[id]==street.submitted[id] and studio.meshes[id]==street.meshes[id],id+" shared preview and street")
		batches+=1
		pieces+=street.submitted[id].size()
		var mesh:Mesh=street.meshes[id]
		triangles+=roundi(mesh.get_faces().size()/3.)*street.submitted[id].size()
	check(studio.submitted["garden/outcrop"].size()==12 and batches<=18 and triangles<120000,"96 props share bounded batches")
	var rocks:Array=studio.submitted["garden/outcrop"]
	check(rocks[0][0].basis!=rocks[1][0].basis,"Geology varies across cells")
	var shape:=Garden.mesh("outcrop").get_aabb().merge(Garden.mesh("scree").get_aabb())
	for record in rocks:
		var pose:Transform3D=record[0]
		var box:AABB=Transform3D(pose.basis,Vector3.ZERO)*shape
		check(box.position.x>=-.5 and box.position.z>=-.5 and box.end.x<=.5 and box.end.z<=.5,"Rock turn stays inside square")
	var found:=false
	for record in studio.submitted["garden/turf"]:
		var position:Vector3=record[0].origin
		var tile:=Vector2i((Vector2(position.x,position.z)-Art.YARD_ORIGIN).floor())
		if tile==Vector2i(1,3):found=true
		check(tile!=Vector2i(2,3) and not (tile.x in [5,6,10,11,12] and tile.y>=-1),"No blades on stone or on driveway")
	check(found,"Painted grass gets a tuft")
	var count:=street.get_child_count()
	var start:=Time.get_ticks_usec()
	for i in 10:street.show_layout(landscape)
	print("96 garden props and lawn · ",batches," batches, ",pieces," instances, ",triangles," triangles, ",
			(Time.get_ticks_usec()-start)*.0001," ms per full property rebuild")
	check(street.get_child_count()==count and street.rows.is_empty(),"Rebuild releases old geometry")
	landscape.objects.clear()
	street.show_layout(landscape)
	check(not street.submitted.has("garden/outcrop") and not street.submitted.has("garden/ceramic"),"Cleared lot releases prop batches")
	studio.free()
	street.free()

func _initialize() -> void:
	catalog()
	stress()
	for id in Garden.library:topology(id,Garden.library[id])
	print("Garden art ",Garden.library.size()," cached meshes. Failures ",errors)
	quit(int(not errors.is_empty()))
