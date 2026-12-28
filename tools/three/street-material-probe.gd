extends RefCounted
## Material probe for check-street-materials.gd. Run via
## node tools/three/check-commute-live.mjs --profile-street --materials
## Force a first draw of each real street material with no unrelated 3D
## geometry in the lens. Keep the same world, skins, instance buffers and
## MSAA. This runs in a disposable process, never during gameplay.
const Street=preload("res://scripts/commute_street.gd")
const Loading=preload("res://scripts/room_loading.gd")
const LAYER:=1<<16
const HITCH_US:=16667 # One frame at 60 Hz, even at a higher display cap.
var source:={}
var rows:={}
var rendered:=DisplayServer.get_name()!="headless"

func area(b:Street,node:GeometryInstance3D) -> String:
	if b.cockpit.actor.is_ancestor_of(node):return "driver"
	if b.cockpit.is_ancestor_of(node):return "cabin"
	if b.exterior_model.is_ancestor_of(node):return "parked"
	if b.lens.is_ancestor_of(node):return "camera"
	if b.district.is_ancestor_of(node):return "district"
	for car in b.activity.cars:
		if car.node.is_ancestor_of(node):return "traffic"
	for person in b.activity.walkers:
		if person.node.is_ancestor_of(node):return "pedestrian"
	return "unknown"

func identify(b:Street,node:GeometryInstance3D,mat:Material) -> String:
	if node is Label3D:return "Label3D"
	if node is Sprite3D:return "Sprite3D"
	if not rendered and node is MeshInstance3D and node in b.cockpit.cabin_view.mirrors.panes:return "mirror (inactive)"
	if node==b.doorstep:return "newspaper"
	if mat==b.asphalt:return "asphalt"
	if mat==b.paint:
		if node is MultiMeshInstance3D:
			if node.multimesh.mesh==Street.Block.Grove.leaf:return "foliage"
			return "building" if node.multimesh.mesh is BoxMesh else "exterior-detail"
		return "window-detail"
	if mat==b.vehicle_renderer.strokes:return "outlines"
	if mat==Street.Look.glazing and mat:return "tinted-glass"
	if mat==Street.Block.Lot.Art.shade:return "tyre-contact"
	if mat is ShaderMaterial and mat.shader:
		if mat.shader==b.vehicle_renderer.fills:return "cel"
		if mat.shader==Street.Look.coach_program:return "coachwork"
		return mat.shader.resource_path.get_file()
	if mat is StandardMaterial3D:
		if mat.albedo_texture is ViewportTexture:return "mirror"
		if mat.albedo_texture:return "display"
		return "tinted-glass" if mat.transparency else "solid"
	return "unknown"

func collect(b:Street) -> void:
	for node:GeometryInstance3D in b.stage.find_children("*","GeometryInstance3D",true,false):
		var mesh:Mesh
		if node is MeshInstance3D:
			mesh=node.mesh
			if not mesh:continue # No navigation screen on a radio-only model.
		elif node is MultiMeshInstance3D:mesh=node.multimesh.mesh
		else:assert(node is Label3D or node is Sprite3D,node.get_class())
		assert(not (node.layers & LAYER) and not node.material_overlay)
		var owner:=area(b,node)
		for i in (mesh.get_surface_count() if mesh else 1):
			var mat:Material=node.material_override
			if not mat and node is MeshInstance3D and node.get_surface_override_material_count()>i:
				mat=node.get_surface_override_material(i)
			if not mat and mesh:mat=mesh.surface_get_material(i)
			var family:=identify(b,node,mat)
			assert(owner!="unknown" and family not in ["unknown",""],str([node.get_path(),family,mat]))
			var base:=mesh.surface_get_material(i) if mesh else null
			var name:=base.resource_name if base else ""
			var layout:=str(mesh.surface_get_format(i)) if mesh is ArrayMesh else mesh.get_class() if mesh else node.get_class()
			var key:="/".join([owner,family,name,layout])
			if not rows.has(key):
				rows[key]={"area":owner,"material":family,"finish":name,"layout":layout,"surfaces":0}
				source[key]=[node,mat]
			elif node is Label3D and node.text:source[key]=[node,mat]
			rows[key].surfaces+=1

func present(b:Street,key:String) -> void:
	var node:GeometryInstance3D=source[key][0]
	# Some garments have several named dyes on one skinned mesh. Draw the
	# selected override across that mesh so no sibling finish is measured.
	if node is MeshInstance3D:node.material_override=source[key][1]
	var parent:=node as Node3D
	while parent:
		parent.show()
		parent=parent.get_parent() as Node3D
	node.visibility_range_end=0.
	node.visibility_range_begin=0.
	node.layers=LAYER
	if not b.lens.is_ancestor_of(node):
		var bounds:=node.global_transform*node.get_aabb()
		var focus:=bounds.get_center()
		b.lens.global_position=focus+Vector3(.2,.45,1.)*clampf(bounds.size.length(),.6,75.)
		b.lens.look_at(focus)
	# A distant block or skinned mesh may have an imported origin well
	# outside its visible vertices. Keep the selected instance submitted.
	node.extra_cull_margin=512.

func measure(b:Street,key:String) -> bool:
	var pipelines:=Loading.pipeline_count()
	var times:Array[int]=[]
	var calls:=0
	var start:=Time.get_ticks_usec()
	if source.has(key):present(b,key)
	for i in 4:
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		times.append(now-start)
		start=now
		calls=maxi(calls,b.stage.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
	if source.has(key):source[key][0].layers=0
	var row:Dictionary=rows[key]
	row.frames_us=times
	row.peak_us=times.max()
	row.hitch=row.peak_us>=HITCH_US
	row.new_pipelines=Loading.pipeline_count()-pipelines
	row.draw_calls=calls
	return not source.has(key) or calls>rows.sky.draw_calls

func scan(b:Street,packet:Dictionary,output:String) -> bool:
	var tree:=b.get_tree()
	# Disable the main and reflected views before the first frame. Populate
	# the actual street using the normal import workers, with a fixed fleet.
	b.lens.cull_mask=LAYER
	b.setup(packet)
	b.stage.render_target_update_mode=SubViewport.UPDATE_DISABLED
	b.set_process(false)
	b.set_process_input(false)
	b.activity.set_process(false)
	b.focused=true
	b.activity.rng.seed=194
	b.activity.choose_fleet()
	if rendered:
		var mirrors=b.cockpit.cabin_view.mirrors
		if not mirrors.capture:mirrors._allocate(b)
		mirrors.capture.render_target_update_mode=SubViewport.UPDATE_DISABLED
	var target:=b.activity.counts
	for n in 600:
		b.stream()
		b.activity._process(1./60.)
		await tree.process_frame
		if b.pending.is_empty() and b.activity.cars.size()==target.x and b.activity.walkers.size()==target.y:break
	assert(target.x>0 and target.y>0 and b.activity.cars.size()==target.x and b.activity.walkers.size()==target.y)
	assert(b.pending.is_empty() and packet.frontages.size()==3)
	collect(b)
	var families:={}
	for item in rows.values():
		families[item.material]=true
	for family in ["asphalt","building","foliage","home_glazing.gdshader","coachwork","cel","car_trim.gdshader","car_headlights.gdshader","tyre-contact","outlines"]:
		assert(families.has(family),family)
	if rendered:
		assert(families.has("mirror"))
		# Pay the cost of the 4K target separately. A clear-only draw has
		# neither sky nor geometry and therefore cannot implicate either.
		var environment:=b.lens.environment
		b.lens.environment=Environment.new()
		rows.viewport={"area":"baseline","material":"clear","surfaces":0}
		var sky:=environment.sky.sky_material as ShaderMaterial
		rows.sky={"area":"district","material":sky.shader.resource_path.get_file(),"surfaces":1}
		await RenderingServer.frame_post_draw
		b.stage.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		await measure(b,"viewport")
		b.lens.environment=environment
		await measure(b,"sky")
		for key in source:
			await RenderingServer.frame_post_draw
			if not await measure(b,key):
				push_error("Material did not draw "+key)
				return false
	var report:={"rendered":rendered,"blocks":b.batches.size(),"cars":target.x,"walkers":target.y,"addresses":packet.places.size(),
		"resolution":str(b.stage.size),"threshold_us":HITCH_US,"materials":rows,
		"adapter":RenderingServer.get_video_adapter_name(),"fps_cap":Engine.max_fps,"msaa":b.stage.msaa_3d}
	var file:=FileAccess.open(output.path_join("street-materials.json"),FileAccess.WRITE)
	if not file:return false
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print("Outdoor materials complete ",rows.size()," · rendered ",rendered," · ",families.keys()," · population ",target)
	return true
