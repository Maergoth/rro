extends SceneTree
## Run with --path apps/client-godot --script ../../tools/three/check-prints.gd.
## --headless checks the geometry and cached artwork, and saves a contact
## sheet. A real renderer also saves two proof images of the original pair.

const Art=preload("res://scripts/room_interiors.gd")
var art:=Art.new()
var lens:=Camera3D.new()
var panels:Array[MeshInstance3D]=[]

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	art.high=Node3D.new()
	root.add_child(art.high)
	root.add_child(lens)
	lens.position=Vector3(0,0,2.65)
	lens.fov=35
	lens.current=true
	var light:=DirectionalLight3D.new()
	root.add_child(light)
	light.rotation_degrees=Vector3(-22,30,0)
	var duplicate:=Art.new()
	duplicate.high=Node3D.new()
	root.add_child(duplicate.high)
	var order:=art._print_order({"restaurantId":"rr-harbor-light"})
	assert(order==duplicate._print_order({"restaurantId":"rr-harbor-light"}))
	assert(order.slice(0,3)!=art._print_order({"restaurantId":"rr-cascade"}).slice(0,3))
	order.sort()
	assert(order==range(Art.PRINTS.size()))
	var sheet:=Image.create(4*424+16,ceili(Art.PRINTS.size()/4.)*296+16,false,Image.FORMAT_RGBA8)
	sheet.fill(Color("152b34"))
	var unique:={}
	for i in Art.PRINTS.size():
		var name:String=Art.PRINTS[i]
		art._print(Vector3((i-.5)*1.31,0,0),0.,i)
		duplicate._print(Vector3.ZERO,0.,i)
		duplicate._print(Vector3.ZERO,0.,i)
		var frame:=art.high.get_child(i) as MeshInstance3D
		var picture:=frame.get_child(0) as MeshInstance3D
		assert(frame.get_child_count()==1 and frame.mesh.get_faces().size()==180)
		assert(frame.mesh.get_aabb().end.z<picture.position.z and picture.position.z<.057)
		assert(picture.mesh is QuadMesh and picture.mesh.get_faces().size()==6)
		assert(picture.mesh.get_surface_count()==1 and picture.mesh.size.is_equal_approx(Vector2(1.,.68)))
		assert(duplicate.high.get_child(i*2).get_child(0).mesh==duplicate.high.get_child(i*2+1).get_child(0).mesh)
		var material:=picture.mesh.material as StandardMaterial3D
		assert(material.shading_mode==BaseMaterial3D.SHADING_MODE_PER_PIXEL)
		assert(material.albedo_texture==duplicate.meshes[name].material.albedo_texture)
		assert(not unique.has(material.albedo_texture))
		unique[material.albedo_texture]=true
		var image:=material.albedo_texture.get_image()
		assert(image.has_mipmaps() and image.get_size()==Vector2i(1200,816))
		if image.is_compressed():assert(image.decompress()==OK)
		image.convert(Image.FORMAT_RGBA8)
		assert(image.get_pixel(15,15)!=image.get_pixel(600,400))
		image.resize(400,272,Image.INTERPOLATE_LANCZOS)
		var at:=Vector2i(i%4*424+20,floori(i/4.)*296+20)
		sheet.fill_rect(Rect2i(at-Vector2i(4,4),Vector2i(408,280)),Color("fbefdb"))
		sheet.blit_rect(image,Rect2i(0,0,400,272),at)
		panels.append(picture)
		print(name,"  ·  4 vertices, 2 triangles, 1 print surface + 1 frame surface")
	duplicate.high.free()
	var folder:=ProjectSettings.globalize_path("res://../../run/models")
	DirAccess.make_dir_recursive_absolute(folder)
	assert(sheet.save_png(folder.path_join("prints-gallery.png"))==OK)
	check_walls()
	if DisplayServer.get_name()!="headless":
		await shot("front")
		for i in 2:art.high.get_child(i).rotation_degrees.y=52 if i==0 else -52
		await shot("oblique")
	print("Shared painting textures, mipmaps, flat artwork and walnut frame depth verified.")
	quit()

func check_walls() -> void:
	var hall:=Art.new()
	hall.high=Node3D.new()
	var cells:={}
	var layout:={"restaurantId":"rr-harbor-light","width":40,"height":28,"walls":[]}
	for x in 40:
		for y in [0,27]:
			cells[Vector2i(x,y)]="dining"
			layout.walls.append({"x":x,"y":y,"edge":"north" if y==0 else "south","openingType":"solid"})
	hall._walls(layout,cells)
	var prints:=[]
	for frame in hall.high.get_children():
		if frame.mesh==hall.meshes.WalnutFrame:
			var texture:Texture2D=frame.get_child(0).mesh.material.albedo_texture
			assert(not prints.has(texture))
			prints.append(texture)
	assert(prints.size()==5 and hall.hour_hands.size()==1)
	hall.high.free()

func shot(key:String) -> void:
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://../../run/models")
	DirAccess.make_dir_recursive_absolute(folder)
	var image:=root.get_texture().get_image()
	assert(image.save_png(folder.path_join("prints-"+key+".png"))==OK)
	# Sample each sky through its projected top-left corner. This also
	# catches reversed winding and mirrored UVs at the oblique angle.
	for i in 2:
		var pixel:=lens.unproject_position(panels[i].to_global(Vector3(-.44,.29,0)))
		var at:=Vector2i(pixel*Vector2(image.get_size())/root.get_visible_rect().size)
		var tint:=image.get_pixelv(at)
		assert(tint.r>tint.b+.22 if i==0 else tint.g>tint.r+.06)
