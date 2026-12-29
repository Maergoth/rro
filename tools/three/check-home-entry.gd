extends "review-home-stairs.gd"
## One surveyed address at its real pad height. Isolate the initial floor
## and the return without a second district, network or traffic in the trace.
const Hitches=preload("res://scripts/frame_hitches.gd")
var trace:Array[Dictionary]=[]
var render:=false
var at:=Vector2.ZERO
var data:Dictionary
var program_id:=0
var donor_id:=0
var plant_id:=0
var shared_panels:={}
var venue:District.Room
var draw_begin:=0
var draw_end:=0
var physics_begin:=0

func _initialize() -> void:
	fixture=OS.get_environment("RRO_ENTRY")
	data=JSON.parse_string(FileAccess.get_file_as_string(fixture))
	render=data.render
	if data.get("pacing"):
		physics_frame.connect(func():
			if not physics_begin:physics_begin=Time.get_ticks_usec())
	if render:
		RenderingServer.frame_pre_draw.connect(func():draw_begin=Time.get_ticks_usec())
		RenderingServer.frame_post_draw.connect(func():draw_end=Time.get_ticks_usec())
		root.unfocusable=true
		root.gui_disable_input=true
		root.position=Vector2i(-32000,-32000)
		if not root.unfocusable or root.position.x>-10000 or DisplayServer.get_name()=="headless":
			quit(1)
			return
	elif DisplayServer.get_name()!="headless":
		quit(1)
		return
	run.call_deferred()

func setup_address() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	Video.read_preferences(ConfigFile.new(),root)
	Video.reset_appearance()
	Video.preset("High")
	Video.values.merge({"ink":3,"rim":0,"scale":100,"dlss":0,"fsr":0,"frame_gen":false,"fps":240,"vsync":false},true)
	Video.apply_quality(root)
	if render:
		root.unfocusable=true
		root.gui_disable_input=true
		root.position=Vector2i(-32000,-32000)
	var surface:=Surface.new()
	root.add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.own_world_3d=true
	view.handle_input_locally=false
	surface.mount(view)
	if render:RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(),true)
	view.add_child(city)
	city.add_child(lens)
	lens.near=.035
	lens.far=1300.
	lens.current=true
	lot=data.lot
	lot.lateral=lot.get("lateral",false)
	at=Vector2(lot.centerX,lot.centerZ)
	city.region=lot.region
	city.houses=data.houses
	assert(not city.parcels.furnishing_art.snapshot_only)
	assert(city.parcels.furnishing_art.parts.has("joint") and city.parcels.furnishing_art.parts.has("pearl"))
	assert(not is_same(city.parcels.furnishing_art.parts,Tour.Furnishing.Geometry.shapes))
	city.ground=Pad.new()
	city.ground.h=lot.padCm*.01
	city.add_child(city.sun)
	city.daylight_setup()
	city.ground.lighting.install(city.paint,city.paint.duplicate(),city.daylight,city.sun)
	lens.environment=city.exterior
	city.ground.lighting.bind_camera(lens,Vehicle.renderer_for(lens).strokes)
	city.parcels.parcels[int(lot.lot)]=lot
	city.origins[Vector2i(floori(lot.x/160.),floori(lot.z/160.))]=[lot]
	city.gallery=city.ground.h
	assert(Engine.max_fps==240 and not Video.values.vsync)
	print(lot.address," fixed cap ",Engine.max_fps," preset High ",Hitches.sampling_stats(view))

# The cursor labels the first operation in a slice. Several inexpensive
# operations can run in the same slice. Pipeline counts can arrive later.
func phase() -> String:
	var stage:Dictionary=city.parcels.staging
	if not stage:return "survey"
	if stage.block._upload and stage.block._upload.task>=0:return "upload"
	if stage.block.parts:return str(stage.block.parts.front().get_method())
	if stage.get("catalogue"):return "catalogue"
	if not stage.remaining:return "publish"
	var key:String=stage.remaining.back()[0].id
	if not stage.rooms.has(key):return "room"
	var room:Tour=stage.rooms[key]
	if not room.partial:return "room"
	var v:=room.partial
	if not v.draft:return "plan"
	if not room.batch:return "imports"
	if room.batch.models.paths:
		assert(room.batch.models.foreground and room.batch.models.pending.size()<=1)
		if room.batch.models.shell_index<room.batch.models.shell_end:return "shell model"
	if v.prepared_room:
		return ["interior","lights","floor","shadows"][v.prepared_room.phase]
	if v.approach==v.Approach.SHELL:
		assert(v._surfaces.urgent and v._surfaces.reading.size()<=2)
		if v._surfaces.reading:return "surface"
		return "walls"
	if room.batch.bake and room.batch.bake.task>=0:return "bake"
	if room.cursor<v.draft.plan.objects.size():return v.draft.plan.objects[room.cursor].definitionId
	return "handoff"

func sample(visit:String,step:String,rolling:=false) -> void:
	assert(not render or (root.unfocusable and root.gui_disable_input and root.position.x<-10000 and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED))
	Hitches.stages.clear()
	Hitches.calls.clear()
	Hitches.owner_id=city.get_instance_id()
	var compiled:=Hitches._pipelines() if render else 0
	var drawn:=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW) if render else 0
	var start:=Time.get_ticks_usec()
	city.parcels.stream(city,at,rolling,true)
	var built:=Time.get_ticks_usec()
	city.ground.lighting.update(at)
	var lit:=Time.get_ticks_usec()
	city.tick(at,.004,lens)
	var ticked:=Time.get_ticks_usec()
	Hitches.owner_id=0
	physics_begin=0
	await process_frame
	var done:=Time.get_ticks_usec()
	var drawn_here:=render and ticked<=draw_begin and draw_begin<=draw_end and draw_end<=done
	trace.append({"visit":visit,"phase":step,"stream_us":built-start,"lighting_us":lit-built,"tick_us":ticked-lit,
		"frame_us":done-start,"stages":Hitches.stages.duplicate(),"pipelines":Hitches._pipelines()-compiled if render else 0,
		"before_draw_us":draw_begin-ticked if drawn_here else 0,"draw_us":draw_end-draw_begin if drawn_here else 0,
		"after_draw_us":done-draw_end if drawn_here else 0,
		"after_physics_us":done-physics_begin if physics_begin>ticked else 0,
		"draw_pipelines":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)-drawn if render else 0,
		"gpu_us":roundi(RenderingServer.viewport_get_measured_render_time_gpu(view.get_viewport_rid())*1000.) if render else 0})

func stats(visit:String,from:int) -> void:
	var samples:=trace.slice(from)
	var times:=[]
	var peaks:={}
	var compiled:=0
	var drawn:=0
	for row in samples:
		compiled+=row.pipelines
		drawn+=row.draw_pipelines
		times.append(row.stream_us)
		for key in ["stream_us","lighting_us","tick_us","frame_us","gpu_us"]:
			if not peaks.has(key) or row[key]>peaks[key][0]:peaks[key]=[row[key],row.phase]
	times.sort()
	print(visit," slices ",samples.size()," p95 us ",times[ceili(times.size()*.95)-1]," peaks ",peaks," pipelines ",compiled," draw ",drawn)
	if visit=="cold":
		var walk_us:=0
		var longest:=0
		var frames:={}
		for row in samples:
			if row.phase in ["drive","publish"]:
				print(row.phase," us ",row.frame_us," draw pipelines ",row.draw_pipelines)
			if row.phase=="drive":continue
			walk_us+=row.frame_us
			longest=maxi(longest,row.frame_us)
			frames[row.phase]=int(frames.get(row.phase,0))+1
		print("Walk-up incl. first interior frames us ",walk_us," max ",longest," slices ",frames)

func visit_home(visit:String,edited:=false) -> void:
	var begin:=trace.size()
	lens.position=District.world(at+Vector2.DOWN*lot.facing*10.,city.ground.h+District.EYE)
	lens.look_at(District.world(at,city.ground.h+1.5))
	await sample(visit,"drive",true)
	for i in 2000:
		await sample(visit,phase())
		if city.tours.has(lot.id) and not city.parcels.staging:break
	assert(city.tours.has(lot.id))
	var tour:Tour=city.tours[lot.id]
	var room:=tour.rooms[0]
	assert(room.placements.size()==room.draft.plan.objects.size())
	assert(room.library.templates.has("B004")==edited)
	assert(room.viewport_3d.world_3d==city.get_world_3d())
	assert(room.viewport_3d.msaa_3d==view.msaa_3d)
	var glass:=Tour.Room.Switches.diffuser()
	var rocker:=Tour.Room.Switches._pose(true)
	assert(glass.surface_get_format(0)==rocker.surface_get_format(0))
	assert(glass.surface_get_material(0).shader==rocker.surface_get_material(0).shader)
	assert(glass.surface_get_material(0).get_shader_parameter("diffuser_glow")==Color("ffe5ba"))
	assert(room.canopy.get_child_count()>1)
	for i in room.overhead.size():assert(room.canopy.get_child(i+1).mesh==glass)
	if venue:
		var paints=room.library.relief
		var dining=venue.library.relief
		assert(is_same(paints._shaders,dining._shaders))
		assert(paints._footprint!=dining._footprint and not is_same(paints._materials,dining._materials))
	var models=city.parcels.shell_models
	if venue and visit=="cold":
		var used:=Tour.Furnishing.Shells.construction(room,room.draft.plan)
		for panel:String in shared_panels:
			assert(used.has(panel) and models.templates[panel].get_instance_id()==shared_panels[panel])
		print("Shared ",shared_panels.size()," of ",used.size()," construction models from first venue")
	var key:String=room.ids["office-desk" if lot.get("tower",false) else "plants"]
	var file:String=room.library.base_path+room.library.index[key].file
	assert(models.fixtures.has(file) and models.fixtures.size()<=room.HomeArt.PREFABS.size())
	if plant_id and not lot.get("tower",false):assert(plant_id==models.fixtures[file].get_instance_id())
	assert(room.library.relief._maps.has("resin"))
	if not program_id:
		program_id=room.library.relief._shaders.furniture.get_instance_id()
		donor_id=models.fixtures[file].get_instance_id()
	assert(program_id==room.library.relief._shaders.furniture.get_instance_id())
	assert(donor_id==models.fixtures[file].get_instance_id())
	if edited:assert(not room.placements.has(data.houses.get(lot.get("homePlan","studio")).layout.objects.back().id))
	lens.position=District.world(tour.point(Vector2(4.9,6.1)),tour.base+District.EYE)
	lens.look_at(District.world(tour.point(Vector2(3.55,1.88)),tour.base+.66))
	city.gallery=tour.base
	for i in 8:await sample(visit,"inside")
	stats(visit,begin)
	if render:
		await RenderingServer.frame_post_draw
		var image:=view.get_texture().get_image()
		assert(image.get_size()==Vector2i(1600,900))
		var status:=image.save_png(fixture.get_base_dir().path_join(visit+".png"))
		assert(status==OK)
		# The image readback resumed inside frame_post_draw. Leave that
		# callback before sampling any more frames or walking the stairs.
		await process_frame

# Keep exactly the same open room and camera through three pacing
# intervals. No cap or timer changes reach the player or their settings.
func pacing_control() -> void:
	var prior:=Engine.max_fps
	var original:=lens.transform
	var flat:Tour=city.tours[lot.id]
	var times:={}
	for tag:String in ["capped","uncapped","restored"]:
		Engine.max_fps=0 if tag=="uncapped" else prior
		for i in 18:await process_frame
		assert(Engine.max_fps==(0 if tag=="uncapped" else prior))
		for i in 360:await sample(tag,"inside")
		assert(not city.parcels.staging and city.tours[lot.id]==flat and lens.transform==original)
		# Sample a short OS wait separately, outside the measured frames.
		# The uncapped control has the same timer probe as the capped runs.
		var delays:=[]
		for i in 24:
			var start:=Time.get_ticks_usec()
			OS.delay_usec(2000)
			delays.append(Time.get_ticks_usec()-start)
		times[tag]=delays
	Engine.max_fps=prior
	var file:=FileAccess.open(fixture.get_base_dir().path_join("timers.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(times))
	file.close()
	print("Pacing complete")

# Verify the CPU panel cache against the original mesh without a GPU
# readback in the timed fixture. Finished copies stay local to each room.
func check_panels() -> void:
	var room=city.tours[lot.id].rooms[0]
	var models=city.parcels.shell_models
	var count:=0
	for path:String in models.templates:
		var original:Node3D=models.templates[path].instantiate()
		for part:MeshInstance3D in original.find_children("*","MeshInstance3D",true,false):
			if not part.mesh.has_meta(&"rro_wall_arrays"):continue
			count+=1
			assert(Tour.Furnishing.Library.wall_arrays(part.mesh)==part.mesh.get_meta(&"rro_wall_arrays"))
			var a:Node3D=models.take(path)
			var b:Node3D=models.take(path)
			var key:=original.get_path_to(part)
			var left:Mesh=a.get_node(key).mesh
			var right:Mesh=b.get_node(key).mesh
			assert(left.has_meta(&"rro_wall_joined") and left!=right and left!=part.mesh)
			assert(left.surface_get_material(0)!=right.surface_get_material(0))
			assert(left.surface_get_arrays(0)==right.surface_get_arrays(0))
			a.free()
			b.free()
		original.free()
	assert(count>=3 and models.templates.size()<=models.LIMIT)
	assert(not room.library.prepared_geometry.is_valid())

func reversal() -> void:
	var core:District.Block=city.active[lot.id]
	stair=core.apartments_by_id[lot.id]
	var second:Tour=city.tours[lot.id+"/2"]
	var begin:=trace.size()
	var before:=at
	at=District.flat(flight(0.,.85,0.))
	city.gallery=city.ground.h+Tour.HEIGHT
	var path:Array[Vector2]=[]
	for q in [Vector2(-.78,.85),Vector2(-.78,stair.TURN+.62),Vector2(.78,stair.TURN+.62),Vector2(.78,.85),Vector2(0.,.85)]:
		path.append(District.flat(flight(q.x,q.y,0.)))
	var points:=[at]
	for p in path:
		var a:Vector2=points.back()
		var n:=ceili(a.distance_to(p)/.16)
		for j in n:points.append(a.lerp(p,float(j+1)/n))
	# Turn back in the middle of the second flight, then finish the climb.
	var cut:=floori(points.size()*.72)
	var back:=points.slice(0,cut)
	back.reverse()
	for target:Vector2 in points.slice(0,cut)+back+points:
		var p:=city.walk(at,target-at)
		assert(p.distance_to(target)<.003)
		at=p
		lens.position=District.world(at,city.gallery+District.EYE)
		await sample("reverse",phase())
		assert(city.active[lot.id]==core and core.apartments_by_id[lot.id]==stair)
		assert(city.tours[lot.id+"/2"]==second)
	assert(absf(city.gallery-city.ground.h-2.*Tour.HEIGHT)<.01)
	for i in 300:
		if not city.parcels.staging and city.tours.has(lot.id+"/3"):break
		await sample("reverse",phase())
	assert(city.tours.has(lot.id+"/3") and city.tours.size()==3)
	stats("reverse",begin)
	at=before

# Change just one live library through all surface settings. A cache hit
# must not lose its neighbour's uniforms, contacts or existing materials.
func check_variants() -> void:
	var a:Tour=city.tours[lot.id]
	var b:Tour=city.tours[lot.id+"/2"]
	var first=a.rooms[0].library.relief
	var second=b.rooms[0].library.relief
	var quality:int=first.level
	var original:Shader=first._shaders[true]
	assert(original==second._shaders[true] and first._footprint!=second._footprint)
	var key:String=a.rooms[0].ids["office-desk"]
	var left:Node3D=a.rooms[0].library.instantiate(key)
	var right:Node3D=b.rooms[0].library.instantiate(key)
	var one:Mesh=left.find_children("*","MeshInstance3D",true,false)[0].mesh
	var two:Mesh=right.find_children("*","MeshInstance3D",true,false)[0].mesh
	assert(one!=two and one.surface_get_material(0)!=two.surface_get_material(0))
	left.free()
	right.free()
	for level in [0,1,2,3,quality]:
		first.refresh(level)
		assert(second._shaders[true]==original and second.level==quality)
		if level>0:
			assert(first._shaders[true].code.contains("#define USE_NORMALS")==(level>=2))
			assert(first._shaders[true].code.contains("#define USE_PARALLAX")==(level>=3))
		else:assert(first._shaders.boards.code.contains("#define FLAT_BOARDS"))
	assert(first._shaders[true]==original and city.parcels.shell_models.programs.size()==4)

# Isolate a cancelled first lookup and a direct Library arriving during
# a second import. Leave the catalogue as it was for any later checks.
func check_catalogue() -> void:
	var library=Tour.Furnishing.Library
	var path:String=library.ROOT
	var saved:Dictionary=library.catalogues[path]
	library.catalogues.erase(path)
	var block:=Node.new()
	root.add_child(block)
	var abandoned=Tour.Furnishing.Catalogue.start(block)
	block.free()
	assert(abandoned.task<0)
	for i in 180:
		if not Tour.Furnishing.Retirement.tasks:break
		await process_frame
	assert(not Tour.Furnishing.Retirement.tasks and not library.catalogues.has(path))
	block=Node.new()
	root.add_child(block)
	var racing=Tour.Furnishing.Catalogue.start(block)
	var direct=library.new()
	while not racing.ready(block):await process_frame
	assert(is_same(library.catalogues[path],direct.data))
	assert(Tour.Furnishing.Catalogue.start(block)==null)
	library.catalogues[path]=saved
	block.free()

# The interior control starts beyond camera range. The frontage control
# mounts the real facade and room at the initial restaurant's mapped door.
# Neither control runs guests, traffic or other homes.
func first_venue() -> void:
	var start:=Time.get_ticks_usec()
	var compiled:=Hitches._pipelines() if render else 0
	var plan:Dictionary={}
	var shell:District.Block
	if data.get("approach"):
		plan=preload("res://scripts/city_venue.gd").plan(data.approach.merged({"room":data.restaurant}))
		shell=city.make_block(city.ground.h,"restaurant",plan.restaurant_frame)
		shell.facade(plan.restaurant,city.region)
		shell._bake(shell)
		city.ground.register_block(shell)
		shell.shops[plan.restaurant.id].reveal(true)
	venue=city.prepare_restaurant(data.restaurant,false)
	var path:String=venue.library.base_path+venue.library.index[venue.ids.plants].file
	assert(not venue.library.prepared_geometry.is_valid())
	assert(city.parcels.shell_models.fixtures.has(path))
	plant_id=city.parcels.shell_models.fixtures[path].get_instance_id()
	for key:String in city.parcels.shell_models.templates:
		shared_panels[key]=city.parcels.shell_models.templates[key].get_instance_id()
	assert(shared_panels.size()>=2)
	venue.renderer.hide()
	if shell:venue.room.transform=shell.transform*shell.shops[plan.restaurant.id].placement
	else:venue.room.position=District.world(at+Vector2.RIGHT*1900.,city.ground.h)
	venue.lens.environment.sky=city.exterior.sky
	venue.lens.environment.background_mode=Environment.BG_SKY
	var previous:=venue.viewport_3d.world_3d
	if previous!=city.get_world_3d():venue.viewport_3d.world_3d=city.get_world_3d()
	if shell:
		lens.position=District.world(plan.door+plan.front*18.,city.ground.h+District.EYE)
		lens.look_at(District.world(plan.door,city.ground.h+1.2))
	else:
		var layout:Dictionary=data.restaurant.layout
		lens.position=venue.room.position+Vector3(layout.width*.25,District.EYE,layout.height*.43)
		lens.look_at(venue.room.position+Vector3(layout.width*.25,1.,layout.height*.15))
	var target:=SubViewport.new()
	target.own_world_3d=true
	target.gui_disable_input=true
	target.size=Vector2i(64,64)
	target.msaa_3d=view.msaa_3d
	target.render_target_update_mode=SubViewport.UPDATE_ONCE
	root.add_child(target)
	var preview:=Camera3D.new()
	target.add_child(preview)
	city.parcels.prime_home(city,preview,venue)
	assert(city.parcels.furnishing_art.meshes.has("nightstand"))
	var built:=Time.get_ticks_usec()
	for i in 12:await process_frame
	target.free()
	print(data.restaurant.restaurant.name," first venue us ",built-start," with first 12 frames ",Time.get_ticks_usec()-start,
		" pipelines ",Hitches._pipelines()-compiled if render else 0)

func check_early_cancel() -> void:
	var apartment:bool=lot.get("tower",false)
	var stock:Dictionary=data.houses["studio" if apartment else "cottage"]
	var place:Dictionary=city.parcels.make_place(city,lot,stock,int(apartment),true)
	for steps in [1,2,3]:
		var stage:=city.make_block(city.ground.h,lot.id)
		var tour:=Tour.new()
		tour.begin(stage,place,stock)
		assert(not tour.advance(city,stage,1))
		assert(tour.partial and not tour.partial.draft)
		if steps>1:
			assert(not tour.advance(city,stage,1))
			assert(tour.partial.draft and not tour.batch)
		if steps>2:
			# Force the final interrupted room to miss the warm cache.
			# Its pending jobs must outlive the scene without retaining it.
			tour.partial.art.meshes.clear()
			city.parcels.shell_models.fixtures.clear()
			city.parcels.shell_models.templates.clear()
			assert(not tour.advance(city,stage,1))
			assert(tour.batch.bake and tour.batch.models.pending.size()==1)
			assert(tour.batch.models.shell_end>0 and tour.batch.models.shell_end<=Tour.Furnishing.Shells.LIMIT)
			assert(tour.batch.models.foreground)
		var pending:=tour.batch
		var pages:=tour.partial._surfaces
		var view_ref:WeakRef=weakref(tour.partial)
		var fittings:WeakRef=weakref(tour.partial.furnishings)
		tour.close_batch()
		city.buildings.erase(stage)
		stage.free()
		assert(not tour.partial and not view_ref.get_ref() and not fittings.get_ref())
		assert(not pages.reading and not pages.waiting)
		if pending:
			assert(not pending.bake and not pending.models.pending and not pending.models.foreground)
			assert(Tour.Furnishing.Retirement.tasks.size()<=8)

func run() -> void:
	setup_address()
	await process_frame
	if render:
		print("Window guard ",[root.unfocusable,root.gui_disable_input,root.position,Input.mouse_mode])
		if not root.unfocusable or not root.gui_disable_input or root.position.x>-10000 or Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
			quit(1)
			return
	if data.has("restaurant"):await first_venue()
	await visit_home("cold")
	if not render:check_panels()
	if data.get("pacing"):await pacing_control()
	if lot.get("tower",false):await reversal()
	city.gallery=city.ground.h
	city.parcels.stream(city,at+Vector2.RIGHT*64.)
	assert(not city.tours.has(lot.id))
	await process_frame
	await visit_home("return")
	var home:Dictionary=data.houses.get(lot.get("homePlan","studio")).duplicate(true)
	home.merge({"lot":lot.lot,"siteId":lot.id,"apartmentFloor":int(lot.get("tower",false)),"accessible":true,"ownerId":"test","version":2})
	home.layout.cells[0].surfaceId="slate-tile"
	home.layout.objects.pop_back()
	city.sync_homes([home])
	assert(not city.tours.has(lot.id))
	await process_frame
	await visit_home("edited",true)
	var log:=FileAccess.open(fixture.get_base_dir().path_join("slices.json"),FileAccess.WRITE)
	log.store_string(JSON.stringify(trace))
	log.close()
	if not render:
		if lot.get("tower",false):check_variants()
		check_early_cancel()
	var released:WeakRef=weakref(city.parcels.shell_models)
	city.free()
	await process_frame
	assert(not released.get_ref())
	if not render:await check_catalogue()
	print("Entry passed ",lot.address)
	quit()
