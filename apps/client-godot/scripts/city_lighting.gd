extends RefCounted
## An estate can span many pages, and one page can contain several homes.
## Keep reflectors per building so a streamed neighbour never erases a
## finished roof or leaves a shadow on the garden after it unloads.
const StreetSun=preload("res://scripts/street_sun.gd")
const Radiance=StreetSun.Radiance
const Weather=StreetSun.Weather
const Video=StreetSun.Video
var light:=StreetSun.new()
var surfaces:Array[ShaderMaterial]=[]
var levels:Image
var heights:ImageTexture
var sources:={}
var pending:={}
var focus:=Vector2i(99999,99999)
var last_sun:=Vector3.INF
var last_weather:=Vector3.INF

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
	surfaces=[paint,ground]
	for surface in surfaces:
		surface.set_shader_parameter("district_sun",true)
		surface.set_shader_parameter("atlas_lighting",true)
		surface.set_shader_parameter("atlas_levels",heights)
		surface.set_shader_parameter("bounce_field",light.field.texture)
	sync_sun()

func sync_sun() -> void:
	var sky:=light.weather
	last_weather=Vector3(sky.daylight,sky.cloud,sky.rain)
	last_sun=sky.sun
	light.sample_key()
	for surface in surfaces:light.set_weather(surface)

func register(block:Node3D) -> void:
	var id:=block.get_instance_id()
	var covered:={}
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
	if covered:block.tree_exiting.connect(unregister.bind(id,covered.keys()),CONNECT_ONE_SHOT)

func unregister(id:int,keys:Array) -> void:
	for key in keys:
		sources[key].erase(id)
		if sources[key].is_empty():sources.erase(key)
		pending[key]=true

func update(at:Vector2) -> void:
	if not light.key:return
	var sky:=light.weather
	if last_sun!=sky.sun or last_weather!=Vector3(sky.daylight,sky.cloud,sky.rain) or light.last_quality!=Video.values.get("shadows",2) or light.last_lighting!=Video.values.get("lighting",2):
		sync_sun()
	var center:=Vector2i((at/Radiance.SPAN).floor())
	var field:Radiance=light.field
	if center==focus and not pending:return
	var now:=Time.get_ticks_msec()
	if field.last_upload and now-field.last_upload<180 and center.distance_squared_to(focus)<9:return
	var active:={}
	for j in Radiance.GRID:
		for i in Radiance.GRID:
			var key:=center+Vector2i(i,j)-Vector2i.ONE*5
			var origin:=Radiance.offset(key)
			if not sources.has(key):
				if field.pages.has(origin):
					field.pages.erase(origin)
					var page:=Rect2i(origin,Vector2i.ONE*Radiance.PAGE)
					field.map.fill_rect(page,Radiance.EMPTY)
					levels.fill_rect(page,Color.BLACK)
					field.dirty=true
				continue
			active[key]=true
			if field.pages.get(origin)==key and not pending.has(key):continue
			var rows:=[]
			for group in sources[key].values():rows.append_array(group)
			field.paint_page(key,rows,levels)
	if field.dirty:
		field.last_upload=0
		field.upload(now,active)
		heights.update(levels)
	pending.clear()
	focus=center
