extends "check-home-builder.gd"
## Headless quality checks. Provide an output directory after -- in a
## permitted graphical run to review the closest fixtures in room lighting.
const SHOWCASE:=[
	["glacier-counter","pantry-fridge","glacier-facet"],
	["orchard-trestle","royale-banquet","sakura-kotatsu"],
	["glacier-bed","easel-tv","solstice-round","glacier-weave"]
]

func run() -> void:
	root.unfocusable=true
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var builder:=Offline.new()
	root.add_child(builder)
	var data:=fixture("estate")
	var layout:Dictionary=data.home.layout
	layout.walls=layout.walls.filter(func(w):return (w.edge=="north" and w.y==0) or (w.edge=="south" and w.y==layout.height-1) or (w.edge=="east" and w.x==layout.width-1) or (w.edge=="west" and w.x==0))
	layout.objects=[]
	for row in SHOWCASE.size():
		for col in SHOWCASE[row].size():
			var id:String=SHOWCASE[row][col]
			layout.objects.append({"id":id,"definitionId":id,"rotation":0,"x":2+col*5,"y":1+row*5})
	builder.setup(self,data,false)
	builder.set_process(false)
	builder.hud.hide()
	var view:=builder.view
	var surfaces=view.library.relief
	var material:ShaderMaterial=view.art.paint
	check(view.spiral.material_override==material,"Stairs should share furniture finishes")
	var stair_tags:PackedVector2Array=view.spiral.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	check(stair_tags.has(Vector2(1,0)) and stair_tags.has(Vector2(2,0)),"Oak and metal on stairs")
	var previous:int=surfaces.level
	for level in [0,1,3]:
		surfaces.refresh(level)
		view.art.refresh_surfaces(surfaces)
		check(material.get_shader_parameter("quality")==level,"Quality change did not reach placed furniture")
		for key in ["timber","woven","glazed","steel","honed"]:
			var page:=material.get_shader_parameter(key) as Texture2D
			check((page!=null)==(level>0),"Unexpected detail map at quality %d for %s"%[level,key])
			if page:check(page.get_width()>=384 and page.get_height()>=384,"Low-resolution page "+key)
	await process_frame
	for record in layout.objects:
		var item:=view.furnishings.get_node(record.id) as MeshInstance3D
		var mesh:=item.mesh as ArrayMesh
		check(mesh.get_surface_count()==1 and mesh.surface_get_material(0)==material,"Shared finish on "+record.id)
		var arrays:=mesh.surface_get_arrays(0)
		var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
		check(uv.size()==mesh.surface_get_array_len(0),"Missing finish IDs on "+record.id)
		if record.id=="glacier-facet":
			check(uv.has(Vector2(5,0)) and uv.has(Vector2(2,1)),"Glacier inlay and steel braces")
			var box:=mesh.get_aabb()
			check(box.size.x<=1. and box.size.z<=1. and box.end.y<.752,"Glacier preserves tile and table clearance")
		for tag in uv:
			if tag.x<0 or tag.x>5 or tag.x!=floorf(tag.x):
				check(false,"Invalid finish on "+record.id)
				break
		if output.is_empty() or DisplayServer.get_name()=="headless":continue
		var centre:=item.global_transform*item.get_aabb().get_center()
		var size:=item.get_aabb().size
		var offset:=Vector3(.371,1.51,.793) if size.y<.05 else Vector3(.386,.42,.73)*maxf(1.36,maxf(size.x,size.y))
		if record.id=="glacier-bed":offset=Vector3(.23,.65,2.85)
		elif size.y>1.2:offset=Vector3(.35,.22,.98)*size.y
		view.lens.look_at_from_position(centre+offset,centre)
		await shot(record.id)
	view.furnishings.hide()
	for key in view.parlor_art.SIZES:
		var model:=view.place_furniture(view.room,key,Vector3(4.,0.,3.),{}) as MeshInstance3D
		var cabinet:=model.mesh.surface_get_material(0) as ShaderMaterial
		check(cabinet and cabinet.shader==material.shader,"Cabinet finish on "+key)
		var tags:PackedVector2Array=model.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		check(tags.has(Vector2(2,0)) and (key=="pinball" or tags.has(Vector2(3,0))),"Metal and felt on "+key)
		if not output.is_empty() and DisplayServer.get_name()!="headless":
			var centre:=model.global_transform*model.get_aabb().get_center()
			var offset:=Vector3(1.03,1.44,1.65) if key=="pool-table" else Vector3(.47,.44,2.)
			view.lens.look_at_from_position(centre+offset,centre)
			await shot(key)
		model.free()
	surfaces.refresh(previous)
	view.art.refresh_surfaces(surfaces)
	view.parlor_art.refresh_surfaces(surfaces)
	builder.free()
	await process_frame
	print("Home finish checks ",errors)
	quit(int(not errors.is_empty()))
