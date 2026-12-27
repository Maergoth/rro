extends RefCounted
## Keep the sun, sky, local shadows and distant buildings on one regional
## clock. The same light moves with the street through windows and mirrors.
const Radiance=preload("res://scripts/street_radiance.gd")
const Weather=preload("res://scripts/room_weather.gd")
const Video=preload("res://scripts/video_settings.gd")

var key:DirectionalLight3D
var field:=Radiance.new()
var weather:Weather
var start_ms:=0
var start_hour:=0.
var next_sample:=0
var last_quality:=-1
var last_lighting:=-1
var last_reflections:=-1
var last_gaze:=Vector3.ZERO
var shoe_marks:=MultiMesh.new()
var uniforms:Array[WeakRef]=[]
static var banks:ImageTexture
var bank_mix:=-1.

static func prepare_banks() -> void:
	if banks:return
	var file:=FileAccess.open("res://runtime3d/data/relay-clouds.bin",FileAccess.READ)
	if not file or file.get_length()!=4+2048*256*4 or file.get_buffer(4).get_string_from_ascii()!="RCL1":
		push_error("Missing Relay cloud relief. Run the model staging step.")
		return
	var page:=Image.create_from_data(2048,256,false,Image.FORMAT_RGBA8,file.get_buffer(2048*256*4))
	page.generate_mipmaps()
	banks=ImageTexture.create_from_image(page)

# Interpolate between four block centres. This reaches zero outside the
# study area and avoids a sudden change while walking or driving through it.
static func cloud_weight(blocks:Dictionary,cell:Vector2) -> float:
	if blocks.is_empty():return 0.
	var grid:=cell-Vector2(.5,.5)
	var corner:=Vector2i(grid.floor())
	var f:=grid-Vector2(corner)
	var x:=smoothstep(0.,1.,f.x)
	var low:=lerpf(float(blocks.has(corner)),float(blocks.has(corner+Vector2i.RIGHT)),x)
	var high:=lerpf(float(blocks.has(corner+Vector2i.DOWN)),float(blocks.has(corner+Vector2i.ONE)),x)
	return lerpf(low,high,smoothstep(0.,1.,f.y))

func update_banks(street) -> void:
	var weight:=cloud_weight(street.relay_blocks,street.position_2d/street.BLOCK)
	if weight==bank_mix:return
	if weight>0. and bank_mix<=0.:
		prepare_banks()
		weather.sky.set_shader_parameter("bank_relief",banks)
	bank_mix=weight
	weather.sky.set_shader_parameter("relay_sky",weight if banks else 0.)

func dress(actor:Node3D,under_roof:=false) -> void:
	if actor.has_meta(&"street_light"):return
	var layers:={}
	var tints:={}
	for part:MeshInstance3D in actor.find_children("*","MeshInstance3D",true,false):
		layers[part]=part.layers
		part.layers|=Radiance.LAYER|Radiance.CAST_ONLY
		for i in part.get_surface_override_material_count():
			var mat:=part.get_surface_override_material(i) as ShaderMaterial
			if not mat or tints.has(mat):continue
			tints[mat]=mat.get_shader_parameter("outdoor_tint")
			if under_roof:
				mat.set_shader_parameter("outdoor_tint",Color("fff2d9"))
				continue
			uniforms.append(weakref(mat))
			mat.set_shader_parameter("outdoor_tint",Color("8898b0").lerp(Color.WHITE,weather.daylight))
			mat.set_shader_parameter("street_power",key.light_energy)
	actor.set_meta(&"street_light",{"layers":layers,"tints":tints})

func undress(actor:Node3D) -> void:
	if not actor.has_meta(&"street_light"):return
	var prior:Dictionary=actor.get_meta(&"street_light")
	actor.remove_meta(&"street_light")
	for part:MeshInstance3D in prior.layers:part.layers=prior.layers[part]
	for mat:ShaderMaterial in prior.tints:
		mat.set_shader_parameter("outdoor_tint",prior.tints[mat])
		mat.set_shader_parameter("street_power",-1.)
	for i in range(uniforms.size()-1,-1,-1):
		var material=uniforms[i].get_ref()
		if not material or prior.tints.has(material):uniforms.remove_at(i)

func ground_walkers(street) -> void:
	var count:=0
	for person in street.activity.walkers:
		var body=person.node
		if not body.visible or not body.get("rig") or body.position.distance_squared_to(street.lens.position)>24.*24.:continue
		if not body.has_meta(&"street_light"):continue
		if not shoe_marks.mesh:
			var mesh:=PlaneMesh.new()
			mesh.size=Vector2(.54,.81)
			var shadow:=ShaderMaterial.new()
			shadow.shader=preload("res://scripts/street_footprints.gdshader")
			mesh.material=shadow
			shoe_marks.mesh=mesh
			shoe_marks.transform_format=MultiMesh.TRANSFORM_3D
			shoe_marks.use_colors=true
			shoe_marks.instance_count=street.activity.MAX_WALKERS*2
			var batch:=MultiMeshInstance3D.new()
			batch.name="PedestrianContact"
			batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			batch.multimesh=shoe_marks
			street.district.add_child(batch)
		var rig:Skeleton3D=body.rig
		var pose:Transform3D=street.district.global_transform.affine_inverse()*rig.global_transform
		for bone in ["Foot_R","Foot_L"]:
			if count>=shoe_marks.instance_count:break
			var at:Vector3=pose*rig.get_bone_global_pose(body.bind[bone][0]).origin+body.basis.z*.066
			var ground:=1.-smoothstep(.08,.31,at.y)
			ground*=1.-smoothstep(18.,24.,at.distance_to(street.lens.position))
			at.y=.028
			shoe_marks.set_instance_transform(count,Transform3D(body.basis.orthonormalized(),at))
			shoe_marks.set_instance_color(count,Color(ground,0.,0.))
			count+=1
	if shoe_marks.mesh:shoe_marks.visible_instance_count=count

func install(street,sky:Weather,hour:float,ground:MeshInstance3D) -> void:
	weather=sky
	bank_mix=-1.
	update_banks(street)
	start_ms=Time.get_ticks_msec()
	start_hour=hour
	field.setup()
	ground.layers|=Radiance.LAYER
	ground.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	key=DirectionalLight3D.new()
	key.name="StreetSun"
	key.sky_mode=DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	key.light_bake_mode=Light3D.BAKE_DISABLED
	# The room keeps its own window spill. Its street walls still cast onto
	# the pavement. Don't render a second shadow pass for indoor furniture.
	key.light_cull_mask=Radiance.LAYER
	# Compatibility can light other layers with a directional light. Use
	# its visibility map only. The district shader supplies the colour and
	# energy, so room and character materials get no extra light indoors.
	key.light_color=Color.BLACK
	key.shadow_caster_mask=Radiance.LAYER|Radiance.CAST_ONLY
	key.shadow_bias=.045
	key.shadow_normal_bias=.9
	key.directional_shadow_fade_start=.76
	key.directional_shadow_blend_splits=true
	key.directional_shadow_split_1=.24
	street.district.add_child(key)
	for surface:ShaderMaterial in [street.paint,street.asphalt]:
		surface.set_shader_parameter("district_sun",true)
		surface.set_shader_parameter("bounce_field",field.texture)
	refresh(street,start_ms)

func hour_at(now:int) -> float:
	return fposmod(start_hour+(now-start_ms)/3600000.,24.)

func sync(street,data:Dictionary) -> void:
	if not key:return
	var now:=Time.get_ticks_msec()
	# A chunk reports time to the minute. Keep the fractional clock when
	# the fields agree, including wraparound at midnight.
	var changed:=data.has("hour") and absf(wrapf(float(data.hour)-hour_at(now),-12.,12.))>1./60.
	if changed:
		start_hour=data.hour
		start_ms=now
	if data.has("weather") and street.sky_conditions.weather!=data.weather:
		changed=true
		street.sky_conditions.weather=data.weather
	if changed:refresh(street,now)

func align(street) -> void:
	if not key:return
	var world:Basis=street.district.transform.basis
	weather.sky.set_shader_parameter("sun",(world*weather.sun).normalized())
	weather.sky.set_shader_parameter("sky_axes",world.orthonormalized().inverse())
	last_gaze=Vector3.ZERO

func refresh(street,now:int) -> void:
	var hour:=hour_at(now)
	street.sky_conditions.localTime="%02d:%02d"%[floori(hour),floori(hour*60.+.000001)%60]
	weather._sample(street.sky_conditions,hour)
	key.basis=Basis.looking_at(-weather.sun)
	align(street)
	# Cloudy days have a larger diffuse fraction. Keep a weak directional
	# term in overcast weather and fade through the horizon before night.
	var front:=smoothstep(.05,1.,weather.cloud)
	key.light_energy=weather.daylight*(1.-.84*front*front)*(1.-.63*weather.rain)*smoothstep(.0,.16,weather.sun.y)
	key.visible=key.light_energy>.001
	var daylight:=Color("8898b0").lerp(Color.WHITE,weather.daylight)
	for i in range(uniforms.size()-1,-1,-1):
		var fabric:=uniforms[i].get_ref() as ShaderMaterial
		if not fabric:
			uniforms.remove_at(i)
			continue
		fabric.set_shader_parameter("outdoor_tint",daylight)
		fabric.set_shader_parameter("street_power",key.light_energy)
	var quality:int=Video.values.get("shadows",2)
	last_lighting=Video.values.get("lighting",2)
	last_reflections=Video.values.get("reflections",0)
	# Dry streets already reflect through the glass and finish shaders.
	# Request the extra screen pass only while a film of water is present.
	if street.street_sky:
		if weather.rain>.04 and last_reflections>0 and Video.fsr_available:
			street.street_sky.ssr_max_steps=48
			street.street_sky.ssr_depth_tolerance=.12
			street.street_sky.ssr_enabled=true
		elif street.street_sky.ssr_enabled:street.street_sky.ssr_enabled=false
	if quality!=last_quality:
		last_quality=quality
		key.shadow_enabled=quality>0
		key.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL if quality<=1 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		key.directional_shadow_max_distance=[0.,38.,76.,112.][quality]
	for material:ShaderMaterial in [street.paint,street.asphalt]:set_weather(material)
	if street.horizon.material.shader:
		var previous=street.horizon.material.get_shader_parameter("visibility_km")
		set_weather(street.horizon.material,true)
		if previous!=street.horizon.material.get_shader_parameter("visibility_km"):
			street.horizon.update_range(street.district.transform.basis)
	for block in street.batches.values():
		if block._paint and block._paint!=street.paint:set_weather(block._paint)
	var tint:=Color("747f9e").lerp(Color.WHITE,weather.daylight)
	if street.activity.tint!=tint:
		street.activity.tint=tint
		for vehicle in street.activity.cars+street.activity.ready_cars:
			if vehicle.get("paint"):vehicle.paint.set_shader_parameter("outdoor_tint",tint)
		if is_instance_valid(street.exterior_model) and street.exterior_model.has_meta("coach_material"):
			street.exterior_model.get_meta("coach_material").set_shader_parameter("outdoor_tint",tint)
		if is_instance_valid(street.cockpit) and street.cockpit.cabin_view:
			var cabin=street.cockpit.cabin_view
			cabin.material.set_shader_parameter("day",weather.daylight)
			if cabin.mirrors:cabin.mirrors.trim.set_shader_parameter("day",weather.daylight)
	next_sample=now+2000

func set_weather(material:ShaderMaterial,distant:=false) -> void:
	material.set_shader_parameter("sun",weather.sun)
	material.set_shader_parameter("horizon",weather.horizon)
	material.set_shader_parameter("day",weather.daylight)
	material.set_shader_parameter("cloud",weather.cloud)
	material.set_shader_parameter("visibility_km",lerpf(1.03,.53,weather.rain))
	material.set_shader_parameter("sun_power",key.light_energy)
	if not distant:
		material.set_shader_parameter("bounce_quality",last_lighting)
		material.set_shader_parameter("rain_amount",weather.rain)
		material.set_shader_parameter("sun_maps",key.shadow_enabled)
		material.set_shader_parameter("sun_reach",Vector2(key.directional_shadow_fade_start,1.)*key.directional_shadow_max_distance)

func update(street,window:bool) -> void:
	if not key:return
	update_banks(street)
	var now:=Time.get_ticks_msec()
	if now>=next_sample or last_quality!=Video.values.get("shadows",2) or last_lighting!=Video.values.get("lighting",2) or last_reflections!=Video.values.get("reflections",0):
		refresh(street,now)
	field.upload(now,street.batches)
	if not window:ground_walkers(street)
	# The short contact ray in the existing depth pass needs the same sun
	# in camera space. Keep depth AO when the sun is below the horizon.
	if window or not street.vehicle_renderer:return
	var gaze:Vector3=street.lens.basis.inverse()*weather.sun
	if gaze.is_equal_approx(last_gaze):return
	last_gaze=gaze
	street.vehicle_renderer.strokes.set_shader_parameter("street_ink",true)
	street.vehicle_renderer.strokes.set_shader_parameter("key_direction",gaze)
	street.vehicle_renderer.strokes.set_shader_parameter("key_energy",key.light_energy)
