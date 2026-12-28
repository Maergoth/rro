extends "check-commute-street.gd"
## Headless coverage and packed row identity checks. An explicitly requested
## rendered comparison may pass -- --capture <folder> to write the same
## fixed views from both revisions without starting a session or taking input.
func run() -> void:
	var args:=OS.get_cmdline_user_args()
	var rendered:=DisplayServer.get_name()!="headless"
	if rendered and (args.size()!=2 or args[0]!="--capture"):
		quit(2)
		return
	create_timer(35.).timeout.connect(quit.bind(1))
	var data:=fixture(13.)
	data.width=2400
	data.depth=2040
	data.vehicle=""
	# A dry grid removes time-varying waves from the pixel comparison.
	var b:=make(data)
	b.activity.set_process(false)
	b.hud.hide()
	b.set_process_input(false)
	await process_frame
	if rendered:
		var folder:=args[1]
		DirAccess.make_dir_recursive_absolute(folder)
		Engine.time_scale=0.
		b.stage.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		b.stage.get_parent().set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		b.stage.get_parent().size=Vector2(1600,900)
		b.stage.size=Vector2i(1600,900)
		await capture(b,folder,"avenue",Vector3(159.,1.65,159.),Vector3(305.,2.,160.))
		await capture(b,folder,"crossing",Vector3(161.,1.65,161.),Vector3(207.,3.5,108.))
		await capture(b,folder,"rooftop",Vector3(170.,55.,170.),Vector3(354.,5.,368.))
		Engine.time_scale=1.
	if b.has_method("count_buildings"):
		await exercise(b)
	elif not rendered:check(false,"Missing spatial coverage implementation")
	b.free()
	await process_frame
	print("Street horizon checks ",errors)
	quit(0 if errors.is_empty() else 1)

func capture(b,folder:String,label:String,eye:Vector3,target:Vector3) -> void:
	b.lens.look_at_from_position(eye,target)
	for i in 12:await process_frame
	await RenderingServer.frame_post_draw
	var img:Image=b.stage.get_texture().get_image()
	check(img.save_png(folder.path_join(label+".png"))==OK,"Capture failed")
	print(label," size ",img.get_size()," draws ",b.stage.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," primitives ",b.stage.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))

# Compare the compact stream with the former vertex shader's cell sampling
# rule. The complete original 16-float record must survive for every visible
# instance in the same order. Also verify the high bit of a full 8x8 page.
func verify(horizon) -> int:
	var saved:=0
	var correct:=true
	for page in horizon.tiles.values():
		var kept:=PackedFloat32Array()
		var source:PackedFloat32Array=page.source
		for offset in range(0,source.size(),16):
			var k:=Vector2i(floori(source[offset+3]/40.),floori(source[offset+11]/40.))
			if source[offset+15]>0 and horizon.mask.get_pixelv(k).r>.5:saved+=1
			else:kept.append_array(source.slice(offset,offset+16))
		if page.visible_rows()!=kept:correct=false
		var n:int=page.batch.multimesh.visible_instance_count
		if n<0:n=page.batch.multimesh.instance_count
		if n*16!=kept.size() or page.batch.visible!=bool(n):correct=false
	check(correct,"Projection, colour, batch order, count or visibility changed")
	return saved

func verify_crown(horizon) -> void:
	var src:=Street.Block.Grove.Arbor.new()
	src.silhouette()
	check(src.distant.size()==216,"All five lobes and trunk in 72 distant triangles")
	var dst:Array=horizon.tree_mesh().surface_get_arrays(0)
	var vertices:PackedVector3Array=dst[Mesh.ARRAY_VERTEX]
	var faces:PackedInt32Array=dst[Mesh.ARRAY_INDEX]
	var normals:PackedVector3Array=dst[Mesh.ARRAY_NORMAL]
	check(vertices.size()==226 and faces.size()==1008,"Horizon tree fits 336 triangles including its trunk")
	var top:=0.
	var roots:=0
	for v in vertices:
		top=maxf(top,v.y)
		if v.y==-.5 and Vector2(v.x,v.z).length()<.05:roots+=1
	check(roots==6 and is_equal_approx(top,.5),"Trunk anchored at ground below the offset leader")
	for i in range(0,faces.size(),3):
		var a:=vertices[faces[i]]
		var b:=vertices[faces[i+1]]
		var c:=vertices[faces[i+2]]
		var n:=normals[faces[i]]+normals[faces[i+1]]+normals[faces[i+2]]
		var cross:=(c-a).cross(b-a)
		check(cross.length_squared()>1e-12,"Horizon tree degenerate triangle")
		if cross.dot(n)<0.:
			var reverse:=i+3 if i%6==0 else i-3
			check(faces[i]==faces[reverse] and faces[i+1]==faces[reverse+2] and faces[i+2]==faces[reverse+1],"Horizon tree winding")

func verify_planting() -> void:
	var plants:=[]
	var grove:=Street.Block.Grove.Survey.new(func(pos,span,tint,form):plants.append([pos,span,tint,form]))
	for district in ["us-gulf-coast","jp-east","ca-west"]:
		plants.clear()
		var active:=Street.Block.new()
		for b in [active,grove]:
			b._rng.seed=hash([Vector2(160.,160.),district])
			for x in [173.,187.]:
				for z in [172.,188.]:Street.Block.Grove.green_space(b,Vector2(x,z),district)
			Street.Block.Grove.avenues(b,Vector2(160.,160.),[],district,15,true,null)
		check(active._rng.state==grove._rng.state,"Same lot variation on both sides of the fade")
		check(plants.size()==12 and active.solids.size()==plants.size(),"Two trees per vacant parcel plus pruned avenue trees")
		for i in plants.size():
			var pos:Vector2=plants[i][0]
			var size:Vector3=plants[i][1]
			check(active.solids[i].get_center().is_equal_approx(pos),"Distant trunk matches its street collider")
			var found:=false
			var peak:=0.
			for row in active._foliage:
				var t:Transform3D=row[0]
				if Vector2(t.origin.x,t.origin.z).distance_to(pos)>2.8:continue
				if Color(row[1])==plants[i][2]:found=true
				peak=maxf(peak,t.origin.y+t.basis.y.length()*.34)
			check(found,"Regional crown pigment occurs in the actual tree")
			check(absf(peak-size.y)<1.15,"Skyline tree height tracks the leader")
		active.free()

func verify_weather(b) -> void:
	var h=b.horizon
	var initial=h.material.get_shader_parameter("visibility_km")
	h.material.set_shader_parameter("visibility_km",.53)
	var safe:=true
	var saved:=0
	for basis in [Basis.from_scale(Vector3(1.2,1.,1.1)),Basis.IDENTITY]:
		b.align_district(Transform3D(basis,Vector3.ZERO))
		for page in h.tiles.values():
			var center:Vector3=basis*page.batch.custom_aabb.get_center()
			var limit:float=page.batch.visibility_range_end
			var source:PackedFloat32Array=page.source
			for i in range(0,source.size(),16):
				var p:Vector3=basis*Vector3(source[i+3],source[i+7],source[i+11])
				if p.distance_to(center)+575.>limit:safe=false
			var distance:=center.distance_to(Vector3(159.,1.65,159.))
			if basis==Basis.IDENTITY and distance>limit and distance<1270.:saved+=1
	h.material.set_shader_parameter("visibility_km",initial)
	h.update_range(Basis.IDENTITY)
	check(safe and saved>0,"Rain culling must spare every in-range tree and building")
	print("Rain removes ",saved," additional out-of-range pages before frustum culling")

func exercise(b) -> void:
	var h=b.horizon
	verify_crown(h)
	verify_planting()
	verify_weather(b)
	var count:=0
	var cubes:={}
	for block in b.batches.values():
		count+=block.cores.size()
		for n in block.get_children():
			if n is MultiMeshInstance3D and n.multimesh.mesh is BoxMesh:cubes[n.multimesh.mesh]=true
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		check(cubes.size()==1,"Forward+ street blocks should reuse a shared cube")
	else:
		check(cubes.size()>1,"GL street blocks should retain their original draw order")
	check(b.solid_buildings==count and count>=24 and b.stage.use_occlusion_culling,"Dense streets should use solid cores")
	check(b.batches[Vector2i(4,4)].cores.size()<4,"A home cannot become an occluder")
	var saved:=verify(h)
	check(saved>0,"Active blocks retained skyline instances")
	var start:=Time.get_ticks_usec()
	for x in 8:
		for y in 8:h.detail(Vector2i(x,y),true)
	h._upload()
	var us:=Time.get_ticks_usec()-start
	var removed:=verify(h)
	for kind in 2:
		var page=h.tiles.get(Vector3i(0,0,kind))
		if page:check(page.batch.visible==bool(kind),"Keep trees in the fade band and cull covered buildings")
	for x in 8:
		for y in 8:
			var k:=Vector2i(x,y)
			h.detail(k,false)
			if b.batches.has(k):h.detail(k,true)
	await process_frame
	check(verify(h)==saved,"Restored blocks did not return their skyline")
	# Reparenting temporarily removes all blocks. Coalesce those transitions.
	var parent:Node=b.district.get_parent()
	parent.remove_child(b.district)
	check(b.solid_buildings==0 and not b.stage.use_occlusion_culling,"Occlusion survived removal")
	parent.add_child(b.district)
	await process_frame
	check(verify(h)==saved and b.solid_buildings==count,"District reattachment changed coverage")
	for block in b.batches.values():block.free()
	b.batches.clear()
	await process_frame
	check(verify(h)==0 and b.solid_buildings==0 and not b.stage.use_occlusion_culling,"Unloaded district retained occluders or masks")
	print("Street horizon ",h.structures+h.groves," instances, ",saved," omitted while driving, ",removed," after full page, ",us," us update, ",count," solid cores")
