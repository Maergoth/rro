extends RefCounted
## A room can share its sky with the street. The server supplies local time
## and weather, while the editor and older snapshots default to clear noon.
var own_sky:=true
var sky:=ShaderMaterial.new()
var windows:Array[SpotLight3D]=[]
var bounce:=Color("e4e8f3")
var daylight:=1.
var cloud:=0.
var rain:=0.
var sun:=Vector3.UP
var sunlight:=Color.BLACK
var horizon:=Color("d1f2ff")
var _stamp:=-1
var _shower:MultiMeshInstance3D
static var _cloud_samples:ImageTexture

static var banks:ImageTexture

static func prepare_banks() -> void:
	if banks:return
	var file:=FileAccess.open("res://runtime3d/data/relay-clouds.bin",FileAccess.READ)
	if not file or file.get_length()!=4+2048*256*4 or file.get_buffer(4).get_string_from_ascii()!="RCL1":
		push_error("Missing Relay cloud relief. Run the model staging step.")
		return
	var page:=Image.create_from_data(2048,256,false,Image.FORMAT_RGBA8,file.get_buffer(2048*256*4))
	page.generate_mipmaps()
	banks=ImageTexture.create_from_image(page)

static func cloud_samples() -> ImageTexture:
	# A deterministic 16 KiB periodic noise tile. Keep the sky in the same
	# position on a visit, a reload or a switch between graphics presets.
	if not _cloud_samples:
		var rng:=RandomNumberGenerator.new()
		rng.seed=4817
		var bytes:=PackedByteArray()
		bytes.resize(128*128)
		for i in range(0,bytes.size(),4):bytes.encode_u32(i,rng.randi())
		var page:=Image.create_from_data(128,128,false,Image.FORMAT_R8,bytes)
		page.generate_mipmaps()
		_cloud_samples=ImageTexture.create_from_image(page)
	return _cloud_samples

func setup(env:Environment) -> void:
	if own_sky:
		env.sky=Sky.new()
		env.sky.radiance_size=Sky.RADIANCE_SIZE_32
		sky.shader=preload("res://scripts/restaurant_sky.gdshader")
		sky.set_shader_parameter("cloud_samples",cloud_samples())
		prepare_banks()
		sky.set_shader_parameter("bank_relief",banks)
		sky.set_shader_parameter("relay_sky",1. if banks else 0.)
		env.sky.sky_material=sky
	# Reflections from a bright outdoor sky would also cover the indoor floor.
	env.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	_sample({})

var standing_water:=0.

func _sample(service:Dictionary,local_hour:float=-1.) -> void:
	var local:String=service.get("localTime","12:00")
	var hour:=float(local.get_slice(":",0))+float(local.get_slice(":",1))/60. if local.contains(":") else 12.
	if local_hour>=0.:hour=local_hour
	var forecast:Dictionary=service.get("weather",{})
	var rise:=float(forecast.get("sunrise",6.))
	var setting:=float(forecast.get("sunset",18.))
	cloud=clampf(float(forecast.get("cloud",0.)),0.,1.)
	rain=clampf(float(forecast.get("rain",0.)),0.,1.)
	standing_water=clampf(float(forecast.get("standingWater",rain)),rain,1.)
	var phase:=clampf((hour-rise)/maxf(1.,setting-rise),0.,1.)
	var arc:=phase*PI
	if hour<rise or hour>setting:
		arc=PI+PI*fposmod(hour-setting,24.)/maxf(1.,24.-setting+rise)
	sun=Vector3(cos(arc),sin(arc),-.35).normalized()
	var edge:=minf(hour-rise,setting-hour)
	daylight=smoothstep(-.78,1.25,edge)
	var twilight:=(1.-smoothstep(.0,1.65,absf(edge)))*smoothstep(-.95,0.,edge)
	var warm:=Color("ffbf9e") if phase<.5 else Color("ff9266")
	var overcast:=smoothstep(.16,1.,cloud)*.85+rain*.15
	var zenith:=Color("09142d").lerp(Color("126ccf"),daylight).lerp(Color("8f689f"),twilight*.67)
	var gray:=Color("162038").lerp(Color("8296b1"),daylight)
	horizon=Color("243861").lerp(Color("acd9ff"),daylight).lerp(warm,twilight)
	horizon=horizon.lerp(gray.lightened(.16*daylight),overcast)
	sky.set_shader_parameter("horizon",horizon)
	sky.set_shader_parameter("zenith",zenith.lerp(gray,overcast))
	sky.set_shader_parameter("sun",sun)
	sky.set_shader_parameter("daylight",daylight)
	sky.set_shader_parameter("cloud",cloud)
	sky.set_shader_parameter("rain",rain)
	sky.set_shader_parameter("drift",Vector2.from_angle(hour*TAU/24.)*5.)
	sky.set_shader_parameter("crest",Color("323d60").lerp(Color("fffafa"),daylight).lerp(warm,twilight*.95))
	sky.set_shader_parameter("underside",Color("152140").lerp(Color("aec6eb"),daylight).lerp(Color("9c799c"),twilight*.8))
	bounce=Color("bbb4ba").lerp(Color("edeff6"),daylight).lerp(Color("edc4b6"),twilight*.64)
	var radiance:=daylight*(1.-.46*cloud-.26*rain)
	var tint:=Color("e7f4ff").lerp(warm,twilight*(1.-overcast)).lerp(Color("c3d5e7"),overcast)
	# The sky still supplies diffuse spill on a cloudy day. Direct rays
	# need a visible sun above the horizon and an opening in this room.
	var beam:=radiance*(1.-cloud)*(1.-rain)*smoothstep(.01,.20,sun.y)
	sunlight=Color(Color("fff1da").lerp(warm,twilight).srgb_to_linear()*beam,1.) if windows else Color.BLACK
	for light in windows:
		var facing:=maxf(0.,Vector3(light.get_meta("outward")).dot(sun))
		light.light_color=tint
		light.light_energy=float(light.get_meta("transmission"))*radiance*(1.+facing*.68*(1.-cloud))
		light.visible=light.light_energy>.003

# Spans use quarter-metre integer centers. Merge consecutive half-metre
# bays before creating lights, and never use a window across an inner wall.
func place_windows(view,spans:Dictionary,elevation:=0.) -> void:
	if not elevation:windows.clear()
	_stamp=-1
	for at:Vector2i in spans:
		var span:Dictionary=spans[at]
		if not span.window and not span.open:continue
		var normal:Vector3=span.normal
		if span.has("exterior"):
			if not span.exterior:continue
		elif normal.x!=0. and at.x!=0 and at.x!=view.map_size.x*4:continue
		elif normal.z!=0. and at.y!=0 and at.y!=view.map_size.y*4:continue
		var step:Vector2i=span.axis
		var kind:="window" if span.window else "open"
		if _same_opening(spans.get(at-step,{}),kind,normal):continue
		var length:=1
		while _same_opening(spans.get(at+step*length,{}),kind,normal):length+=1
		var count:=ceili(length/5.)
		for i in count:
			var index:=(i+.5)*length/count-.5
			var center:=Vector2(at)+Vector2(step)*index
			var light:=SpotLight3D.new()
			light.name="WindowSpill" if span.window else "EntrySpill"
			light.position=Vector3(center.x*.25,1.88+elevation,center.y*.25)-normal*.09
			light.basis=Basis.looking_at(-normal+Vector3.DOWN*.86)
			light.spot_angle=34.
			light.spot_attenuation=.6
			light.spot_angle_attenuation=1.45
			light.spot_range=4.1
			# Stop at a partition opposite the opening, even on shadowless GPUs.
			var advance:Vector2i=-Vector2i(normal.x,normal.z)*2
			var start:=at+step*roundi(index)
			for j in range(1,9):
				var blocker:Dictionary=spans.get(start+advance*j,{})
				if blocker.get("solid",false):
					light.spot_range=j*.5
					break
			light.light_specular=.12
			if span.window:
				var bays:Array[Vector2i]=[]
				for bay in range(roundi(i*length/float(count)),roundi((i+1)*length/float(count))):
					bays.append(at+step*bay)
				light.set_meta("bays",bays)
			light.set_meta("outward",normal)
			light.set_meta("transmission",(.86+.46*minf(5.,float(length)/count)) if span.window else 1.5)
			view.dressing.add_child(light)
			windows.append(light)
	_sample({})

static func _same_opening(bay:Dictionary,kind:String,normal:Vector3) -> bool:
	return bay.get(kind,false) and bay.get("exterior",true) and bay.normal==normal

func indoor_bounce() -> Color:
	# Electric light keeps the shadow side legible. The window lights
	# carry most of the outdoor change in brightness and colour.
	return bounce.lerp(Color("f5f9ff"),.78)

func update(view,service:Dictionary) -> void:
	var stamp:=hash([service.get("localTime"),service.get("weather"),view.frontage_hash])
	if stamp==_stamp:return
	_stamp=stamp
	_sample(service)
	view.lens.environment.ambient_light_color=indoor_bounce() if view.playable and not view.residential else bounce
	view.scenery.illuminate(self)
	if rain>.005 and not is_instance_valid(_shower):
		_shower=_rain(view.map_size)
		view.dressing.add_child(_shower)
	if is_instance_valid(_shower):
		_shower.visible=rain>.005
		_shower.multimesh.visible_instance_count=roundi(_shower.multimesh.instance_count*rain)

func _rain(size:Vector2) -> MultiMeshInstance3D:
	# One animated draw, all four strips strictly outside the roof footprint.
	# Randomize the side per instance so even light showers cover every window.
	var rng:=RandomNumberGenerator.new()
	rng.seed=5184
	var drops:=MultiMesh.new()
	drops.transform_format=MultiMesh.TRANSFORM_3D
	drops.use_custom_data=true
	drops.mesh=QuadMesh.new()
	drops.instance_count=clampi(roundi((size.x+size.y)*106.),1800,7500)
	for i in drops.instance_count:
		var along_x:=rng.randf()*(size.x+size.y+16.)<size.x+16.
		var offset:=rng.randf_range(.35,8.)
		var far_side:=rng.randf()<.5
		var x:=rng.randf_range(-8.,size.x+8.) if along_x else (size.x+offset if far_side else -offset)
		var z:=(size.y+offset if far_side else -offset) if along_x else rng.randf_range(0.,size.y)
		drops.set_instance_transform(i,Transform3D(Basis.IDENTITY,Vector3(x,0.,z)))
		drops.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),1.))
	drops.custom_aabb=AABB(Vector3(-9.,-1.,-9.),Vector3(size.x+18.,10.,size.y+18.))
	var node:=MultiMeshInstance3D.new()
	node.name="OutdoorRain"
	node.multimesh=drops
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var streaks:=ShaderMaterial.new()
	streaks.shader=preload("res://scripts/rain.gdshader")
	node.material_override=streaks
	return node
