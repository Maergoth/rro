extends SceneTree
## Run with --headless for catalog coverage. A rendering driver also writes
## the actual cached game meshes to run/models/served-menu.png.
const Art=preload("res://scripts/carried_tray.gd")
const Cup=preload("res://scripts/table_glass.gd")
var art:=Art.new()
var seen:={}
var errors:=[]
var largest:=0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://../../packages/game-data/menu/catalog.json"))
	var start:=Time.get_ticks_msec()
	for item in catalog.items:
		# No sides here. They must never be the only difference between mains.
		var raw:Dictionary={"slot":item.base,"id":item.id,"course":item.kind,"side":""}
		if item.kind=="side":raw={"slot":"","id":"","side":item.id}
		var mesh:ArrayMesh=art._glass(item.id) if item.kind=="drink" else art.serving(raw)
		if mesh.get_surface_count()!=1:errors.append("Draw count "+item.id)
		var bounds:=mesh.get_aabb()
		if bounds.size.y<.036 or bounds.size.x>.345 or bounds.size.z>.345:errors.append("Bounds "+item.id+" "+str(bounds))
		var data:=mesh.surface_get_arrays(0)
		var signature:=hash([data[Mesh.ARRAY_VERTEX],data[Mesh.ARRAY_COLOR]])
		if seen.has(signature):errors.append(item.id+" matches "+seen[signature])
		seen[signature]=item.id
		largest=maxi(largest,data[Mesh.ARRAY_INDEX].size()/3)
		if item.kind=="drink":
			if mesh!=art._glass(item.id):errors.append("Uncached glass "+item.id)
			if mesh.get_aabb().size.y<.05:errors.append("Empty drink "+item.id)
		elif mesh!=art.serving({"meals":[null,raw]},1):errors.append("Pass mismatch "+item.id)
	print(catalog.items.size()," dishes and drinks, ",seen.size()," unique meshes, max ",largest," triangles, ",Time.get_ticks_msec()-start," ms total")
	if art.meshes.size()>128:errors.append("Mesh cache limit")
	var potato:={"id":"filet","slot":"special","temperature":"medium-rare","side":"baked-potato","sideModifiers":["chives","cheddar"],"modifiers":["garlic-butter"]}
	if art.serving(potato)!=art.serving({"servingDetails":potato}):errors.append("Tray and seat recipes disagree")
	if art.serving(potato)==art.serving({"slot":"special","id":"filet","side":"baked-potato"}):errors.append("Lost toppings")
	var cup:=Cup.new()
	var glass:={"servedAt":1000,"emptyAt":61000,"temperature":"cold","modifiers":["lime-wedge"]}
	var progress:={}
	for i in 61:
		cup.fill_with("cola",glass,1000+i*1000,art)
		progress[cup.mesh]=true
	if progress.size()!=7 or cup.level!=0:errors.append("Sip progress")
	cup.fill_with("cola",{"servedAt":61000,"emptyAt":121000},61000,art)
	if cup.level!=6:errors.append("Refill failed")
	cup.free()
	for issue in errors:push_error(issue)
	if errors:
		quit(1)
		return
	if DisplayServer.get_name()!="headless":await render()
	quit()

func text_on(layer:CanvasLayer,s:String,pos:Vector2,size:Vector2,pixels:int,colour:String,display:=false) -> void:
	var label:=Label.new()
	layer.add_child(label)
	label.position=pos
	label.size=size
	label.text=s
	label.add_theme_font_override("font",load("res://assets/atlas/Fraunces.ttf" if display else "res://assets/atlas/DMSans.ttf"))
	label.add_theme_font_size_override("font_size",pixels)
	label.add_theme_color_override("font_color",Color(colour))
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER

func model(world:SubViewport,mesh:Mesh,at:Vector3,angle:float) -> void:
	var m:=MeshInstance3D.new()
	m.mesh=mesh
	m.position=at
	m.rotation.y=angle
	world.add_child(m)

func contact(width:float) -> PlaneMesh:
	var gradient:=Gradient.new()
	gradient.offsets=PackedFloat32Array([0.,.62,.79,1.])
	gradient.colors=PackedColorArray([Color("1537347a"),Color("15373468"),Color("15373432"),Color("15373400")])
	var shadow:=GradientTexture2D.new()
	shadow.gradient=gradient
	shadow.fill=GradientTexture2D.FILL_RADIAL
	shadow.fill_from=Vector2(.5,.5)
	shadow.fill_to=Vector2(1.,.5)
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture=shadow
	var shape:=PlaneMesh.new()
	shape.size=Vector2.ONE*width
	shape.material=mat
	return shape

func render() -> void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var samples:=[
		["Herb butter filet","filet","baked-potato",["garlic-butter"],["cheddar","chives"],"red-wine",[]],
		["Salmon & asparagus","salmon","asparagus",[],[],"lemonade",[]],
		["Open cheeseburger","house","fries",["cheddar","pickle","no-tomato"],[],"cola",["cherry"]],
		["Shrimp skewers","shrimp","pilaf",[],[],"island",["mint"]],
		["Berry pancakes","pancakes","fruit",["berries","maple-syrup"],[],"coffee",[]],
		["Barbecue chicken","chicken-quarters","corn",[],[],"lager",[]],
		["Greek salad","greek","",["side-ranch"],[],"pink-lemonade",["lemon-wedge"]],
		["Lobster tail","lobster-tail","potatoes",["lemon-wedge"],[],"white-wine",[]],
		["Steak & eggs","steak-eggs","hash-browns",[],[],"orange-juice",[]],
		["Caprese","caprese","",[],[],"ginger-mule",["mint"]],
		["Chocolate sundae","sundae","",["fudge","whipped-cream","cherry"],[],"espresso",[]],
		["Carrot cake","carrot-cake","",[],[],"berry-shake",["whipped-cream","sprinkles"]]
	]
	var world:=SubViewport.new()
	world.size=Vector2i(1800,1150)
	world.world_3d=World3D.new()
	world.msaa_3d=Viewport.MSAA_4X
	world.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(world)
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("eeeee6")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("fff9ef")
	env.ambient_light_energy=.435
	world.world_3d.environment=env
	var sun:=DirectionalLight3D.new()
	world.add_child(sun)
	sun.rotation_degrees=Vector3(-47,-125,0)
	sun.light_energy=.48
	var camera:=Camera3D.new()
	world.add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect=Camera3D.KEEP_WIDTH
	camera.size=2.26
	camera.position=Vector3(0,2.,1.65)
	camera.look_at(Vector3.ZERO)
	camera.current=true
	var floor_mesh:=BoxMesh.new()
	floor_mesh.size=Vector3(4,.02,3)
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("deede3")
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	floor_mesh.material=mat
	model(world,floor_mesh,Vector3.DOWN*.01,0.)
	var dinner_shadow:=contact(.364)
	var cup_shadow:=contact(.124)
	var words:=CanvasLayer.new()
	world.add_child(words)
	var banner:=ColorRect.new()
	words.add_child(banner)
	banner.size=Vector2(1800,112)
	banner.color=Color("123849")
	text_on(words,"At the table",Vector2(30,0),Vector2(302,112),46,"fff5df",true)
	text_on(words,"RUSH & REVENUE ONLINE      /      MENU PREVIEW",Vector2(1130,0),Vector2(616,112),22,"93e4cd")
	for i in samples.size():
		var row:Array=samples[i]
		var x:float=(i%4+.5)*450.
		var y:=float(i/4)*337.+267.
		var pos:=Vector3((x-900)*2.26/1800.,0,(y-575)*2.26/1800./camera.basis.z.y)
		var plate:=art.serving({"slot":row[1],"id":row[1],"side":row[2],"modifiers":row[3],"sideModifiers":row[4]})
		model(world,dinner_shadow,pos+Vector3(-.047,.001,.008),0.)
		model(world,cup_shadow,pos+Vector3(.152,.001,-.009),0.)
		model(world,plate,pos+Vector3(-.051,0,0.),.29 if i%2 else -.25)
		model(world,art._glass(row[5],row[6]),pos+Vector3(.148,0.,-.013),.2)
		text_on(words,row[0],Vector2(x-218,y+104),Vector2(436,54),29,"174d4f",true)
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw
	var path:=ProjectSettings.globalize_path("res://../../run/models/served-menu.png").simplify_path()
	assert(world.get_texture().get_image().save_png(path)==OK)
	print(path)
	for piece in world.get_children():
		if piece is MeshInstance3D and piece.mesh!=floor_mesh:piece.queue_free()
	for word in words.get_children():
		if word!=banner:word.queue_free()
	world.size=Vector2i(1800,605)
	camera.size=1.18
	camera.position=Vector3(0,.9,2.)
	camera.look_at(Vector3.ZERO)
	text_on(words,"At the table",Vector2(30,0),Vector2(302,112),46,"fff5df",true)
	text_on(words,"RUSH & REVENUE ONLINE      /      DRINK SERVICE",Vector2(1130,0),Vector2(616,112),22,"93e4cd")
	var captions:=["Served","First sips","Half full","Last sips","Empty","Refilled"]
	for i in captions.size():
		var x:=300.*(i+.5)
		var at:=Vector3((x-900)*camera.size/1800.,0,.132)
		var glass:=Cup.new()
		world.add_child(glass)
		glass.position=at
		glass.fill_with("cola",{"servedAt":61000 if i==5 else 1000,"emptyAt":121000 if i==5 else 61000,"temperature":"cold"},int([1000,11000,31000,51000,61000,62000][i]),art)
		model(world,cup_shadow,at+Vector3(.004,.001,.005),0.)
		text_on(words,captions[i],Vector2(x-148.,509),Vector2(296,64),32,"174d4f",true)
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	path=path.get_base_dir().path_join("drink-levels.png")
	assert(world.get_texture().get_image().save_png(path)==OK)
	print(path)
