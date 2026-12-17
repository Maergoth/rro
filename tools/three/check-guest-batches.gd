extends SceneTree
## Compare the same outfits with and without grouped meshes. Run headless
## for trousers and shirt fallback. A renderer also checks shirt morphs.
## An optional output directory after -- saves paired close and distant views.
const GuestMeshes=preload("res://scripts/guest_meshes.gd")
const wardrobe=preload("res://runtime3d/wardrobe.gd")
const appearance=preload("res://runtime3d/appearance.gd")
var renderer:=preload("res://runtime3d/look_render.gd").new()
var control:=GuestMeshes.new()
var grouped:=GuestMeshes.new()
var headless:=DisplayServer.get_name()=="headless"

func _initialize() -> void:
	run.call_deferred()

func _wear(cache,style:Dictionary):
	var actor:=wardrobe.new()
	root.add_child(actor)
	actor.setup(renderer.load_art)
	cache.dress(self,actor,style)
	renderer.contours.clear()
	actor.pose(1,.7)
	return actor

func _pieces(actor) -> Dictionary:
	var result:={}
	for piece in actor.rig.get_children():
		if piece is MeshInstance3D:result[piece.mesh]=piece
	return result

func _release(actor) -> void:
	# Keep overrides alive through node teardown. Godot's dummy renderer
	# may still query the apron material as its MeshInstance3D is freed.
	var retained:=[]
	for piece in actor.find_children("*","MeshInstance3D",true,false):
		for j in piece.mesh.get_surface_count():retained.append(piece.get_surface_override_material(j))
	actor.free()

func _compare(id:String,before:Dictionary,after:Dictionary,broad:bool) -> bool:
	var ids:PackedStringArray=grouped.groups[id]
	var recipe:Dictionary=grouped.meshes[id]
	var piece:MeshInstance3D=after[recipe.mesh]
	var mesh:ArrayMesh=piece.mesh
	assert(mesh.get_surface_count()==1)
	var arrays:=mesh.surface_get_arrays(0)
	var colors:PackedColorArray=piece.get_surface_override_material(0).get_shader_parameter("dyes")
	var tags:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV2]
	var morphs:Array=mesh.surface_get_blend_shape_arrays(0) if mesh.get_blend_shape_count() else []
	var spans:=[]
	var at:=0
	var swatch:=0
	var triangles:=PackedInt32Array()
	var expected:={}
	for level in grouped.ERRORS:expected[level]=PackedInt32Array()
	for panel in ids:
		var solo:Dictionary=control._store([panel])[panel]
		var source:MeshInstance3D=before[solo.mesh]
		assert(grouped._same_skin(piece.skin,source.skin))
		var original:PackedColorArray=source.get_surface_override_material(0).get_shader_parameter("dyes")
		var data:Array=source.mesh.surface_get_arrays(0)
		var end:int=at+data[Mesh.ARRAY_VERTEX].size()
		for slot in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS]:
			var width:=4 if slot in [Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS] else 1
			assert(arrays[slot].slice(at*width,end*width)==data[slot],panel)
		assert(mesh.get_blend_shape_count()==source.mesh.get_blend_shape_count())
		if morphs:
			assert(mesh.get_blend_shape_name(0)==&"Broad" and mesh.blend_shape_mode==source.mesh.blend_shape_mode)
			assert(piece.get_blend_shape_value(0)==float(broad))
			var shape:Array=source.mesh.surface_get_blend_shape_arrays(0)[0]
			for slot in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL]:
				assert(morphs[0][slot].slice(at,end)==shape[slot])
		for i in solo.colors.size():assert(colors[swatch+i]==original[i],panel)
		for i in end-at:assert(tags[at+i]==data[Mesh.ARRAY_TEX_UV2][i]+Vector2(swatch,0),panel)
		swatch+=solo.colors.size()
		spans.append({"id":panel,"offset":at,"first":triangles.size()})
		var ix:PackedInt32Array=data[Mesh.ARRAY_INDEX]
		var levels:=control._levels(panel,ix.size())
		for j in ix.size():triangles.append(ix[j]+at)
		for level in grouped.ERRORS:
			ix=levels.get(level,ix)
			for j in ix.size():expected[level].append(ix[j]+at)
		at=end
	assert(triangles==arrays[Mesh.ARRAY_INDEX])
	var levels:=grouped._group_levels(spans,triangles)
	var current:=triangles
	for level in grouped.ERRORS:
		current=levels.get(level,current)
		assert(current==expected[level],id)
	return true

func _captures(path:String) -> void:
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.fov=43.
	camera.current=true
	assert(DirAccess.make_dir_recursive_absolute(path)==OK)
	for cache in [control,grouped]:
		var pair:=[]
		for i in 2:
			var style:=appearance.visitor("print",i)
			style.merge({"top":1 if i==0 else 10,"legs":6,"broad":i==1,"belt":"canvas-belt"},true)
			var actor=_wear(cache,style)
			actor.position.x=-.45 if i==0 else .45
			if i:actor.scale.x=-1.
			pair.append(actor)
		for distance in [1.55,5.95,6.05,9.95,10.05]:
			camera.position=Vector3(0,1.2,distance)
			await RenderingServer.frame_post_draw
			var name:="grouped" if cache.batch_outfits else "separate"
			assert(root.get_texture().get_image().save_png(path.path_join("%s-%.2f.png"%[name,distance]))==OK)
		for actor in pair:_release(actor)

func run() -> void:
	create_timer(30.).timeout.connect(quit.bind(1))
	renderer.shaders()
	control.batch_outfits=false
	var checked:={}
	for i in range(1,wardrobe.CASUAL_TOPS.size()):
		var style:=appearance.visitor("sample",i)
		style.merge({"top":i,"legs":i%wardrobe.BOTTOMS.size(),"broad":i%2==1,"belt":"canvas-belt"},true)
		var a=_wear(control,style)
		var b=_wear(grouped,style)
		var before:=_pieces(a)
		var after:=_pieces(b)
		assert(before.size()-after.size()==(2 if headless else 3))
		var shirt:String=wardrobe.CASUAL_TOPS[i]
		var legs:String=wardrobe.BOTTOMS[style.legs]
		if headless:
			assert(not grouped.meshes[shirt] and b.active.has(shirt) and b.active.has(shirt+"_front"))
		elif not _compare(shirt,before,after,style.broad):
			quit(1)
			return
		if not _compare(legs,before,after,style.broad):
			quit(1)
			return
		if checked.has(legs):assert(checked[legs]==grouped.meshes[legs].mesh)
		checked[legs]=grouped.meshes[legs].mesh
		_release(a)
		_release(b)
	assert(checked.size()==wardrobe.BOTTOMS.size())
	var partial:=appearance.visitor("sample",1)
	partial.apron=1
	var wearer=_wear(grouped,partial)
	var base:String=wardrobe.BOTTOMS[partial.legs]
	assert(_pieces(wearer).has(grouped.separates[base].mesh))
	assert(not _pieces(wearer).has(checked[base]))
	_release(wearer)

	# A different bind pose on the upper must leave all three panels
	# independently skinned. Modify a private Skin, never the template.
	var rejected:=GuestMeshes.new()
	var actor:=wardrobe.new()
	root.add_child(actor)
	actor.setup(renderer.load_art)
	var upper:=base+"_upper"
	assert(actor.cache_part(upper))
	for part in actor.loaded[upper]:
		var skin:Skin=part.skin.duplicate()
		skin.set_bind_pose(0,skin.get_bind_pose(0).translated(Vector3.UP))
		part.skin=skin
	partial.apron=2
	rejected.dress(self,actor,partial)
	assert(not rejected.meshes[base])
	for panel in rejected.groups[base]:
		assert(_pieces(actor).has(rejected._store([panel])[panel].mesh))
	_release(actor)
	if not headless and OS.get_cmdline_user_args():await _captures(OS.get_cmdline_user_args()[0])
	renderer.free()
	print("Guest batches passed for all trouser cuts and ", "shirt fallback" if headless else "all shirt morphs")
	quit()
