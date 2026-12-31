extends RefCounted
## An estate can span many pages, and one page can contain several homes.
## Keep reflectors per building so a streamed neighbour never erases a
## finished roof or leaves a shadow on the garden after it unloads.
const StreetSun=preload("res://scripts/street_sun.gd")
const Radiance=StreetSun.Radiance
const Lamps=preload("res://scripts/city_lanterns.gd")
const Weather=StreetSun.Weather
const Video=StreetSun.Video
var light:=StreetSun.new()
var surfaces:Array[ShaderMaterial]=[]
var levels:Image
var heights:ImageTexture
var lamps:ImageTexture
var cookie:=Lamps.stamp()
var posts:={}
var lamp_revision:=0
var painted:=0
var lamp_center:=Vector2.ZERO
var sources:={}
var pending:={}
var focus:=Vector2i(99999,99999)
var last_sun:=Vector3.INF
var last_water:=-1.
var last_weather:=Vector3.INF
var camera:Camera3D
var strokes:ShaderMaterial

func install(paint:ShaderMaterial,ground:ShaderMaterial,daylight:Weather,sun:DirectionalLight3D) -> void:
	light.key=sun
	light.weather=daylight
	light.prepare_key()
	# Forward+ honours the layer mask on the shared directional map. Give
	# the patio's standard materials a warm beam on that same pass. GL
	# needs the black key so it cannot light an enclosed room through a roof.
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		sun.light_color=Color("fff0d4")
	light.field.setup()
	levels=Image.create(Radiance.SIZE,Radiance.SIZE,false,Image.FORMAT_RF)
	levels.fill(Color.BLACK)
	heights=ImageTexture.create_from_image(levels)
	lamps=ImageTexture.create_from_image(Lamps.paint(cookie,Vector2.ZERO,[]))
	ground.set_shader_parameter("kerb_lamps",lamps)
	surfaces=[paint,ground]
	for surface in surfaces:
		surface.set_shader_parameter("district_sun",true)
		surface.set_shader_parameter("atlas_lighting",true)
		surface.set_shader_parameter("atlas_levels",heights)
		surface.set_shader_parameter("bounce_field",light.field.texture)
	sync_sun()

func bind_camera(lens:Camera3D,ink:ShaderMaterial) -> void:
	if camera==lens and strokes==ink:return
	camera=lens
	strokes=ink
	sync_sun()

func aim_contacts() -> void:
	if is_instance_valid(camera):light.aim_contacts(camera,strokes)

func sync_sun() -> void:
	var sky:=light.weather
	last_water=sky.standing_water
	last_weather=Vector3(sky.daylight,sky.cloud,sky.rain)
	last_sun=sky.sun
	light.sample_key()
	for surface in surfaces:light.set_weather(surface)
	if is_instance_valid(camera):
		light.rain_reflections(camera.environment)
		aim_contacts()

func register(block:Node3D) -> void:
	var id:=block.get_instance_id()
	var covered:={}
	if "lamp_points" in block and block.lamp_points:
		posts[id]=PackedVector2Array(block.lamp_points)
		lamp_revision+=1
	for row in Radiance.take_reflectors(block,block.transform):
		var box:AABB=row[1]
		var first:=Vector2i((Vector2(box.position.x,box.position.z)/Radiance.SPAN).floor())
		var last:=Vector2i((Vector2(box.end.x,box.end.z)/Radiance.SPAN).floor())
		for z in range(first.y,last.y+1):
			for x in range(first.x,last.x+1):
				var key:=Vector2i(x,z)
				if not sources.has(key):sources[key]={}
				if not sources[key].has(id):sources[key][id]=[]
				sources[key][id].append(row)
				covered[key]=true
				pending[key]=true
	if covered or posts.has(id):block.tree_exiting.connect(unregister.bind(id,covered.keys()),CONNECT_ONE_SHOT)

func unregister(id:int,keys:Array) -> void:
	if posts.erase(id):lamp_revision+=1
	for key in keys:
		sources[key].erase(id)
		if sources[key].is_empty():sources.erase(key)
		pending[key]=true

# Only immutable reflector groups and raw pixel buffers cross to the worker.
# A full square covers each wrapping texture slot exactly once. Empty slots
# evict stale pages as part of the same transaction as newly painted roofs.
class Repaint:
	var task:=-1
	var center:Vector2i
	var groups:={}
	var raster:=Radiance.new()
	var heights:Image
	var color_bytes:PackedByteArray
	var height_bytes:PackedByteArray
	var posts:Array
	var revision:int
	var origin:Vector2
	var cookie:Image
	var pools:Image

	func run() -> void:
		if cookie:pools=Lamps.paint(cookie,origin,posts)
		if not groups:return
		raster.map=Image.create_from_data(Radiance.SIZE,Radiance.SIZE,true,Image.FORMAT_RGBA8,color_bytes)
		heights=Image.create_from_data(Radiance.SIZE,Radiance.SIZE,false,Image.FORMAT_RF,height_bytes)
		for key:Vector2i in groups:
			if not groups[key]:
				var offset:=Radiance.offset(key)
				raster.pages.erase(offset)
				var page:=Rect2i(offset,Vector2i.ONE*Radiance.PAGE)
				raster.map.fill_rect(page,Radiance.EMPTY)
				heights.fill_rect(page,Color.BLACK)
				continue
			var rows:=[]
			for group in groups[key]:rows.append_array(group)
			raster.paint_page(key,rows,heights)
		raster.map.generate_mipmaps()

const Retirement=preload("res://scripts/worker_retirement.gd")
var batch:Repaint

func cancel_jobs() -> void:
	if not batch:return
	for key in batch.groups:pending[key]=true
	Retirement.submit(batch,batch.task)
	batch=null

func publish() -> void:
	var field:Radiance=light.field
	if batch.groups:
		field.map=batch.raster.map
		field.pages=batch.raster.pages
		field.texture.update(field.map)
		levels=batch.heights
		heights.update(levels)
	if batch.pools:
		lamps.update(batch.pools)
		surfaces[1].set_shader_parameter("kerb_origin",batch.origin)
		painted=batch.revision
		lamp_center=batch.origin+Vector2.ONE*Lamps.HALF
	field.last_upload=Time.get_ticks_msec()
	focus=batch.center
	batch=null

func update(at:Vector2,rolling:=false) -> void:
	if not light.key:return
	var sky:=light.weather
	if last_water!=sky.standing_water or last_sun!=sky.sun or last_weather!=Vector3(sky.daylight,sky.cloud,sky.rain) or light.last_quality!=Video.values.get("shadows",2) or light.last_lighting!=Video.values.get("lighting",2) or light.last_reflections!=Video.values.get("reflections",0):
		sync_sun()
	var center:=Vector2i((at/Radiance.SPAN).floor())
	var field:Radiance=light.field
	if batch:
		if not rolling or center.distance_squared_to(batch.center)>=9:
			cancel_jobs()
		elif WorkerThreadPool.is_task_completed(batch.task):
			WorkerThreadPool.wait_for_task_completion(batch.task)
			publish()
		else:return
	var repaint:=lamp_revision!=painted or (not posts.is_empty() and at.distance_squared_to(lamp_center)>10000.)
	if center==focus and not pending and not repaint:return
	if field.last_upload and Time.get_ticks_msec()-field.last_upload<180 and center.distance_squared_to(focus)<9:return
	var changes:={}
	for j in Radiance.GRID:
		for i in Radiance.GRID:
			var key:=center+Vector2i(i,j)-Vector2i.ONE*5
			var origin:=Radiance.offset(key)
			if not sources.has(key):
				if field.pages.has(origin):changes[key]=[]
			elif field.pages.get(origin)!=key or pending.has(key):
				changes[key]=sources[key].values()
	# Subsequent registrations and removals stay pending during this batch.
	pending.clear()
	if not changes and not repaint:
		focus=center
		return
	batch=Repaint.new()
	batch.center=center
	batch.groups=changes
	if changes:
		batch.raster.pages=field.pages.duplicate()
		batch.color_bytes=field.map.get_data()
		batch.height_bytes=levels.get_data()
	if repaint:
		batch.cookie=cookie
		batch.origin=at.floor()-Vector2.ONE*Lamps.HALF
		batch.revision=lamp_revision
		batch.posts=posts.values()
	if rolling:
		batch.task=WorkerThreadPool.add_task(batch.run,false,"City indirect light")
	else:
		batch.run()
		publish()
